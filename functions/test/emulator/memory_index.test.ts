import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { resetKillSwitchCache } from '../../src/core/kill_switch';
import { EMBEDDING_DIMENSIONS } from '../../src/core/limits';
import { deleteEntrySessions, indexBookCard, indexDaily, IndexDeps, indexSession, purgeUserMemory } from '../../src/memory/indexer';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-30 21:34 · 박건준
// 수정: 2026-12-01 02:40 · 박건준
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
  await db.doc(`users/${UID}/sessions/${SESSION}`).set({ bookId: 'book_1', bookTitle: '채식주의자', isbn: '9788936433598',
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

  it('하루 카드는 ready일 때 청크 1개로 저장하고, 지우면 그 카드의 세션·메시지·청크를 모두 지운다', async () => {
    await seed();
    const { ai } = fakeAi();
    const db = getFirestore();
    const ENTRY = '20261102_book_1';
    await indexSession(UID, SESSION, deps(ai));
    await db.doc(`users/${UID}/dailyEntries/${ENTRY}`).set({ status: 'building', bookId: 'book_1', bookKey: '9788936433598' });
    expect((await indexDaily(UID, ENTRY, deps(ai))).status).toBe('skipped');
    await db.doc(`users/${UID}/dailyEntries/${ENTRY}`).set({ status: 'ready', bookId: 'book_1', bookKey: '9788936433598',
      bookTitle: '채식주의자', date: '2026-11-02', oneLine: '영혜를 이해하게 됐다.', body: '처음엔 답답했다.\n가족 모임에서 마음이 바뀌었다.',
      bookmark: { page: 80, total: 200, percent: 40 }, sessionIds: [SESSION] });
    expect(await indexDaily(UID, ENTRY, deps(ai))).toMatchObject({ status: 'indexed', embedded: 1 });
    expect(await readDoc(`users/${UID}/memoryChunks/daily_${ENTRY}_0`)).toMatchObject({ sourceType: 'daily', sourceId: ENTRY,
      bookKey: '9788936433598', isbn: '9788936433598', readPercent: 40, date: '2026-11-02' });
    // 하루 카드를 지우면(트리거가 하는 일) 세션·메시지·청크가 모두 사라진다
    await db.doc(`users/${UID}/dailyEntries/${ENTRY}`).delete();
    await deleteEntrySessions(UID, [SESSION]);
    expect((await indexDaily(UID, ENTRY, deps(ai))).status).toBe('deleted');
    expect(await chunks()).toHaveLength(0);
    expect((await db.doc(`users/${UID}/sessions/${SESSION}`).get()).exists).toBe(false);
    expect((await db.collection(`users/${UID}/sessions/${SESSION}/messages`).get()).size).toBe(0);
  });

  it('책 카드는 요약·문단 청크로 저장하고, 지우면 청크와 이전 판을 지운다', async () => {
    await seed();
    const { ai } = fakeAi();
    const db = getFirestore();
    const KEY = 'book:book_1';
    await db.doc(`users/${UID}/bookCards/${KEY}`).set({ status: 'ready', bookId: 'book_1', bookTitle: '채식주의자',
      title: '나무가 된 마음', summary: '영혜를 끝까지 이해하려 했다.', body: '처음엔 답답했다. 왜 저럴까 싶었다.\n\n결국 영혜 편이 됐다.' });
    await db.doc(`users/${UID}/bookCards/${KEY}/versions/1`).set({ title: '이전 판' });
    expect(await indexBookCard(UID, KEY, deps(ai))).toMatchObject({ status: 'indexed', embedded: 3 });
    expect(await readDoc(`users/${UID}/memoryChunks/book_${KEY}_0`)).toMatchObject({ sourceType: 'book', isbn: null, readPercent: 100 });
    await db.doc(`users/${UID}/bookCards/${KEY}`).delete();
    expect(await indexBookCard(UID, KEY, deps(ai))).toMatchObject({ status: 'deleted', deleted: 3 });
    expect((await db.collection(`users/${UID}/bookCards/${KEY}/versions`).get()).size).toBe(0);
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

  it('회원탈퇴(사용자 문서 삭제)는 기억 청크·막힌 연결·책 카드 이전 판을 모두 지운다', async () => {
    await seed();
    const { ai } = fakeAi();
    await indexSession(UID, SESSION, deps(ai));
    await getFirestore().doc(`users/${UID}/memoryBlocks/session_x_0`).set({ sessionId: 'x' });
    await getFirestore().doc(`users/${UID}/bookCards/book:book_1/versions/1`).set({ title: '이전 판' });
    await purgeUserMemory(UID);
    expect((await getFirestore().collection(`users/${UID}/bookCards/book:book_1/versions`).get()).size).toBe(0);
    expect(await chunks()).toHaveLength(0);
    expect((await getFirestore().collection(`users/${UID}/memoryBlocks`).get()).size).toBe(0);
  });
});
