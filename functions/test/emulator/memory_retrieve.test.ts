import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { EMBEDDING_DIMENSIONS } from '../../src/core/limits';
import { RANK_CONFIG, RankConfig } from '../../src/memory/rank_config';
import { memoryQuery, retrieveMemories } from '../../src/memory/retriever';
import { resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-30 21:45 · 박건준
// 수정: 2026-11-30 22:58 · 박건준
// 목적: 개인 기억 검색(거르기, 리랭킹·MMR 순서, 임계값 미달·시간 초과 때 빈
//       결과, 다른 사용자 기록으로 가지 않음)을 확인한다. 벡터는 손으로 만든
//       값이라 유사도를 미리 계산할 수 있다(질의 = e0).

const UID = 'user-retrieve';
const SESSION = 'review_now';
const BOOK = '9788936433598';
const DAY = new Date(Date.now() + 9 * 3_600_000).toISOString().slice(0, 10);

/** 1536차원 벡터: e0 + 주어진 축에 값 */
function vec(extra: [number, number][] = []): number[] {
  const v = Array.from({ length: EMBEDDING_DIMENSIONS }, () => 0);
  v[0] = 1;
  for (const [i, value] of extra) v[i] = value;
  return v;
}

/** 질의 임베딩은 늘 e0을 돌려주는 가짜(지연을 줄 수 있다) */
function fakeAi(delayMs = 0): AiClient {
  return {
    searchText: async () => { throw new Error('안 씀'); },
    json: async () => { throw new Error('안 씀'); },
    embed: async () => { if (delayMs) await new Promise((r) => setTimeout(r, delayMs)); return vec(); },
  };
}

/** 청크 하나를 넣는다 */
async function chunk(id: string, vector: number[], extra: Record<string, unknown> = {}, uid = UID) {
  await getFirestore().doc(`users/${uid}/memoryChunks/${id}`).set({ sourceType: 'session', sourceId: `old_${id}`,
    bookKey: BOOK, bookTitle: '채식주의자', date: DAY, text: `원문 ${id}`, said: `말 ${id}`, before: '', after: '',
    readPercent: 30, embedding: FieldValue.vector(vector), ...extra });
}

const config: RankConfig = { ...RANK_CONFIG, weights: { similarity: 1, recency: 0, sameBook: 0.05 }, mmrLambda: 0.5 };
const input = { query: '영혜가 답답했어', sessionId: SESSION, bookKey: BOOK, position: 40, completed: false };
const run = (options: { delayMs?: number; timeoutMs?: number; config?: RankConfig; completed?: boolean } = {}) =>
  retrieveMemories(UID, { ...input, completed: options.completed ?? false }, { ai: fakeAi(options.delayMs), embeddingModel: 'm',
    now: () => Date.now(), timeoutMs: options.timeoutMs ?? 5_000, config: options.config ?? config });

describe('개인 기억 검색', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => {
    await resetFirestore();
    await chunk('s1', vec([[1, 0.3]]));                       // 같은 책, 유사도 0.958
    await chunk('s2', vec([[1, 0.32]]));                      // s1과 거의 같다(0.952)
    await chunk('o1', vec([[2, 0.5]]), { bookKey: '9791161571188', bookTitle: '불편한 편의점' }); // 0.894
    await chunk('o3', vec([[3, 0.6]]), { bookKey: '9788937460449', bookTitle: '데미안' });       // 0.857
    await chunk('o2', vec([[4, 3]]), { bookKey: '9788937460449' });                              // 0.316
    await chunk('now', vec(), { sourceId: SESSION });          // 지금 세션
    await chunk('blocked_1', vec([[6, 0.05]]));                // 막힌 연결
    await chunk('spoiler', vec([[5, 0.1]]), { readPercent: 90 }); // 지금(40%)보다 뒤에서 남긴 기록
    await getFirestore().doc(`users/${UID}/memoryBlocks/blocked_1`).set({ sessionId: 'old' });
    await chunk('stranger', vec(), {}, 'someone-else');        // 다른 사용자(같은 벡터)
  });

  it('지금 세션·막힌 연결·책갈피 뒤 기록·다른 사용자 기록을 거르고, MMR로 거의 같은 청크를 뺀다', async () => {
    const result = await run();
    expect(result.reason).toBe('ok');
    expect(result.hits.map((h) => h.id)).toEqual(['s1', 'o1', 'o3']);
    expect(result.hits[0]).toMatchObject({ bookTitle: '채식주의자', said: '말 s1', sameBook: true });
    expect(result.hits.every((h) => !('vector' in h))).toBe(true);
  });

  it('다 읽은 책이면 책갈피 뒤 기록도 쓴다', async () => {
    const ids = (await run({ completed: true, config: { ...config, topK: 5 } })).hits.map((h) => h.id);
    expect(ids).toContain('spoiler');
    expect(ids).not.toContain('now');
    expect(ids).not.toContain('blocked_1');
  });

  it('임계값을 넘는 것이 없으면 빈 결과다', async () => {
    const result = await run({ config: { ...config, minSimilarity: 0.99, minSimilarityOther: 0.99 } });
    expect(result).toMatchObject({ hits: [], reason: 'empty' });
  });

  it('시간 제한을 넘으면 빈 결과다', async () => {
    const result = await run({ delayMs: 300, timeoutMs: 50 });
    expect(result).toMatchObject({ hits: [], reason: 'timeout' });
  });

  it('질의문은 마지막 말(짧으면 앞 말까지)과 요약 앞부분 100자다', () => {
    const long = '영혜가 끝까지 버티는 모습이 대단해 보였어';
    expect(memoryQuery(['내 생각은 그대로야', long], '')).toBe(long);
    expect(memoryQuery(['하나', '둘', '짧은 말'], '')).toBe('둘 짧은 말');
    expect(memoryQuery(['둘'], '가'.repeat(200))).toBe(`둘\n${'가'.repeat(100)}`);
  });
});
