import { DocumentData } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { onDocumentDeleted, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { vertexClient } from '../ai/gemini';
import { MEMORY_MAX_INSTANCES, REGION } from '../core/limits';
import { readAiModels, readSettings } from '../core/params';
import { deleteSourceChunks, indexCard, IndexDeps, indexSession, purgeUserMemory } from './indexer';

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 목적: 개인 기억 색인 트리거(`indexMemory` 묶음).
 *       - indexMemorySession: 세션이 ended로 바뀌거나, 위기 표시가 붙거나,
 *         지워질 때
 *       - indexMemoryCard: 이야기가 draft·completed로 저장되거나 내용이 바뀌거나,
 *         지워질 때
 *       - purgeMemory: 사용자 문서가 지워질 때(회원탈퇴) 기억을 모두 지운다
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
 * 작성: 2026-11-30 21:30 · 박건준
 * 함수: cardDecision
 * 목적: 이야기 문서 변경에서 할 일을 정한다. 대화 중(status chat)에는 서버가
 *       미리보기를 쓰므로 무시한다.
 *       - 문서가 지워짐 → delete
 *       - draft·completed이고 상태·제목·본문·요약 중 하나가 바뀜 → index
 * 인자: before, after — 변경 전후 문서 값
 * 반환: index·delete·ignore
 */
export function cardDecision(before: DocumentData | undefined, after: DocumentData | undefined): 'index' | 'delete' | 'ignore' {
  if (!after) return before ? 'delete' : 'ignore';
  if (!['draft', 'completed'].includes(after.status)) return 'ignore';
  if (!before) return 'index';
  const summary = (d: DocumentData) => (d.storyDetails as { summary?: unknown } | undefined)?.summary ?? '';
  return before.status !== after.status || before.title !== after.title || before.body !== after.body ||
    summary(before) !== summary(after) ? 'index' : 'ignore';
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
 * 작성: 2026-11-30 21:30 · 박건준
 * 함수: indexMemoryCard
 * 목적: `users/{uid}/reviews/{reviewId}` 변경 → 카드 청크 색인·삭제.
 *       이야기를 지우면 같은 이야기의 대화 청크도 지운다(`indexCard`).
 */
export const indexMemoryCard = onDocumentWritten({ ...OPTIONS, document: 'users/{uid}/reviews/{reviewId}' },
  async (event) => {
    const decision = cardDecision(event.data?.before.data(), event.data?.after.data());
    if (decision === 'ignore') return;
    const { uid, reviewId } = event.params;
    const started = Date.now();
    const result = await indexCard(uid, reviewId, indexDeps());
    logger.info('indexMemory', { source: 'card', uid: uid.slice(0, 6), ...result, ms: Date.now() - started });
  });

/**
 * 작성: 2026-11-30 21:30 · 박건준
 * 함수: purgeMemory
 * 목적: `users/{uid}` 문서가 지워지면(회원탈퇴) 기억 청크와 막힌 연결을 모두
 *       지운다. 앱은 이 모음을 읽을 수 없어 직접 지우지 못한다.
 * 근거: 기획 — 08단계 결정 "규칙: memoryChunks는 앱 읽기·쓰기 모두 거부. 탈퇴는
 *       서버 경로로 지운다"
 */
export const purgeMemory = onDocumentDeleted({ ...OPTIONS, document: 'users/{uid}' },
  async (event) => purgeUserMemory(event.params.uid));
