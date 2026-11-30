import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { resetKillSwitchCache } from '../../src/core/kill_switch';
import { EMBEDDING_DIMENSIONS } from '../../src/core/limits';
import { indexCard, IndexDeps, indexSession, purgeUserMemory } from '../../src/memory/indexer';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-30 21:34 · 박건준
// 목적: 개인 기억 색인(쌍 청크 저장, 위기 세션 건너뜀, 해시가 같으면 다시
//       임베딩하지 않음, 원천 삭제 시 청크 삭제, kill switch, 회원탈퇴)을
//       확인한다. 임베딩은 부른 횟수만 세는 가짜다.

const UID = 'user-memory';
const SESSION = 'review_1';

/** 임베딩 횟수를 세는 가짜 AI */
function fakeAi() {
  const calls: string[] = [];
  const ai: AiClient = {
    searchText: async () => { throw new Error('안 씀'); },
    json: async () => { throw new Error('안 씀'); },
    embed: async (_model, text) => { calls.push(text); return Array.from({ length: EMBEDDING_DIMENSIONS }, (_, i) => (i === 0 ? 1 : 0)); },
  };
  return { ai, calls };
}

const deps = (ai: AiClient): IndexDeps => ({ ai, embeddingModel: 'embed-model', now: () => Date.now(), dailyLimit: 5000 });
const chunks = async () => (await getFirestore().collection(`users/${UID}/memoryChunks`).get()).docs;

/** 사용자·서재·마친 세션(질문·답 두 쌍)·이야기를 준비한다 */
async function seed(options: { crisis?: boolean; status?: string } = {}) {
  const db = getFirestore();
  await db.doc(`users/${UID}`).set({ nickname: '테스트' });
  await db.doc(`users/${UID}/books/book_1`).set({ bookId: '9788936433598', title: '채식주의자', author: '한강', status: 'reading' });
  await db.doc(`users/${UID}/bookNotes/book_1`).set({ page: 80, total: 200 });
  await db.doc(`users/${UID}/reviews/${SESSION}`).set({ bookTitle: '채식주의자', sessionId: SESSION, status: 'chat' });
  await db.doc(`users/${UID}/sessions/${SESSION}`).set({ bookId: 'book_1', reviewId: SESSION, isbn: '9788936433598',
    status: options.status ?? 'ended', crisisFlagged: !!options.crisis, endedAt: Timestamp.fromMillis(Date.UTC(2026, 10, 2, 3)) });
  const messages = [
    { role: 'assistant', kind: 'opening', content: '오늘은 어떤 이야기부터 해 볼까?' },
    { role: 'user', kind: 'topic', content: '마음이 움직인 장면부터 이야기할래.' },
    { role: 'assistant', kind: 'reply', content: '어떤 장면이 남았어?' },
    { role: 'user', kind: 'answer', content: '영혜가 고기를 거부하는 장면이 답답했어' },
    { role: 'assistant', kind: 'reply', content: '가족들은 어땠어?' },
    { role: 'user', kind: 'answer', content: '가족들이 너무 강압적이라 화가 났어' },
  ];
  await Promise.all(messages.map((m, order) =>
    db.doc(`users/${UID}/sessions/${SESSION}/messages/${String(order).padStart(6, '0')}`).set({ ...m, order })));
}

describe('개인 기억 색인', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); });

  it('마친 세션을 질문·답 쌍 청크로 저장한다(책 제목·날짜·읽은 위치·문맥 포함)', async () => {
    await seed();
    const { ai, calls } = fakeAi();
    const result = await indexSession(UID, SESSION, deps(ai));
    expect(result).toMatchObject({ status: 'indexed', embedded: 2, deleted: 0 });
    expect(calls).toHaveLength(2);
    const first = await readDoc(`users/${UID}/memoryChunks/session_${SESSION}_0`);
    expect(first).toMatchObject({ sourceType: 'session', sourceId: SESSION, bookId: 'book_1', isbn: '9788936433598',
      bookKey: '9788936433598', bookTitle: '채식주의자', date: '2026-11-02', readPercent: 40,
      said: '영혜가 고기를 거부하는 장면이 답답했어', embeddingModel: 'embed-model' });
    expect(first?.text).toContain('개굴이: 어떤 장면이 남았어?');
    expect(first?.embedding.toArray()).toHaveLength(EMBEDDING_DIMENSIONS);
  });

  it('위기 세션은 색인하지 않고, 이미 있던 청크도 지운다', async () => {
    await seed();
    const { ai, calls } = fakeAi();
    await indexSession(UID, SESSION, deps(ai));
    await getFirestore().doc(`users/${UID}/sessions/${SESSION}`).update({ crisisFlagged: true });
    const result = await indexSession(UID, SESSION, deps(ai));
    expect(result.status).toBe('crisis');
    expect(await chunks()).toHaveLength(0);
    expect(calls).toHaveLength(2);
    // 위기 세션의 카드도 색인하지 않는다
    await getFirestore().doc(`users/${UID}/reviews/${SESSION}`).update({ status: 'draft', body: '오늘 읽은 이야기를 적었다. 마음이 복잡했다.' });
    expect((await indexCard(UID, SESSION, deps(ai))).status).toBe('crisis');
    expect(await chunks()).toHaveLength(0);
  });

  it('원문 해시가 같으면 다시 임베딩하지 않고, 바뀐 청크만 다시 하며, 없어진 청크는 지운다', async () => {
    await seed();
    const { ai, calls } = fakeAi();
    await indexSession(UID, SESSION, deps(ai));
    expect((await indexSession(UID, SESSION, deps(ai))).embedded).toBe(0);
    expect(calls).toHaveLength(2);
    const db = getFirestore();
    await db.doc(`users/${UID}/sessions/${SESSION}/messages/000005`).update({ content: '가족들이 영혜를 몰아세워서 무서웠어' });
    const changed = await indexSession(UID, SESSION, deps(ai));
    expect(changed).toMatchObject({ embedded: 1, kept: 1 });
    await db.doc(`users/${UID}/sessions/${SESSION}/messages/000005`).delete();
    const removed = await indexSession(UID, SESSION, deps(ai));
    expect(removed).toMatchObject({ embedded: 0, deleted: 1 });
    expect((await chunks()).map((d) => d.id)).toEqual([`session_${SESSION}_0`]);
  });

  it('카드는 draft·completed일 때 요약·문단 청크로 저장하고, 이야기를 지우면 카드·대화 청크를 모두 지운다', async () => {
    await seed();
    const { ai } = fakeAi();
    const db = getFirestore();
    await indexSession(UID, SESSION, deps(ai));
    expect((await indexCard(UID, SESSION, deps(ai))).status).toBe('skipped'); // status chat
    await db.doc(`users/${UID}/reviews/${SESSION}`).update({ status: 'draft', title: '답답함',
      body: '처음엔 답답했다. 왜 저럴까 싶었다.\n\n가족 모임에서 마음이 바뀌었다.', storyDetails: { summary: '영혜를 이해하게 됐다.' } });
    const card = await indexCard(UID, SESSION, deps(ai));
    expect(card).toMatchObject({ status: 'indexed', embedded: 3 });
    expect(await readDoc(`users/${UID}/memoryChunks/card_${SESSION}_0`)).toMatchObject({ sourceType: 'card', said: '영혜를 이해하게 됐다.',
      bookKey: '9788936433598' });
    await db.doc(`users/${UID}/reviews/${SESSION}`).delete();
    const deleted = await indexCard(UID, SESSION, deps(ai));
    expect(deleted).toMatchObject({ status: 'deleted', deleted: 5 });
    expect(await chunks()).toHaveLength(0);
  });

  it('세션 문서가 지워지면 그 세션의 청크를 지운다', async () => {
    await seed();
    const { ai } = fakeAi();
    await indexSession(UID, SESSION, deps(ai));
    await getFirestore().doc(`users/${UID}/sessions/${SESSION}`).delete();
    expect((await indexSession(UID, SESSION, deps(ai))).status).toBe('deleted');
    expect(await chunks()).toHaveLength(0);
  });

  it('kill switch가 켜져 있으면 임베딩하지 않고 미룬다', async () => {
    await seed();
    await getFirestore().doc('system/guard').set({ killed: true, killedBy: 'manual' });
    resetKillSwitchCache();
    const { ai, calls } = fakeAi();
    expect((await indexSession(UID, SESSION, deps(ai))).status).toBe('deferred');
    expect(calls).toHaveLength(0);
    expect(await chunks()).toHaveLength(0);
  });

  it('마치지 않은 세션과 사용자 문서가 없는 경우는 색인하지 않는다', async () => {
    await seed({ status: 'active' });
    const { ai } = fakeAi();
    expect((await indexSession(UID, SESSION, deps(ai))).status).toBe('skipped');
    await getFirestore().doc(`users/${UID}/sessions/${SESSION}`).update({ status: 'ended' });
    await getFirestore().doc(`users/${UID}`).delete();
    expect((await indexSession(UID, SESSION, deps(ai))).status).toBe('no-user');
  });

  it('회원탈퇴(사용자 문서 삭제)는 기억 청크와 막힌 연결을 모두 지운다', async () => {
    await seed();
    const { ai } = fakeAi();
    await indexSession(UID, SESSION, deps(ai));
    await getFirestore().doc(`users/${UID}/memoryBlocks/session_x_0`).set({ sessionId: 'x' });
    await purgeUserMemory(UID);
    expect(await chunks()).toHaveLength(0);
    expect((await getFirestore().collection(`users/${UID}/memoryBlocks`).get()).size).toBe(0);
  });
});
