import { DocumentData } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { logger } from 'firebase-functions/v2';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { REGION } from '../core/limits';
import { archiveSession, deleteSessionArchive, deleteUserResearch, hasResearchConsent, isCrisisSession,
  RESEARCH_HMAC_KEY } from './archive';

/**
 * 작성: 2026-12-09 19:12 · 박건준
 * 목적: 연구 보관 트리거.
 *       - extractInsight: 세션이 ended가 되면 보관하고, 위기 표시가 붙거나
 *         세션이 지워지면 그 세션 보관 문서를 지운다
 *       - researchConsent: 사용자 문서에서 연구 보관 동의가 꺼지면(또는 문서가
 *         지워지면) 그 사용자 보관 문서를 모두 지운다
 *       재시도는 하지 않는다. 두 트리거는 `researchArchive`만 쓰므로 자기
 *       자신을 다시 부르지 않는다.
 * 근거: 기획 — 최종기획서 5장 Cloud Functions "extractInsight: 세션 종료 →
 *       연구 보관(동의자)", 14단계 지시 "동의 철회 시 서버가 삭제"
 */

/**
 * 작성: 2026-12-09 19:12 · 박건준
 * 함수: insightDecision
 * 목적: 세션 변경에서 할 일을 정한다(턴마다 바뀌므로 대부분 ignore).
 *       - 지워짐 → delete
 *       - 위기 세션이 됨 → delete(이미 위기였으면 ignore)
 *       - ended로 바뀜 → archive
 * 인자: before, after — 변경 전후 문서 값
 * 반환: archive·delete·ignore
 */
export function insightDecision(before: DocumentData | undefined, after: DocumentData | undefined):
    'archive' | 'delete' | 'ignore' {
  if (!after) return before ? 'delete' : 'ignore';
  if (isCrisisSession(after)) return before && isCrisisSession(before) ? 'ignore' : 'delete';
  if (after.status === 'ended' && before?.status !== 'ended') return 'archive';
  return 'ignore';
}

/**
 * 작성: 2026-12-09 19:12 · 박건준
 * 함수: consentDecision
 * 목적: 사용자 문서 변경에서 연구 보관 자료를 지울지 정한다. 전에 동의했고
 *       (버전과 관계없이 agreed true) 지금은 지금 버전 동의가 아니면 지운다.
 * 인자: before, after — 변경 전후 문서 값
 * 반환: 지우면 true
 */
export function consentDecision(before: DocumentData | undefined, after: DocumentData | undefined): boolean {
  return before?.consents?.research?.agreed === true && !hasResearchConsent(after);
}

/**
 * 작성: 2026-12-09 19:12 · 박건준
 * 함수: authDisplayName
 * 목적: 로그인 계정의 표시 이름을 읽는다(가명처리할 이름). 없거나 못 읽으면
 *       null.
 * 인자: uid — 사용자 id
 */
async function authDisplayName(uid: string): Promise<string | null> {
  try { return (await getAuth().getUser(uid)).displayName ?? null; } catch { return null; }
}

/**
 * 작성: 2026-12-09 19:12 · 박건준
 * 변수: OPTIONS
 * 목적: 두 트리거 공통 옵션. 서울, 동시 인스턴스 3, 재시도 없음, 1분, 비밀 키.
 */
const OPTIONS = { region: REGION, maxInstances: 3, retry: false, timeoutSeconds: 60, memory: '256MiB' as const,
  secrets: [RESEARCH_HMAC_KEY] };

/**
 * 작성: 2026-12-09 19:12 · 박건준
 * 함수: extractInsight
 * 목적: `users/{uid}/sessions/{sessionId}` 변경 → 연구 보관·삭제.
 */
export const extractInsight = onDocumentWritten({ ...OPTIONS, document: 'users/{uid}/sessions/{sessionId}' },
  async (event) => {
    const decision = insightDecision(event.data?.before.data(), event.data?.after.data());
    if (decision === 'ignore') return;
    const { uid, sessionId } = event.params;
    const secret = RESEARCH_HMAC_KEY.value();
    if (decision === 'delete') {
      await deleteSessionArchive(uid, sessionId, secret);
      logger.info('extractInsight', { uid: uid.slice(0, 6), status: 'deleted' });
      return;
    }
    const result = await archiveSession(uid, sessionId, { secret, now: () => Date.now(), displayName: authDisplayName });
    logger.info('extractInsight', { uid: uid.slice(0, 6), ...result });
  });

/**
 * 작성: 2026-12-09 19:12 · 박건준
 * 함수: researchConsent
 * 목적: `users/{uid}` 변경 → 연구 보관 동의가 꺼지면 그 사용자 보관 자료를
 *       모두 지운다.
 */
export const researchConsent = onDocumentWritten({ ...OPTIONS, document: 'users/{uid}' },
  async (event) => {
    if (!consentDecision(event.data?.before.data(), event.data?.after.data())) return;
    const uid = event.params.uid;
    const deleted = await deleteUserResearch(uid, RESEARCH_HMAC_KEY.value());
    logger.info('researchConsent', { uid: uid.slice(0, 6), deleted });
  });
