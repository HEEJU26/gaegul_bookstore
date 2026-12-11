import { DocumentData } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { onDocumentDeleted, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { vertexClient } from '../ai/gemini';
import { MEMORY_MAX_INSTANCES, REGION } from '../core/limits';
import { readAiModels, readSettings } from '../core/params';
import { deleteEntrySessions, deleteSourceChunks, indexBookCard, indexDaily, IndexDeps, indexSession, purgeUserMemory }
  from './indexer';

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 수정: 2026-12-01 02:28 · 박건준
 * 목적: 개인 기억 색인 트리거(`indexMemory` 묶음).
 *       - indexMemorySession: 세션이 ended로 바뀌거나, 위기 표시가 붙거나,
 *         지워질 때
 *       - indexMemoryDaily: 하루 카드가 ready가 되거나 한 줄·본문이 바뀌거나,
 *         지워질 때(지우면 묶인 세션·메시지·청크까지)
 *       - indexMemoryBookCard: 책 카드가 ready가 되거나 제목·요약·본문이
 *         바뀌거나, 지워질 때(지우면 이전 판·청크까지)
 *       - purgeMemory: 사용자 문서가 지워질 때(회원탈퇴) 앱이 지우지 못하는
 *         데이터를 지운다
 *       세 트리거 모두 재시도하지 않는다. kill switch·하루 상한으로 미룬 색인은
 *       다음 저장 때 다시 한다. 이 트리거들은 `memoryChunks`만 쓰므로 자기
 *       자신을 다시 부르지 않는다.
 * 근거: 기획 — 최종기획서 5장 Cloud Functions "indexMemory: sessions·cards
 *       onWrite", 08단계 결정 "재시도는 끄고, kill switch가 켜져 있으면 건너뛴다"
 */

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 함수: sessionDecision
 * 목적: 세션 문서 변경에서 할 일을 정한다. 대화 한 턴마다 세션이 바뀌므로
 *       대부분은 ignore다.
 *       - 문서가 지워짐 → delete
 *       - 위기 표시가 새로 붙음 → delete(위기 세션은 색인하지 않는다)
 *       - ended로 바뀜 → index
 * 인자: before, after — 변경 전후 문서 값(없으면 undefined)
 * 반환: index·delete·ignore
 */
export function sessionDecision(before: DocumentData | undefined, after: DocumentData | undefined): 'index' | 'delete' | 'ignore' {
  if (!after) return before ? 'delete' : 'ignore';
  if (after.crisisFlagged === true) return before?.crisisFlagged === true ? 'ignore' : 'delete';
  if (after.status === 'ended' && before?.status !== 'ended') return 'index';
  return 'ignore';
}

/**
 * 작성: 2026-12-01 02:28 · 박건준
 * 함수: cardDecision
 * 목적: 카드 문서(하루 카드·책 카드) 변경에서 할 일을 정한다. 만드는 중 단계
 *       갱신·형광펜·꾸미기는 무시한다.
 *       - 문서가 지워짐 → delete
 *       - ready이고 상태나 내용 필드(fields)가 바뀜 → index
 * 인자: before, after — 변경 전후 문서 값
 *       fields — 내용 필드(하루 카드 oneLine·body, 책 카드 title·summary·body)
 * 반환: index·delete·ignore
 */
export function cardDecision(before: DocumentData | undefined, after: DocumentData | undefined,
    fields: string[]): 'index' | 'delete' | 'ignore' {
  if (!after) return before ? 'delete' : 'ignore';
  if (after.status !== 'ready') return 'ignore';
  if (!before || before.status !== 'ready') return 'index';
  return fields.some((f) => before[f] !== after[f]) ? 'index' : 'ignore';
}

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 함수: indexDeps
 * 목적: 배포 환경의 색인 의존성(Vertex AI, 임베딩 모델, 일일 임계치).
 */
function indexDeps(): IndexDeps {
  return { ai: vertexClient(), embeddingModel: readAiModels().embedding, now: () => Date.now(),
    dailyLimit: readSettings().dailyLimit };
}

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 변수: OPTIONS
 * 목적: 세 트리거 공통 옵션. 서울, 동시 인스턴스 5, 재시도 없음, 2분.
 */
const OPTIONS = { region: REGION, maxInstances: MEMORY_MAX_INSTANCES, retry: false, timeoutSeconds: 120, memory: '256MiB' as const };

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 함수: indexMemorySession
 * 목적: `users/{uid}/sessions/{sessionId}` 변경 → 대화 청크 색인·삭제.
 */
export const indexMemorySession = onDocumentWritten({ ...OPTIONS, document: 'users/{uid}/sessions/{sessionId}' },
  async (event) => {
    const decision = sessionDecision(event.data?.before.data(), event.data?.after.data());
    if (decision === 'ignore') return;
    const { uid, sessionId } = event.params;
    const started = Date.now();
    const result = decision === 'delete'
      ? { status: 'deleted', deleted: await deleteSourceChunks(uid, 'session', sessionId) }
      : await indexSession(uid, sessionId, indexDeps());
    logger.info('indexMemory', { source: 'session', uid: uid.slice(0, 6), ...result, ms: Date.now() - started });
  });

/**
 * 작성: 2026-12-01 02:28 · 박건준
 * 함수: indexMemoryDaily
 * 목적: `users/{uid}/dailyEntries/{entryId}` 변경 → 하루 카드 청크 색인·삭제.
 *       카드를 지우면 그 카드에 묶인 세션(메시지 포함)과 대화 청크도 지운다.
 */
export const indexMemoryDaily = onDocumentWritten({ ...OPTIONS, document: 'users/{uid}/dailyEntries/{entryId}' },
  async (event) => {
    const before = event.data?.before.data();
    const decision = cardDecision(before, event.data?.after.data(), ['oneLine', 'body']);
    if (decision === 'ignore') return;
    const { uid, entryId } = event.params;
    const started = Date.now();
    const sessions = decision === 'delete' && Array.isArray(before?.sessionIds)
      ? await deleteEntrySessions(uid, (before.sessionIds as unknown[]).filter((s): s is string => typeof s === 'string')) : 0;
    const result = await indexDaily(uid, entryId, indexDeps());
    logger.info('indexMemory', { source: 'daily', uid: uid.slice(0, 6), ...result, sessions, ms: Date.now() - started });
  });

/**
 * 작성: 2026-12-01 02:28 · 박건준
 * 함수: indexMemoryBookCard
 * 목적: `users/{uid}/bookCards/{bookKey}` 변경 → 책 카드 청크 색인·삭제(지우면
 *       이전 판까지). 하루 카드는 남는다.
 */
export const indexMemoryBookCard = onDocumentWritten({ ...OPTIONS, document: 'users/{uid}/bookCards/{bookKey}' },
  async (event) => {
    const decision = cardDecision(event.data?.before.data(), event.data?.after.data(), ['title', 'summary', 'body']);
    if (decision === 'ignore') return;
    const { uid, bookKey } = event.params;
    const started = Date.now();
    const result = await indexBookCard(uid, bookKey, indexDeps());
    logger.info('indexMemory', { source: 'book', uid: uid.slice(0, 6), ...result, ms: Date.now() - started });
  });

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 수정: 2026-12-01 02:04 · 박건준
 * 함수: purgeMemory
 * 목적: `users/{uid}` 문서가 지워지면(회원탈퇴) 기억 청크·막힌 연결·책 카드
 *       이전 판을 지운다. 앱은 이 모음을 읽거나 지울 수 없다.
 * 근거: 기획 — 08단계 결정 "규칙: memoryChunks는 앱 읽기·쓰기 모두 거부. 탈퇴는
 *       서버 경로로 지운다"
 */
export const purgeMemory = onDocumentDeleted({ ...OPTIONS, document: 'users/{uid}' },
  async (event) => purgeUserMemory(event.params.uid));
