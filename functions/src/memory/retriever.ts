import { getFirestore } from 'firebase-admin/firestore';
import { AiClient } from '../ai/gemini';
import { EMBEDDING_DIMENSIONS, MEMORY_SEARCH_TIMEOUT_MS } from '../core/limits';
import { memoryBlocksPath, memoryChunksPath } from './indexer';
import { RANK_CONFIG, RankConfig } from './rank_config';

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 목적: 개인 기억 검색. 순서는 다음과 같다.
 *       1. 질의 임베딩(RETRIEVAL_QUERY)과 막힌 연결 목록을 함께 읽는다
 *       2. 같은 책 상위 10개와 다른 책 상위 10개를 벡터 검색(COSINE)으로 함께
 *          가져온다. 검색은 늘 `users/{uid}/memoryChunks` 안에서만 한다(다른
 *          사용자 기록으로 가는 경로가 없다)
 *       3. 거르기: 지금 세션(과 같은 이야기의 카드), 막힌 연결, 다 읽지 않은 같은
 *          책에서 지금 위치보다 뒤에서 남긴 기록
 *       4. 규칙 리랭킹(유사도 + 최근성 + 같은 책) → MMR로 비슷한 청크 줄이기 →
 *          상위 3개 → 유사도 임계값
 *       시간 제한(1.5초)을 넘거나 실패하면 빈 결과를 돌려준다. 로그에는 개수·
 *       점수·시간만 남긴다(질의문·청크 원문 없음).
 * 근거: 기획 — 최종기획서 5장 RAG "검색", 08단계 결정 "검색"
 */

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 클래스: MemoryCandidate
 * 목적: 벡터 검색으로 가져온 후보 청크 하나.
 */
export interface MemoryCandidate {
  id: string;
  sourceType: string;
  sourceId: string;
  bookKey: string;
  bookTitle: string;
  date: string;
  text: string;
  said: string;
  before: string;
  after: string;
  readPercent: number | null;
  similarity: number;
  sameBook: boolean;
  vector: number[];
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 클래스: MemoryHit
 * 목적: 대화에 넣을 기억 하나(벡터 대신 최종 점수).
 */
export type MemoryHit = Omit<MemoryCandidate, 'vector'> & { score: number };

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 수정: 2026-12-01 02:04 · 박건준
 * 클래스: RetrieveInput
 * 목적: 검색 입력.
 *       - query: 질의문(`memoryQuery`로 만든다)
 *       - sessionId: 지금 세션(거른다)
 *       - entryId: 지금 세션의 하루 카드(거른다. 마무리 대화는 null)
 *       - bookKey: 지금 책 키(ISBN, 없으면 `book:{bookId}`)
 *       - position: 지금 읽은 위치(%), 모르면 null
 *       - completed: 지금 책을 다 읽었는지
 */
export interface RetrieveInput {
  query: string;
  sessionId: string;
  entryId?: string | null;
  bookKey: string;
  position: number | null;
  completed: boolean;
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 클래스: RetrieveResult
 * 목적: 검색 결과와 로그용 값.
 *       - reason: ok·empty(통과 없음)·timeout·error
 */
export interface RetrieveResult {
  hits: MemoryHit[];
  candidates: number;
  ms: number;
  reason: 'ok' | 'empty' | 'timeout' | 'error';
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 수정: 2026-11-30 21:53 · 박건준
 * 함수: memoryQuery
 * 목적: 질의문을 만든다. 최근 사용자 말 1~2개 + 세션 요약 앞부분(100자).
 *       마지막 말이 15자 이상이면 그 말만, 짧으면 그 앞 말을 붙인다.
 * 인자: recentUserTexts — 최근 실제 감상(오래된 것부터)
 *       summary — 세션 롤링 요약
 * 반환: 질의문
 * 근거: 미확인 — 07·08단계 실제 확인에서 앞 말("내 생각은 그대로야" 같은
 *       선택지 답)을 늘 붙이면 유사도가 떨어져 맞는 기억을 놓쳤다. 평가 세트는
 *       마지막 말 하나로 쟀다
 */
export function memoryQuery(recentUserTexts: string[], summary: string): string {
  const texts = recentUserTexts.map((t) => t.trim()).filter(Boolean);
  const last = texts[texts.length - 1] ?? '';
  const said = [...last].length >= 15 || texts.length < 2 ? last : `${texts[texts.length - 2]} ${last}`;
  const head = [...summary.trim()].slice(0, 100).join('');
  return head ? `${said}\n${head}` : said;
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 함수: cosine
 * 목적: 두 벡터의 코사인 유사도(정규화하지 않은 임베딩도 맞게 센다).
 * 인자: a, b — 벡터
 * 반환: -1~1
 */
export function cosine(a: number[], b: number[]): number {
  let dot = 0, na = 0, nb = 0;
  for (let i = 0; i < Math.min(a.length, b.length); i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  return na && nb ? dot / Math.sqrt(na * nb) : 0;
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 함수: fetchCandidates
 * 목적: 같은 책·다른 책 후보를 벡터 검색으로 함께 가져온다. 다른 책은 책
 *       구분 없이 `otherFetch`개를 가져와 같은 책을 빼고 `otherBookK`개를
 *       남긴다(벡터 검색 앞 거르기에 "같지 않음" 조건을 쓰지 않는다).
 * 인자: uid — 사용자 id(이 사용자 모음 안에서만 찾는다)
 *       vector — 질의 벡터
 *       bookKey — 지금 책 키
 *       config — 조정값
 * 반환: 후보(중복 없음, 거르기 전)
 */
export async function fetchCandidates(uid: string, vector: number[], bookKey: string,
    config: RankConfig = RANK_CONFIG): Promise<MemoryCandidate[]> {
  const col = getFirestore().collection(memoryChunksPath(uid));
  const nearest = { vectorField: 'embedding', queryVector: vector, distanceMeasure: 'COSINE' as const,
    distanceResultField: 'distance' };
  // → 외부 API: Firestore 벡터 검색(같은 책, 책 구분 없음)
  const [same, any] = await Promise.all([
    col.where('bookKey', '==', bookKey).findNearest({ ...nearest, limit: config.sameBookK }).get(),
    col.findNearest({ ...nearest, limit: config.otherFetch }).get(),
  ]);
  const toCandidate = (d: FirebaseFirestore.QueryDocumentSnapshot): MemoryCandidate => {
    const text = (k: string) => (typeof d.get(k) === 'string' ? d.get(k) as string : '');
    const embedding = d.get('embedding') as { toArray?: () => number[] } | undefined;
    return { id: d.id, sourceType: text('sourceType'), sourceId: text('sourceId'), bookKey: text('bookKey'),
      bookTitle: text('bookTitle'), date: text('date'), text: text('text'), said: text('said'), before: text('before'),
      after: text('after'), readPercent: typeof d.get('readPercent') === 'number' ? d.get('readPercent') as number : null,
      similarity: 1 - Number(d.get('distance') ?? 1), sameBook: text('bookKey') === bookKey,
      vector: embedding?.toArray?.() ?? [] };
  };
  const others = any.docs.map(toCandidate).filter((c) => !c.sameBook).slice(0, config.otherBookK);
  return [...same.docs.map(toCandidate), ...others];
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 수정: 2026-12-01 02:04 · 박건준
 * 함수: filterCandidates
 * 목적: 쓰면 안 되는 후보를 거른다.
 *       - 지금 세션 청크와 지금 하루 카드 청크(sourceId가 세션 id·하루 카드 id)
 *       - 막힌 연결(`memoryBlocks`의 청크 id)
 *       - 같은 책을 다 읽지 않았을 때, 지금 위치보다 `spoilerMarginPercent`
 *         넘게 뒤에서 남긴 기록(남길 때의 읽은 위치로 본다. 위치를 모르면
 *         거르지 않는다)
 * 인자: candidates — 후보
 *       context — 세션 id·막힌 id·위치·완독 여부
 *       config — 조정값
 * 반환: 남은 후보
 */
export function filterCandidates(candidates: MemoryCandidate[], context: { sessionId: string; entryId?: string | null;
    blocked: Set<string>; position: number | null; completed: boolean }, config: RankConfig = RANK_CONFIG): MemoryCandidate[] {
  return candidates.filter((c) => {
    if (c.sourceId === context.sessionId || (!!context.entryId && c.sourceId === context.entryId) ||
        context.blocked.has(c.id)) return false;
    if (c.sameBook && !context.completed && context.position !== null && c.readPercent !== null &&
        c.readPercent > context.position + config.spoilerMarginPercent) return false;
    return true;
  });
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 함수: rankCandidates
 * 목적: 규칙 리랭킹 → MMR → 상위 K → 임계값.
 *       - 점수 = 유사도×w1 + 최근성(반감기 감쇠)×w2 + 같은 책×w3
 *       - MMR: λ×점수 − (1−λ)×이미 고른 청크와의 최대 유사도가 큰 것부터 고른다
 *       - 같은 책은 minSimilarity, 다른 책은 minSimilarityOther를 넘어야 한다
 * 인자: candidates — 거른 후보
 *       nowMs — 지금 시각(최근성 계산)
 *       config — 조정값
 * 반환: 대화에 넣을 기억(점수 높은 순, 최대 topK)
 */
export function rankCandidates(candidates: MemoryCandidate[], nowMs: number, config: RankConfig = RANK_CONFIG): MemoryHit[] {
  const scored = candidates.map((c) => {
    const age = c.date ? Math.max(0, (nowMs - Date.parse(`${c.date}T00:00:00+09:00`)) / 86_400_000) : 365;
    const recency = Math.pow(0.5, age / config.recencyHalfLifeDays);
    const score = config.weights.similarity * c.similarity + config.weights.recency * recency +
      config.weights.sameBook * (c.sameBook ? 1 : 0);
    return { c, score };
  });
  const picked: { c: MemoryCandidate; score: number }[] = [];
  const pool = [...scored];
  while (picked.length < config.topK && pool.length > 0) {
    let best = 0, bestValue = -Infinity;
    pool.forEach((item, i) => {
      const overlap = picked.length ? Math.max(...picked.map((p) => cosine(item.c.vector, p.c.vector))) : 0;
      const value = config.mmrLambda * item.score - (1 - config.mmrLambda) * overlap;
      if (value > bestValue) { bestValue = value; best = i; }
    });
    picked.push(pool.splice(best, 1)[0]);
  }
  return picked
    .filter(({ c }) => c.similarity >= (c.sameBook ? config.minSimilarity : config.minSimilarityOther))
    .sort((a, b) => b.score - a.score)
    .map(({ c, score }) => {
      const { vector: _vector, ...rest } = c;
      return { ...rest, score: Math.round(score * 1000) / 1000 };
    });
}

/**
 * 작성: 2026-11-30 21:42 · 박건준
 * 수정: 2026-12-01 02:04 · 박건준
 * 함수: retrieveMemories
 * 목적: 기억을 찾는다(이 파일 머리 주석의 순서). 시간 제한을 넘거나 실패하면
 *       빈 결과다(대화는 기억 없이 이어 간다).
 * 인자: uid — 사용자 id
 *       input — 질의·세션·책·위치
 *       deps — AI·임베딩 모델·시계·시간 제한·조정값
 * 반환: 검색 결과
 */
export async function retrieveMemories(uid: string, input: RetrieveInput, deps: { ai: AiClient; embeddingModel: string;
    now: () => number; timeoutMs?: number; config?: RankConfig }): Promise<RetrieveResult> {
  const started = deps.now();
  const config = deps.config ?? RANK_CONFIG;
  if (!input.query.trim()) return { hits: [], candidates: 0, ms: 0, reason: 'empty' };
  const work = (async (): Promise<RetrieveResult> => {
    const [vector, blockedSnap] = await Promise.all([
      // → 외부 API: Vertex AI 임베딩(질의)
      deps.ai.embed(deps.embeddingModel, input.query, EMBEDDING_DIMENSIONS, 'RETRIEVAL_QUERY'),
      getFirestore().collection(memoryBlocksPath(uid)).select().get(),
    ]);
    const blocked = new Set(blockedSnap.docs.map((d) => d.id));
    const candidates = await fetchCandidates(uid, vector, input.bookKey, config);
    const kept = filterCandidates(candidates, { sessionId: input.sessionId, entryId: input.entryId, blocked, position: input.position,
      completed: input.completed }, config);
    const hits = rankCandidates(kept, deps.now(), config);
    return { hits, candidates: candidates.length, ms: deps.now() - started, reason: hits.length ? 'ok' : 'empty' };
  })();
  let timer: NodeJS.Timeout | undefined;
  const timeout = new Promise<RetrieveResult>((resolve) => {
    timer = setTimeout(() => resolve({ hits: [], candidates: 0, ms: deps.now() - started, reason: 'timeout' }),
      deps.timeoutMs ?? MEMORY_SEARCH_TIMEOUT_MS);
  });
  try {
    return await Promise.race([work, timeout]);
  } catch {
    return { hits: [], candidates: 0, ms: deps.now() - started, reason: 'error' };
  } finally {
    clearTimeout(timer);
    work.catch(() => undefined); // 시간 초과 뒤에 끝난 실패는 버린다
  }
}
