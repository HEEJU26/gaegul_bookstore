import { createHash, createHmac } from 'node:crypto';
import { DocumentData, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { defineSecret } from 'firebase-functions/params';
import { isIndexableAnswer } from '../memory/chunker';
import { ChatMessage } from '../chat/turn_rules';
import { RESEARCH_ARCHIVE, researchDoc } from '../core/paths';
import { pseudonymize, PSEUDONYM_VERSION } from './pseudonymize';

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 목적: 연구 보관(`extractInsight`). 연구 보관에 동의한 사용자의 대화가 끝나면
 *       가명처리해 최상위 `researchArchive/{id}`에 따로 둔다.
 *       - 대상: `consents.research.agreed == true`이고 버전이 지금 버전인 사용자
 *       - 제외: 위기 세션(`crisisFlagged`, `crisisLevelMax >= 2`), 실제 감상이
 *         없는 세션
 *       - 내용: 가명처리한 사용자·개굴이 말, 책 제목·저자, 달(YYYY-MM), 성격,
 *         턴 수. uid·닉네임·이메일은 넣지 않는다
 *       - 찾기 키 `researchKey` = HMAC-SHA256(uid, RESEARCH_HMAC_KEY). 탈퇴·동의
 *         철회 때 이 키로 찾아 지운다
 *       - 보관 3년(`expireAt`, TTL 정책)
 *       로그에는 원문을 남기지 않는다(개수·상태만).
 * 근거: 기획 — 최종기획서 5장 데이터 자산·Cloud Functions "extractInsight",
 *       14단계 지시 "연구 보관"
 */

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 변수: RESEARCH_HMAC_KEY
 * 목적: 연구 보관 찾기 키를 만드는 비밀 키(Secret Manager, 32바이트 임의 값).
 *       저장소·로그에는 없다. 이 값이 바뀌면 이전 보관 문서를 찾지 못한다.
 */
export const RESEARCH_HMAC_KEY = defineSecret('RESEARCH_HMAC_KEY');

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 변수: RESEARCH_CONSENT_VERSION
 * 목적: 지금 연구 보관 동의 버전. 앱 `signup_store.dart`의
 *       `consentVersions['research']`와 같아야 한다(단위 테스트가 확인한다).
 */
export const RESEARCH_CONSENT_VERSION = '2026-12-09';

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 변수: RESEARCH_RETENTION_YEARS
 * 목적: 연구 보관 기간(년).
 * 근거: 기획 — 최종기획서 5장 "보관 3년"
 */
export const RESEARCH_RETENTION_YEARS = 3;

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: researchKey
 * 목적: 사용자 찾기 키를 만든다(uid를 그대로 두지 않으려고).
 * 인자: uid — 사용자 id
 *       secret — 비밀 키
 * 반환: 64자 16진수
 */
export const researchKey = (uid: string, secret: string): string =>
  createHmac('sha256', secret).update(uid).digest('hex');

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: archiveId
 * 목적: 보관 문서 id. 같은 세션을 다시 열어 끝내면 같은 문서를 덮는다.
 * 인자: key — 찾기 키
 *       sessionId — 세션 id
 */
export const archiveId = (key: string, sessionId: string): string =>
  createHash('sha256').update(`${key}:${sessionId}`).digest('hex').slice(0, 40);

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: hasResearchConsent
 * 목적: 사용자 문서가 지금 버전 연구 보관에 동의했는지 본다.
 * 인자: user — 사용자 문서 값(없으면 undefined)
 */
export function hasResearchConsent(user: DocumentData | undefined): boolean {
  const research = user?.consents?.research;
  return research?.agreed === true && research?.version === RESEARCH_CONSENT_VERSION;
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: isCrisisSession
 * 목적: 위기 세션인지 본다(보관하지 않는다).
 * 인자: session — 세션 문서 값
 */
export const isCrisisSession = (session: DocumentData): boolean =>
  session.crisisFlagged === true || (typeof session.crisisLevelMax === 'number' && session.crisisLevelMax >= 2);

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 클래스: ArchiveDraft
 * 목적: 저장할 보관 내용(가명처리 뒤).
 */
export interface ArchiveDraft {
  book: { title: string; author: string };
  month: string;
  mode: string;
  tone: string;
  turnCount: number;
  turns: { role: 'user' | 'gaegul'; text: string }[];
  replaced: number;
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: buildArchive
 * 목적: 세션과 메시지로 보관 내용을 만든다.
 *       - 위기 세션이거나 실제 감상(`isIndexableAnswer`)이 없으면 null
 *       - 개굴이의 위기 안내(kind crisis)와 빈 말은 넣지 않는다
 *       - 날짜는 달까지만 남긴다
 * 인자: session — 세션 문서 값
 *       messages — 세션 메시지
 *       names — 가명처리할 이름(닉네임·표시 이름)
 * 반환: 보관 내용. 보관하지 않으면 null
 */
export function buildArchive(session: DocumentData, messages: ChatMessage[], names: string[]): ArchiveDraft | null {
  if (isCrisisSession(session)) return null;
  if (!messages.some(isIndexableAnswer)) return null;
  let replaced = 0;
  const clean = (text: string) => { const out = pseudonymize(text, names); replaced += out.replaced; return out.text; };
  const turns = [...messages].sort((a, b) => a.order - b.order)
    .filter((m) => typeof m.content === 'string' && m.content.trim() && m.kind !== 'crisis')
    .map((m) => ({ role: m.role === 'user' ? 'user' as const : 'gaegul' as const, text: clean(m.content) }));
  const date = typeof session.date === 'string' ? session.date : '';
  return {
    book: { title: String(session.bookTitle ?? ''), author: String(session.author ?? '') },
    month: /^\d{4}-\d{2}/u.test(date) ? date.slice(0, 7) : '',
    mode: String(session.mode ?? 'daily'),
    tone: String(session.tone ?? 'basic'),
    turnCount: typeof session.turnCount === 'number' ? session.turnCount : turns.filter((t) => t.role === 'user').length,
    turns,
    replaced,
  };
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: expireAfterYears
 * 목적: 지금부터 몇 년 뒤 시각(TTL 정책이 지운다).
 * 인자: now — 지금(밀리초)
 *       years — 년 수
 */
export function expireAfterYears(now: number, years: number): Timestamp {
  const date = new Date(now);
  date.setUTCFullYear(date.getUTCFullYear() + years);
  return Timestamp.fromDate(date);
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 클래스: ArchiveDeps
 * 목적: 보관에 쓰는 것(비밀 키, 시계, 로그인 표시 이름 읽기).
 */
export interface ArchiveDeps {
  secret: string;
  now: () => number;
  displayName: (uid: string) => Promise<string | null>;
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: archiveSession
 * 목적: 끝난 세션 하나를 보관한다. 동의가 없거나 보관하지 않을 세션이면 그
 *       세션의 기존 보관 문서를 지운다(다시 연 세션에 위기가 생긴 경우 등).
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 *       deps — 비밀 키·시계·표시 이름
 * 반환: 상태(saved·no-consent·skipped·not-ended·no-key)와 바꾼 개수
 */
export async function archiveSession(uid: string, sessionId: string, deps: ArchiveDeps):
    Promise<{ status: string; turns: number; replaced: number }> {
  if (!deps.secret) return { status: 'no-key', turns: 0, replaced: 0 };
  const db = getFirestore();
  const key = researchKey(uid, deps.secret);
  const ref = db.doc(researchDoc(archiveId(key, sessionId)));
  const user = (await db.doc(`users/${uid}`).get()).data();
  if (!hasResearchConsent(user)) { await ref.delete(); return { status: 'no-consent', turns: 0, replaced: 0 }; }
  const session = (await db.doc(`users/${uid}/sessions/${sessionId}`).get()).data();
  if (!session || session.status !== 'ended') return { status: 'not-ended', turns: 0, replaced: 0 };
  const messages = (await db.collection(`users/${uid}/sessions/${sessionId}/messages`).orderBy('order').get())
    .docs.map((d) => d.data() as ChatMessage);
  const names = [typeof user?.nickname === 'string' ? user.nickname : '', (await deps.displayName(uid)) ?? '']
    .filter(Boolean);
  const draft = buildArchive(session, messages, names);
  if (!draft) { await ref.delete(); return { status: 'skipped', turns: 0, replaced: 0 }; }
  const now = deps.now();
  const { replaced, ...content } = draft;
  await ref.set({
    researchKey: key, ...content, consentVersion: RESEARCH_CONSENT_VERSION, pseudonymVersion: PSEUDONYM_VERSION,
    createdAt: Timestamp.fromMillis(now), expireAt: expireAfterYears(now, RESEARCH_RETENTION_YEARS),
  });
  return { status: 'saved', turns: draft.turns.length, replaced };
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: deleteSessionArchive
 * 목적: 세션 하나의 보관 문서를 지운다(세션이 지워졌거나 위기 표시가 붙음).
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 *       secret — 비밀 키
 */
export async function deleteSessionArchive(uid: string, sessionId: string, secret: string): Promise<void> {
  if (!secret) return;
  await getFirestore().doc(researchDoc(archiveId(researchKey(uid, secret), sessionId))).delete();
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: deleteUserResearch
 * 목적: 한 사용자의 연구 보관 문서를 모두 지운다(탈퇴·동의 철회).
 * 인자: uid — 사용자 id
 *       secret — 비밀 키(없으면 아무것도 하지 않는다)
 * 반환: 지운 문서 수
 */
export async function deleteUserResearch(uid: string, secret: string): Promise<number> {
  if (!secret) return 0;
  const db = getFirestore();
  const snap = await db.collection(RESEARCH_ARCHIVE).where('researchKey', '==', researchKey(uid, secret)).get();
  for (let i = 0; i < snap.docs.length; i += 400) {
    const batch = db.batch();
    snap.docs.slice(i, i + 400).forEach((d) => batch.delete(d.ref));
    await batch.commit();
  }
  return snap.size;
}
