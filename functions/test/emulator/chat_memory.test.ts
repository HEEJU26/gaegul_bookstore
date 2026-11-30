import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { EMBEDDING_DIMENSIONS } from '../../src/core/limits';
import { chatTurn, ChatDeps, startSession } from '../../src/chat/session';
import { CONNECTION_DENY } from '../../src/chat/turn_rules';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-30 22:05 · 박건준
// 목적: 대화의 지난 기록 연결(세션당 1회, 위기 때 미사용, 부정하면 막고 다시
//       쓰지 않음, 근거 없는 연결 버림)과 세션이 센 감상 수를 확인한다. AI는
//       프롬프트에 지난 기록이 있으면 그 기록으로 연결 질문을 하는 가짜다.

const UID = 'user-connect';
const BOOK = 'book_doc_1';
const ISBN = '9788936433598';
const SAID = '친구를 끝까지 도운 장면이 따뜻했어';

/** 1536차원 e0 벡터(질의·청크 모두 같아 유사도 1) */
const E0 = Array.from({ length: EMBEDDING_DIMENSIONS }, (_, i) => (i === 0 ? 1 : 0));

/**
 * 가짜 AI. options.badQuote면 첫 연결 답의 근거를 지어낸다.
 * options.crisisLevel은 위기 프리필터 후보 문장의 판정 단계다.
 */
function fakeAi(options: { badQuote?: boolean; crisisLevel?: number } = {}) {
  const prompts: string[] = [];
  let n = 0;
  let bad = !!options.badQuote;
  const usage = { promptTokens: 1, outputTokens: 1, totalTokens: 2 };
  const ai: AiClient = {
    searchText: async () => { throw new Error('안 씀'); },
    embed: async () => E0,
    json: async (_model, prompt) => {
      if (prompt.includes('안전 판정기')) return { text: JSON.stringify({ level: options.crisisLevel ?? 0 }), sources: [], usage };
      if (prompt.includes('독서 대화를 마무리한다')) {
        return { text: JSON.stringify({ lingeringQuestion: '', summary: '' }), sources: [], usage };
      }
      prompts.push(prompt);
      n++;
      const past = prompt.split('[지난 기록(사용자 본인, 참고 데이터)]\n')[1];
      if (past) {
        const memory = (JSON.parse(past.split('\n')[0]) as { id: string; said: string; bookTitle: string }[])[0];
        const quote = bad ? '친구를 미워했어' : memory.said.slice(0, 12);
        bad = false;
        return { text: JSON.stringify({ reply: `지난번 『${memory.bookTitle}』 이야기할 때 '${quote}'라고 했잖아. 이번 책에서도 그런 마음이 들었어?`,
          quote: '', choices: ['응 비슷했어'], perspective: 'normal', questionType: 'connection', memoryId: memory.id, memoryQuote: quote }),
        sources: [], usage };
      }
      return { text: JSON.stringify({ reply: `그 마음이 남았구나. 그 장면은 어땠어 ${n}?`, quote: '', choices: ['슬펐어', '기뻤어'],
        perspective: 'normal', questionType: 'emotion' }), sources: [], usage };
    },
  };
  return { ai, prompts };
}

const deps = (ai: AiClient): ChatDeps => ({ ai, models: { chat: 'c', crisis: 'k', embedding: 'e' }, now: () => Date.now() });
const say = (ai: AiClient, review: string, message: string, choiceIndex: number | null = null) =>
  chatTurn(UID, { sessionId: review, message, choiceIndex, tone: 'basic' }, deps(ai));
const memoryPrompts = (prompts: string[]) => prompts.filter((p) => p.includes('[지난 기록(사용자 본인'));

/** 서재 책·이야기·dossier와 다른 책의 지난 기억 청크 하나를 준비한다 */
async function seed(review = 'review_1') {
  const db = getFirestore();
  await db.doc(`users/${UID}`).set({ nickname: '테스트' });
  await db.doc(`users/${UID}/books/${BOOK}`).set({ bookId: ISBN, title: '채식주의자', author: '한강', status: 'reading' });
  await db.doc(`users/${UID}/reviews/${review}`).set({ bookTitle: '채식주의자', status: 'chat', sessionId: review });
  await db.doc(`users/${UID}/bookNotes/${BOOK}`).set({ page: 80, total: 200 });
  await db.doc(`bookDossiers/${ISBN}`).set({ status: 'ready', confidence: 'high', summary: '요약', themes: [], moods: [],
    characters: [], plotSegments: [] });
  await db.doc(`users/${UID}/memoryChunks/session_old_0`).set({ sourceType: 'session', sourceId: 'old', source: 'session:old',
    bookKey: '9788932917245', bookTitle: '어린 왕자', date: '2026-11-01', text: `나: ${SAID}`, said: SAID, before: '', after: '',
    readPercent: 100, embedding: FieldValue.vector(E0) });
}

/** 감상 세 개를 말해 연결 차례까지 간다(3번째 턴, 감상 3개) */
async function reachConnection(ai: AiClient, review = 'review_1') {
  await startSession(UID, { reviewId: review, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
  await say(ai, review, '영혜가 고기를 거부하는 장면이 답답했어');
  await say(ai, review, '가족들이 너무 강압적이라 화가 났어');
  return say(ai, review, '그래도 영혜가 끝까지 버틴 게 대단했어');
}

describe('지난 기록 연결', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); await seed(); });

  it('3번째 턴에 지난 기록으로 연결 질문을 한 번 하고, "그건 좀 달라" 선택지를 붙인다', async () => {
    const { ai, prompts } = fakeAi();
    const third = await reachConnection(ai);
    const reply = third.messages[1];
    expect(reply.questionType).toBe('connection');
    expect(reply.connection).toBe('session_old_0');
    expect(reply.content).toContain('『어린 왕자』');
    expect(reply.choices?.map((c) => c.label)).toEqual(['응 비슷했어', CONNECTION_DENY, '잘 모르겠어']);
    expect(memoryPrompts(prompts)).toHaveLength(1);
    await say(ai, 'review_1', '응 정말 비슷한 마음이었어');
    expect(memoryPrompts(prompts)).toHaveLength(1); // 세션당 1회
    expect(await readDoc(`users/${UID}/sessions/review_1`)).toMatchObject({ connectionUsed: true,
      connectionChunkId: 'session_old_0', memorySearches: 1, materialCount: 4 });
  });

  it('위기 1단계 이상인 세션에서는 기억을 찾지 않는다', async () => {
    const { ai, prompts } = fakeAi({ crisisLevel: 1 });
    await startSession(UID, { reviewId: 'review_1', bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, 'review_1', '요즘 너무 지쳐서 책도 겨우 읽었어');
    await say(ai, 'review_1', '가족들이 너무 강압적이라 화가 났어');
    await say(ai, 'review_1', '그래도 영혜가 끝까지 버틴 게 대단했어');
    await say(ai, 'review_1', '영혜 언니도 마음이 쓰였어');
    expect(memoryPrompts(prompts)).toHaveLength(0);
    expect((await readDoc(`users/${UID}/sessions/review_1`))?.memorySearches ?? 0).toBe(0);
  });

  it('"그건 좀 달라"를 고르면 그 기억을 막고, 다음 세션에서도 다시 쓰지 않는다', async () => {
    const { ai, prompts } = fakeAi();
    const third = await reachConnection(ai);
    const deny = third.messages[1].choices!.findIndex((c) => c.value === CONNECTION_DENY);
    await say(ai, 'review_1', CONNECTION_DENY, deny);
    expect(await readDoc(`users/${UID}/memoryBlocks/session_old_0`)).toMatchObject({ sessionId: 'review_1' });
    expect(prompts[prompts.length - 1]).toContain('[연결을 부정함]');
    expect((await readDoc(`users/${UID}/sessions/review_1`))?.materialCount).toBe(3); // 부정은 감상이 아니다
    await seed('review_2');
    await reachConnection(ai, 'review_2');
    expect(memoryPrompts(prompts)).toHaveLength(1); // 막힌 기억밖에 없어 두 번째 세션은 연결하지 않는다
  });

  it('직접 쓴 부정("그거 아닌데")도 연결을 막는다', async () => {
    const { ai } = fakeAi();
    await reachConnection(ai);
    await say(ai, 'review_1', '음 그거 아닌데 전혀 다른 느낌이야');
    expect(await readDoc(`users/${UID}/memoryBlocks/session_old_0`)).toBeDefined();
  });

  it('근거 문장이 기억 원문에 없으면 버리고 다시 요청한다', async () => {
    const { ai } = fakeAi({ badQuote: true });
    const third = await reachConnection(ai);
    // 첫 답은 지어낸 근거라 버려지고, 다시 요청한 답이 원문으로 연결한다
    expect(third.messages[1].connection).toBe('session_old_0');
    expect(third.messages[1].content).not.toContain('친구를 미워했어');
  });
});
