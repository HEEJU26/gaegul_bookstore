import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { buildBook, buildDaily, CardDeps } from '../../src/cards/build';
import { buildCard } from '../../src/cards/callables';
import { runGuarded } from '../../src/core/guarded_call';
import { RATE_LIMITS } from '../../src/core/limits';
import { endSession } from '../../src/chat/session';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-12-01 02:50 · 박건준
// 수정: 2026-12-01 19:46 · 박건준
// 목적: 이야기 카드 만들기(하루 카드 생성·같은 날 갱신·고친 본문 보호, 책 카드
//       3개 미만 거절·기본/확장 섹션·판 보관·날짜 순 타임라인, 인용 불일치·
//       반대편 말 거절, 같은 requestId, 세션 종료 때 자동 생성, 성별·연령대
//       제외)를 확인한다.
//       AI는 프롬프트의 사용자 말로 답을 만드는 가짜다.

const UID = 'user-cards';
const BOOK = 'book_1';
const ISBN = '9788936433598';
const ENTRY = `20261102_${BOOK}`;
const COUNTER = '나는 반대로 생각해 봤어. 남편이 평범함을 지키려고 영혜를 외면한 게 상처를 키운 것 같거든. 어떻게 봤어?';

/** 프롬프트의 [사용자 말] JSON을 꺼낸다 */
const saidOf = (prompt: string) => (JSON.parse(prompt.split('[사용자 말]\n')[1].split('\n')[0]) as { said: string }[]).map((x) => x.said);

/**
 * 가짜 AI. bad: 첫 답(또는 모든 답)의 인용을 지어낸다. counter: 반대편 말을 본문에 넣는다.
 */
function fakeAi(options: { bad?: 'once' | 'always'; counter?: boolean } = {}) {
  const calls: string[] = [];
  const prompts: string[] = [];
  const usage = { promptTokens: 1, outputTokens: 1, totalTokens: 2 };
  const ai: AiClient = {
    searchText: async () => { throw new Error('안 씀'); },
    embed: async () => [],
    json: async (_m, prompt) => {
      prompts.push(prompt);
      if (prompt.includes('독서 대화를 마무리한다')) {
        return { text: JSON.stringify({ lingeringQuestion: '', summary: '' }), sources: [], usage };
      }
      const said = saidOf(prompt);
      const bad = options.bad === 'always' || (options.bad === 'once' && calls.length === 0);
      calls.push(prompt.includes('다 읽은 이야기') ? 'book' : 'daily');
      const quote = bad ? '지어낸 문장이야' : said[0];
      const body = options.counter ? '남편이 평범함을 지키려고 영혜를 외면한 게 상처를 키운 것 같다.' : `${said[0]}. 그런 마음이 남았다.`;
      if (prompt.includes('다 읽은 이야기')) {
        const extended = prompt.includes('changeBefore');
        return { text: JSON.stringify({ title: '영혜와 함께한 생각', summary: '답답함이 이해로 바뀌었다.', body,
          firstSelf: bad ? '지어낸 문장이야' : said[0], nowSelf: said[said.length - 1], scene: '고기를 거부하는 장면',
          comment: '끝까지 함께해서 좋았어', ...(extended ? { character: '영혜에게 마음이 갔다', ifMe: '', changeBefore: '',
            changeAfter: '' } : {}) }), sources: [], usage };
      }
      return { text: JSON.stringify({ oneLine: '영혜의 마음을 따라가 본 하루', body, comment: '좋은 생각이 남았네',
        quotes: [quote] }), sources: [], usage };
    },
  };
  return { ai, calls, prompts };
}

const deps = (ai: AiClient): CardDeps => ({ ai, model: 'card-model', now: () => Date.now() });

/** 세션 하나와 메시지(개굴이 질문·반대편 말·사용자 말)를 넣는다 */
async function session(id: string, said: string[], options: { date?: string; mode?: string; crisis?: boolean; counter?: boolean } = {}) {
  const db = getFirestore();
  const date = options.date ?? '2026-11-02';
  const mode = options.mode ?? 'daily';
  await db.doc(`users/${UID}/sessions/${id}`).set({ bookId: BOOK, bookTitle: '채식주의자', author: '한강', isbn: ISBN, bookKey: ISBN,
    mode, date, entryId: mode === 'daily' ? `${date.replace(/-/g, '')}_${BOOK}` : null, status: 'active',
    crisisFlagged: !!options.crisis, nextOrder: said.length * 2 + 1 });
  const messages = [{ role: 'assistant', kind: 'opening', content: '오늘은 어떤 이야기부터 해 볼까?',
    choices: [{ label: '아버지의 강요가 너무했어', value: '아버지의 강요가 너무했어', kind: 'answer' }] }];
  said.forEach((text, i) => messages.push({ role: 'assistant', kind: 'reply', content: options.counter && i === 1 ? COUNTER : '어땠어?', choices: [] },
    { role: 'user', kind: 'answer', content: text, choices: [] }));
  await Promise.all(messages.slice(1).map((m, i) => db.doc(`users/${UID}/sessions/${id}/messages/${String(i + 1).padStart(6, '0')}`)
    .set({ ...m, order: i + 1 })));
  await db.doc(`users/${UID}/sessions/${id}/messages/000000`).set({ ...messages[0], order: 0 });
}

describe('이야기 카드', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => {
    await resetFirestore();
    const db = getFirestore();
    // 성별·연령대(profile)는 카드 AI 입력에 들어가면 안 된다
    await db.doc(`users/${UID}`).set({ nickname: '테스트', profile: { gender: 'PROFILE_GENDER', ageBand: 'PROFILE_AGE' } });
    await db.doc(`users/${UID}/books/${BOOK}`).set({ bookId: ISBN, title: '채식주의자', author: '한강', status: 'reading' });
  });

  it('하루 카드를 만들고, 같은 날 다시 대화하면 감상을 합쳐 갱신한다(근거 위치 포함, 책갈피 없음)', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어']);
    const { ai } = fakeAi();
    expect(await buildDaily(UID, ENTRY, deps(ai))).toMatchObject({ status: 'ready' });
    const first = await readDoc(`users/${UID}/dailyEntries/${ENTRY}`);
    expect(first).toMatchObject({ status: 'ready', buildStage: 'done', revision: 1, materialCount: 1, bookKey: ISBN,
      date: '2026-11-02', sessionIds: ['s1'], bookTitle: '채식주의자' });
    expect(first?.bookmark).toBeUndefined();
    expect(first?.quotes).toEqual([{ text: '영혜가 고기를 거부하는 장면이 답답했어', sessionId: 's1', order: 2 }]);
    await session('s2', ['가족들이 너무 강압적이라 화가 났어']);
    await buildDaily(UID, ENTRY, deps(ai));
    expect(await readDoc(`users/${UID}/dailyEntries/${ENTRY}`)).toMatchObject({ revision: 2, materialCount: 2, sessionIds: ['s1', 's2'] });
  });

  it('사용자가 고친 본문은 덮지 않고 새 내용을 보류했다가, 반영하기로 하면 바꾼다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어']);
    const { ai } = fakeAi();
    await buildDaily(UID, ENTRY, deps(ai));
    const ref = getFirestore().doc(`users/${UID}/dailyEntries/${ENTRY}`);
    await ref.update({ body: '내가 직접 고친 본문' });
    await session('s2', ['가족들이 너무 강압적이라 화가 났어']);
    expect(await buildDaily(UID, ENTRY, deps(ai))).toMatchObject({ status: 'pending' });
    expect((await ref.get()).data()).toMatchObject({ body: '내가 직접 고친 본문', revision: 1, pendingUpdate: { materialCount: 2 } });
    await buildDaily(UID, ENTRY, deps(ai), { apply: true });
    const applied = (await ref.get()).data();
    expect(applied).toMatchObject({ revision: 2, materialCount: 2 });
    expect(applied?.body).not.toBe('내가 직접 고친 본문');
    expect(applied?.pendingUpdate).toBeUndefined();
  });

  it('인용이 원문과 다르면 이유를 붙여 한 번 다시 요청하고, 또 틀리면 실패로 둔다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어']);
    const once = fakeAi({ bad: 'once' });
    expect(await buildDaily(UID, ENTRY, deps(once.ai))).toMatchObject({ status: 'ready' });
    expect(once.calls).toHaveLength(2);
    await getFirestore().doc(`users/${UID}/dailyEntries/${ENTRY}`).delete();
    const always = fakeAi({ bad: 'always' });
    expect(await buildDaily(UID, ENTRY, deps(always.ai))).toMatchObject({ status: 'failed', reason: 'quotes: 사용자 원문 아님' });
    expect(await readDoc(`users/${UID}/dailyEntries/${ENTRY}`)).toMatchObject({ status: 'failed' });
  });

  it('반대편 개굴이의 말을 사용자 생각으로 쓴 출력은 거절한다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어', '남편은 잘못한 게 없다고 생각해'], { counter: true });
    expect(await buildDaily(UID, ENTRY, deps(fakeAi({ counter: true }).ai))).toMatchObject({ status: 'failed', reason: 'body: 개굴이 말·선택지' });
  });

  it('위기 세션은 근거로 쓰지 않는다', async () => {
    await session('s1', ['요즘 너무 힘들어서 책도 겨우 읽었어'], { crisis: true });
    await expect(buildDaily(UID, ENTRY, deps(fakeAi().ai))).rejects.toThrow(HttpsError);
  });

  it('가입 때 고른 성별·연령대는 하루 카드·책 카드 AI 입력에 넣지 않는다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어', '가족들이 너무 강압적이라 화가 났어', '끝까지 읽으니 영혜가 이해됐어']);
    const { ai, prompts } = fakeAi();
    await buildDaily(UID, ENTRY, deps(ai));
    await buildBook(UID, ISBN, deps(ai));
    expect(prompts.length).toBeGreaterThanOrEqual(2);
    for (const p of prompts) {
      expect(p).not.toContain('PROFILE_GENDER');
      expect(p).not.toContain('PROFILE_AGE');
    }
  });

  it('책 카드는 감상 3개보다 적으면 만들지 않는다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어', '가족들이 너무 강압적이라 화가 났어']);
    await expect(buildBook(UID, ISBN, deps(fakeAi().ai))).rejects.toThrow('조금 더 이야기해 줘');
    expect((await getFirestore().doc(`users/${UID}/bookCards/${ISBN}`).get()).exists).toBe(false);
  });

  it('감상 3~6개면 기본 섹션, 타임라인은 하루 카드 한 줄 + 다 읽음. 다시 쓰면 이전 판을 남긴다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어', '가족들이 너무 강압적이라 화가 났어']);
    const { ai } = fakeAi();
    await buildDaily(UID, ENTRY, deps(ai));
    await session('c1', ['결국 영혜가 자기를 지키려 한 거라고 생각해'], { date: '2026-11-20', mode: 'completion' });
    expect(await buildBook(UID, ISBN, deps(ai))).toMatchObject({ status: 'ready' });
    const card = await readDoc(`users/${UID}/bookCards/${ISBN}`);
    expect(card).toMatchObject({ status: 'ready', version: 1, materialCount: 3, extended: false,
      firstSelf: { text: '영혜가 고기를 거부하는 장면이 답답했어' }, nowSelf: { text: '결국 영혜가 자기를 지키려 한 거라고 생각해' } });
    expect(Object.keys(card?.sections)).toEqual(['scene', 'comment']);
    expect(card?.timeline).toEqual([
      { entryId: ENTRY, date: '2026-11-02', line: '영혜의 마음을 따라가 본 하루' },
      { entryId: '', date: '2026-11-20', line: '결국 영혜가 자기를 지키려 한 거라고 생각해' }]);
    await buildBook(UID, ISBN, deps(ai));
    expect((await readDoc(`users/${UID}/bookCards/${ISBN}`))?.version).toBe(2);
    expect(await readDoc(`users/${UID}/bookCards/${ISBN}/versions/1`)).toMatchObject({ version: 1, title: '영혜와 함께한 생각' });
    // 사용자가 고친 글도 새 판이 된다
    await buildBook(UID, ISBN, deps(ai), { edit: { title: '내가 고친 제목', summary: '요약', body: '본문' } });
    expect(await readDoc(`users/${UID}/bookCards/${ISBN}`)).toMatchObject({ version: 3, title: '내가 고친 제목', source: 'user' });
    expect(await readDoc(`users/${UID}/bookCards/${ISBN}/versions/2`)).toBeDefined();
  });

  it('책 카드 타임라인은 하루 카드를 날짜 순으로 놓는다(만든 순서와 무관)', async () => {
    const { ai } = fakeAi();
    await session('late', ['나중 날에 남긴 생각이야'], { date: '2026-11-09' });
    await buildDaily(UID, `20261109_${BOOK}`, deps(ai));
    await session('early', ['먼저 날에 남긴 생각이야'], { date: '2026-11-03' });
    await buildDaily(UID, `20261103_${BOOK}`, deps(ai));
    await session('done', ['다 읽고 나니 생각이 정리됐어'], { date: '2026-11-20', mode: 'completion' });
    await buildBook(UID, ISBN, deps(ai));
    const card = await readDoc(`users/${UID}/bookCards/${ISBN}`);
    expect((card?.timeline as { date: string }[]).map((t) => t.date)).toEqual(['2026-11-03', '2026-11-09', '2026-11-20']);
  });

  it('감상 7개 이상이면 확장 섹션을 더한다', async () => {
    await session('s1', [1, 2, 3, 4, 5, 6, 7].map((i) => `영혜에 대한 ${i}번째 생각을 말해 볼게`));
    await buildBook(UID, ISBN, deps(fakeAi().ai));
    const card = await readDoc(`users/${UID}/bookCards/${ISBN}`);
    expect(card).toMatchObject({ extended: true, sections: { character: '영혜에게 마음이 갔다' } });
  });

  it('같은 requestId로 다시 부르면 AI를 다시 부르지 않는다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어']);
    const { ai, calls } = fakeAi();
    const request = { auth: { uid: UID, token: {} }, app: { appId: 'a', token: {} },
      data: { requestId: '1b9e7c1a-3f2d-4c5e-9a8b-7d6c5b4a3f21', kind: 'daily', id: ENTRY } } as never;
    const options = { rateLimit: RATE_LIMITS.ai, validate: (d: Record<string, unknown>) => ({ id: d.id as string }) };
    const handler = (input: { id: string }) => buildDaily(UID, input.id, deps(ai));
    const a = await runGuarded('buildCard', options, handler, request);
    const b = await runGuarded('buildCard', options, handler, request);
    expect(b).toEqual(a);
    expect(calls).toHaveLength(1);
    expect(typeof buildCard).toBe('function');
  });

  it('세션을 마치면 실제 감상이 있을 때 하루 카드를 자동으로 만들고, 감상이 그대로면 다시 만들지 않는다', async () => {
    await session('s1', ['영혜가 고기를 거부하는 장면이 답답했어']);
    await getFirestore().doc(`users/${UID}/sessions/s1`).update({ materialCount: 1, summarizedUpTo: -1, createdAt: Timestamp.now() });
    const { ai, calls } = fakeAi();
    const chatDeps = { ai, models: { chat: 'c', crisis: 'k', embedding: 'e', card: 'card' }, now: () => Date.now() };
    expect((await endSession(UID, 's1', chatDeps)).card).toMatchObject({ status: 'ready' });
    expect(calls).toEqual(['daily']);
    await getFirestore().doc(`users/${UID}/sessions/s1`).update({ status: 'active' });
    expect((await endSession(UID, 's1', chatDeps)).card).toMatchObject({ status: 'skipped' });
  });
});
