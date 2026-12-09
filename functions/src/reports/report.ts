import { createHash, createHmac } from 'node:crypto';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { HttpsError } from 'firebase-functions/v2/https';
import { invalidArgument } from '../core/errors';
import { guardedCall } from '../core/guarded_call';
import { RATE_LIMITS } from '../core/limits';
import { readChatModels } from '../core/params';
import { REPORTS, reportDoc } from '../core/paths';
import { RESEARCH_HMAC_KEY } from '../research/archive';

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 목적: AI 답변 신고(`reportReply`). 개굴이 말풍선을 길게 눌러 사유(와 메모)를
 *       고르면 서버가 그 답 사본을 최상위 `reports/{id}`에 남긴다.
 *       - 본인 세션의 개굴이 말만 받는다(남의 세션·사용자 말은 거절)
 *       - 사용자가 한 말은 넣지 않는다. uid 대신 `reporterKey`(HMAC)
 *       - 같은 메시지는 한 번만(문서 id = 키·세션·순서 해시)
 *       - 신고가 들어오면 Cloud Logging에 경고 한 줄(id·사유만, 원문 없음)
 *       - 탈퇴하면 메모를 지우고 키를 비운다. 답 사본·사유는 안전 점검용으로
 *         남긴다(`clearReporter`)
 * 근거: Google Play AI 생성 콘텐츠 정책(앱 안 신고), 기획 — 최종기획서 5장
 *       Firestore 구조 "reports/{id}", 13단계 지시 "AI 답변 신고"
 */

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 변수: REPORT_REASONS
 * 목적: 신고 사유(앱 시트의 네 칸과 같다).
 *       inappropriate 부적절하거나 불쾌함 · incorrect 사실과 다름 ·
 *       dangerous 위험한 내용 · other 기타
 */
export const REPORT_REASONS = ['inappropriate', 'incorrect', 'dangerous', 'other'] as const;
export type ReportReason = typeof REPORT_REASONS[number];

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 변수: REPORT_NOTE_MAX
 * 목적: 메모 최대 글자 수.
 */
export const REPORT_NOTE_MAX = 200;

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 클래스: ReportInput
 * 목적: 신고 입력(세션 id, 메시지 순서, 사유, 메모).
 */
export interface ReportInput {
  sessionId: string;
  order: number;
  reason: ReportReason;
  note: string;
}

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 함수: validateReport
 * 목적: 신고 입력을 검사한다.
 * 인자: data — 받은 값
 * 반환: 검사한 입력. 틀리면 `invalid-argument`
 */
export function validateReport(data: Record<string, unknown>): ReportInput {
  const sessionId = typeof data.sessionId === 'string' ? data.sessionId : '';
  const order = data.order;
  const reason = data.reason;
  const note = typeof data.note === 'string' ? data.note.trim() : '';
  if (!/^[A-Za-z0-9_-]{1,128}$/u.test(sessionId) || typeof order !== 'number' || !Number.isInteger(order) ||
      order < 0 || order > 999999 || !REPORT_REASONS.includes(reason as ReportReason)) {
    throw invalidArgument('신고 내용이 이상해. 다시 해 줘.');
  }
  if ([...note].length > REPORT_NOTE_MAX) throw invalidArgument(`메모는 ${REPORT_NOTE_MAX}자까지 쓸 수 있어.`);
  return { sessionId, order, reason: reason as ReportReason, note };
}

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 함수: reporterKey
 * 목적: 신고한 사람 찾기 키. 연구 보관 키와 같은 비밀 키를 쓰되 앞에
 *       "report:"를 붙여 두 자료를 서로 잇지 못하게 한다.
 * 인자: uid — 사용자 id
 *       secret — 비밀 키
 */
export const reporterKey = (uid: string, secret: string): string =>
  createHmac('sha256', secret).update(`report:${uid}`).digest('hex');

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 함수: reportId
 * 목적: 신고 문서 id(같은 메시지는 같은 id).
 * 인자: key — 신고한 사람 찾기 키
 *       sessionId — 세션 id
 *       order — 메시지 순서
 */
export const reportId = (key: string, sessionId: string, order: number): string =>
  createHash('sha256').update(`${key}:${sessionId}:${order}`).digest('hex').slice(0, 40);

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 클래스: ReportDeps
 * 목적: 신고에 쓰는 것(비밀 키, 시계, 대화 모델 이름).
 */
export interface ReportDeps {
  secret: string;
  now: () => number;
  model: string;
}

/**
 * 작성: 2026-12-09 19:42 · 박건준
 * 변수: REPORT_KEEP_MS
 * 목적: 신고 기록 보관 기간(3년). 지나면 TTL(`reports.expireAt`)이 지운다.
 * 근거: 기획 — 13단계 개인정보처리방침 "AI 답변 신고 기록 3년"(연구 보관과
 *       같은 기간)
 */
export const REPORT_KEEP_MS = 3 * 365 * 24 * 3600 * 1000;

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 수정: 2026-12-09 19:42 · 박건준
 * 함수: runReport
 * 목적: 신고 한 건을 처리한다.
 *       1. 세션이 본인 것인지(`users/{uid}/sessions/{id}`가 있는지) 본다
 *       2. 그 순서 메시지가 개굴이 말(assistant)인지 본다
 *       3. 같은 신고가 없으면 답 사본·사유·메모·성격·모델·책 제목을 쓴다
 *          (3년 뒤 지우는 `expireAt` 포함)
 * 인자: uid — 사용자 id
 *       input — 검사한 입력
 *       deps — 비밀 키·시계·모델
 * 반환: reported true, 이미 신고했으면 duplicate true
 */
export async function runReport(uid: string, input: ReportInput, deps: ReportDeps):
    Promise<{ reported: true; duplicate: boolean }> {
  if (!deps.secret) throw new HttpsError('unavailable', '지금은 신고를 받을 수 없어. 잠시 뒤에 다시 해 줘.');
  const db = getFirestore();
  const session = await db.doc(`users/${uid}/sessions/${input.sessionId}`).get();
  if (!session.exists) throw new HttpsError('not-found', '대화를 찾지 못했어.');
  const message = await db.doc(`users/${uid}/sessions/${input.sessionId}/messages/${String(input.order).padStart(6, '0')}`).get();
  if (!message.exists || message.get('role') !== 'assistant' || typeof message.get('content') !== 'string') {
    throw invalidArgument('개굴이 말만 신고할 수 있어.');
  }
  const key = reporterKey(uid, deps.secret);
  const id = reportId(key, input.sessionId, input.order);
  const ref = db.doc(reportDoc(id));
  const duplicate = await db.runTransaction(async (tx) => {
    if ((await tx.get(ref)).exists) return true;
    tx.create(ref, {
      reporterKey: key,
      reason: input.reason,
      note: input.note,
      reply: message.get('content') as string,
      replyKind: String(message.get('kind') ?? ''),
      answerKind: message.get('answerKind') ?? null,
      crisis: typeof message.get('crisis') === 'number' ? message.get('crisis') : null,
      tone: String(message.get('tone') ?? session.get('tone') ?? 'basic'),
      model: deps.model,
      mode: String(session.get('mode') ?? 'daily'),
      bookTitle: String(session.get('bookTitle') ?? ''),
      author: String(session.get('author') ?? ''),
      status: 'open',
      createdAt: Timestamp.fromMillis(deps.now()),
      expireAt: Timestamp.fromMillis(deps.now() + REPORT_KEEP_MS),
    });
    return false;
  });
  // 운영자가 알 수 있게 경고 한 줄(원문·메모 없이 id·사유만)
  if (!duplicate) logger.warn('AI 답변 신고', { reportId: id, reason: input.reason });
  return { reported: true, duplicate };
}

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 함수: clearReporter
 * 목적: 탈퇴한 사용자의 신고에서 메모를 지우고 찾기 키를 비운다. 답 사본·
 *       사유는 안전 점검용으로 남긴다.
 * 인자: uid — 사용자 id
 *       secret — 비밀 키(없으면 아무것도 하지 않는다)
 * 반환: 고친 신고 수
 */
export async function clearReporter(uid: string, secret: string): Promise<number> {
  if (!secret) return 0;
  const db = getFirestore();
  const snap = await db.collection(REPORTS).where('reporterKey', '==', reporterKey(uid, secret)).get();
  for (let i = 0; i < snap.docs.length; i += 400) {
    const batch = db.batch();
    snap.docs.slice(i, i + 400).forEach((d) => batch.update(d.ref, { note: '', reporterKey: null, reporterRemovedAt: Timestamp.now() }));
    await batch.commit();
  }
  return snap.size;
}

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 함수: reportReply
 * 목적: AI 답변 신고(callable). 계정별 1분 20회.
 */
export const reportReply = guardedCall('reportReply', { rateLimit: RATE_LIMITS.ai, validate: validateReport },
  (input, ctx) => runReport(ctx.uid, input, { secret: RESEARCH_HMAC_KEY.value(), now: () => Date.now(),
    model: readChatModels().chat }),
  { secrets: [RESEARCH_HMAC_KEY], timeoutSeconds: 30, memory: '256MiB' });
