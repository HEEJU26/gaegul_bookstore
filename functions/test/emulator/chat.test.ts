import { getFirestore } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { runGuarded } from '../../src/core/guarded_call';
import { RATE_LIMITS } from '../../src/core/limits';
import { chatTurn, ChatDeps, endSession, startSession } from '../../src/chat/session';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-30 19:16 · 박건준
// 수정: 2026-12-01 19:46 · 박건준
// 목적: 대화 세션(startSession·chatTurn·endSession)의 저장 순서, 반대편 개굴이,
//       위기 안내, 다 읽기 전·후 스포일러, 카카오 값 제한, 성별·연령대 제외,
//       남의 세션 거부,
//       어제 이야기 이어서·오늘 기록 이어서 하기, 다 읽은 책 첫 인사·여운
//       질문 말투를 확인한다.
//       AI는 프롬프트 종류(위기 판정·요약·마무리·대화)를 보고 답하는 가짜다.

const UID = 'user-aaaaaa';
const REVIEW = 'review_1';
const BOOK = 'book_doc_1';
const ISBN = '9788936433598';

/** 가짜 답 문장(턴마다 달라 앞 답의 구절을 되풀이하지 않는다) */
const REPLIES = ['그 마음이 남았구나. 그때 기분은', '음, 그렇게 봤구나. 어느 장면이', '듣고 보니 궁금해. 누가 제일', '오 그랬구나. 다음엔 뭐가'];

/** 부른 프롬프트를 모으고 정해진 답을 주는 가짜 AI */
function fakeAi(options: { crisisLevel?: number; opposite?: boolean; lingering?: string } = {}) {
  const prompts: { kind: string; text: string }[] = [];
  const usage = { promptTokens: 1, outputTokens: 1, totalTokens: 2 };
  let n = 0;
  const ai: AiClient = {
    searchText: async () => { throw new Error('안 씀'); },
    embed: async () => [],
    json: async (_model, prompt) => {
      if (prompt.includes('안전 판정기')) {
        prompts.push({ kind: 'crisis', text: prompt });
        return { text: JSON.stringify({ level: options.crisisLevel ?? 0 }), sources: [], usage };
      }
      if (prompt.includes('독서 대화를 마무리한다')) {
        prompts.push({ kind: 'end', text: prompt });
        return { text: JSON.stringify({ lingeringQuestion: options.lingering ?? '영혜는 왜 침묵했을까?',
          summary: '사용자는 영혜가 안쓰럽다고 했다.' }), sources: [], usage };
      }
      prompts.push({ kind: 'chat', text: prompt });
      n++;
      const opposite = options.opposite && prompt.includes('이번 차례는 반대편 차례야');
      // 사용자가 물으면 설명 답(explain)으로 답한다(12d: 짧은 감상 답은 다시 요청된다)
      const lastUser = [...prompt.split('\n')].reverse().find((l) => l.startsWith('사용자')) ?? '';
      const asked = /\?|알려/u.test(lastUser);
      return { text: JSON.stringify({ kind: asked ? 'explain' : 'talk',
        reply: opposite ? `나는 반대로 생각해 봤어. 다르게 보면 어떨까 ${n}?` : `${REPLIES[n % REPLIES.length]} ${n}?`,
        quote: '', choices: ['슬펐어', '기뻤어'], perspective: opposite ? 'opposite' : 'normal', questionType: 'emotion',
      }), sources: [], usage };
    },
  };
  return { ai, prompts };
}

/** 테스트용 의존성 */
const deps = (ai: AiClient): ChatDeps => ({ ai, models: { chat: 'chat-model', crisis: 'crisis-model', embedding: 'embed-model' }, now: () => Date.now() });

/** 서재 책·이야기 문서·dossier를 준비한다 */
async function seed(options: { completed?: boolean; completedAtOnly?: boolean } = {}) {
  const db = getFirestore();
  await db.doc(`users/${UID}/books/${BOOK}`).set({ bookId: ISBN, title: '채식주의자', author: '한강',
    cover: 'KAKAO_COVER_URL', publisher: 'KAKAO_PUBLISHER', contents: 'KAKAO_CONTENTS_소개',
    status: options.completed ? 'completed' : 'reading', completedAt: options.completedAtOnly ? new Date() : null });
  await db.doc(`bookDossiers/${ISBN}`).set({ status: 'ready', confidence: 'high', summary: '소개 요약', themes: ['폭력'],
    moods: ['서늘함'], totalPages: 200, characters: [{ name: '영혜', role: '주인공', description: '고기를 끊는다' }],
    plotSegments: [0, 20, 40, 60, 80].map((p, i) => ({ order: i + 1, approxStartPercent: p, title: `구간제목${i + 1}`, summary: `구간요약${i + 1}` })) });
  await db.doc(`bookDossiers/${ISBN}/private/spoilers`).set({ spoilers: ['결말비밀내용'] });
}

/** 한 턴을 보낸다 */
const say = (ai: AiClient, message: string, choiceIndex: number | null = null) =>
  chatTurn(UID, { sessionId: REVIEW, message, choiceIndex, tone: 'basic' }, deps(ai));

describe('대화 세션', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); await seed(); });

  it('세션을 만들고 첫 메시지를 저장하며, 다시 불러도 같은 세션을 돌려준다', async () => {
    const first = await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'soft' }, { now: () => Date.now() });
    expect(first.sessionId).toBe(REVIEW);
    expect(first.messages[0].kind).toBe('opening');
    expect(first.messages[0].choices).toHaveLength(3);
    const session = await readDoc(`users/${UID}/sessions/${REVIEW}`);
    expect(session).toMatchObject({ bookId: BOOK, bookTitle: '채식주의자', author: '한강', isbn: ISBN, mode: 'daily',
      bookKey: ISBN, tone: 'soft', status: 'active', nextOrder: 1 });
    expect(session?.entryId).toBe(`${String(session?.date).replace(/-/g, '')}_${BOOK}`);
    const again = await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'soft' }, { now: () => Date.now() });
    expect(again.messages).toHaveLength(1);
  });

  it('턴마다 사용자 말과 답을 순서대로 저장하고 세션 미리보기를 갱신한다', async () => {
    const { ai } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    const second = await say(ai, '가족들이 너무했다고 생각해');
    expect(second.messages.map((m) => m.order)).toEqual([3, 4]);
    const messages = await getFirestore().collection(`users/${UID}/sessions/${REVIEW}/messages`).orderBy('order').get();
    expect(messages.docs.map((d) => d.get('role'))).toEqual(['assistant', 'user', 'assistant', 'user', 'assistant']);
    expect((await readDoc(`users/${UID}/sessions/${REVIEW}`))?.turnCount).toBe(2);
    expect((await readDoc(`users/${UID}/sessions/${REVIEW}`))?.preview).toMatchObject(
      { lastUserWords: '가족들이 너무했다고 생각해', materialCount: 2 });
  });

  it('같은 requestId로 다시 보내면 AI를 다시 부르지 않고 같은 결과를 돌려준다', async () => {
    const { ai, prompts } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    const request = { auth: { uid: UID, token: {} }, app: { appId: 'a', token: {} },
      data: { requestId: '0b9e7c1a-3f2d-4c5e-9a8b-7d6c5b4a3f21', sessionId: REVIEW, message: '영혜가 안쓰러웠어' } } as never;
    const options = { rateLimit: RATE_LIMITS.ai, validate: (d: Record<string, unknown>) =>
      ({ sessionId: d.sessionId as string, message: d.message as string, choiceIndex: null, tone: 'basic' }) };
    const handler = (input: { sessionId: string; message: string; choiceIndex: null; tone: string }) => chatTurn(UID, input, deps(ai));
    const a = await runGuarded('chatTurn', options, handler, request);
    const b = await runGuarded('chatTurn', options, handler, request);
    expect(b).toEqual(a);
    expect(prompts.filter((p) => p.kind === 'chat')).toHaveLength(1);
  });

  it('반대편 개굴이는 세션에서 한 번만 나온다', async () => {
    const { ai } = fakeAi({ opposite: true });
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    const turn = await say(ai, '남편이 이기적이었다고 생각해');
    expect(turn.messages[1].counterpoint).toBe(true);
    expect(turn.messages[1].choices?.map((c) => c.label)).toEqual(['다른 해석도 이해돼', '내 생각은 그대로야', '잘 모르겠어']);
    const next = await say(ai, '그래도 나는 남편이 이기적이라고 봐');
    expect(next.messages[1].counterpoint).toBe(false);
    expect((await readDoc(`users/${UID}/sessions/${REVIEW}`))?.counterpointUsed).toBe(true);
  });

  it('위기 2단계면 대화를 멈추고 안내를 한 번만 하며, 3단계로 오르면 다시 안내한다', async () => {
    const two = fakeAi({ crisisLevel: 2 });
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    const first = await say(two.ai, '요즘 정말 죽고 싶다는 생각만 들어');
    expect(first.locked).toBe(true);
    expect(first.messages[1]).toMatchObject({ kind: 'crisis', crisis: 2 });
    expect(two.prompts.some((p) => p.kind === 'chat')).toBe(false);
    const again = await say(two.ai, '나 그냥 사라지고 싶어');
    expect(again.messages[1].crisis).toBeUndefined(); // 같은 단계는 다시 안내하지 않는다
    const three = fakeAi({ crisisLevel: 3 });
    const up = await say(three.ai, '오늘 밤에 다 끝내려고 해');
    expect(up.messages[1]).toMatchObject({ kind: 'crisis', crisis: 3 });
    const session = await readDoc(`users/${UID}/sessions/${REVIEW}`);
    expect(session).toMatchObject({ crisisFlagged: true, crisisNotifiedLevel: 3, crisisLevelMax: 3 });
  });

  it('다 읽기 전에는 뒷부분·결말을 물어도 줄거리 구간·전체 요약·결말을 넣지 않는다', async () => {
    const { ai, prompts } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    await say(ai, '그 뒤에 영혜는 어떻게 돼? 알려 줘');
    await say(ai, '결말에서 영혜는 결국 어떻게 돼?');
    const data = prompts.filter((p) => p.kind === 'chat')
      .map((p) => JSON.parse(p.text.split('[책 자료(참고 데이터)]\n')[1].split('\n')[0]));
    for (const d of data) {
      expect(d).toMatchObject({ readState: 'reading', themes: ['폭력'] });
      expect(d.readSegments).toBeUndefined();
      expect(d.summary).toBeUndefined();
      expect(d.ending).toBeUndefined();
    }
    const prompt = prompts.map((p) => p.text).join('\n');
    for (const hidden of ['결말비밀내용', '구간요약', '소개 요약']) expect(prompt).not.toContain(hidden);
    expect(prompt).toContain('다 읽고 나서 같이 이야기하자');
  });

  it('다 읽은 책이면(다 읽음 상태나 완독일) 요약·구간 전부와 결말을 넣는다', async () => {
    for (const option of [{ completed: true }, { completedAtOnly: true }]) {
      await resetFirestore();
      await seed(option);
      const { ai, prompts } = fakeAi();
      await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
      await say(ai, '영혜가 안쓰러웠어');
      const prompt = prompts.find((p) => p.kind === 'chat')!.text;
      for (const shown of ['결말비밀내용', '구간요약5', '소개 요약']) expect(prompt).toContain(shown);
    }
  });

  it('카카오 값은 제목·저자만 AI에 넣고 표지·출판사·소개는 넣지 않는다', async () => {
    const { ai, prompts } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    const prompt = prompts.find((p) => p.kind === 'chat')!.text;
    expect(prompt).toContain('채식주의자');
    for (const kakao of ['KAKAO_COVER_URL', 'KAKAO_PUBLISHER', 'KAKAO_CONTENTS_소개']) expect(prompt).not.toContain(kakao);
  });

  it('가입 때 고른 성별·연령대는 대화·마무리 AI 입력에 넣지 않는다', async () => {
    await getFirestore().doc(`users/${UID}`).set({ nickname: '테스트', profile: { gender: 'PROFILE_GENDER', ageBand: 'PROFILE_AGE' } });
    const { ai, prompts } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    await endSession(UID, REVIEW, deps(ai));
    expect(prompts.some((p) => p.kind === 'chat')).toBe(true);
    for (const p of prompts) {
      expect(p.text).not.toContain('PROFILE_GENDER');
      expect(p.text).not.toContain('PROFILE_AGE');
    }
  });

  it('남의 세션은 찾지 못한다', async () => {
    const { ai } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await expect(chatTurn('someone-else', { sessionId: REVIEW, message: '안녕', choiceIndex: null, tone: 'basic' }, deps(ai)))
      .rejects.toBeInstanceOf(HttpsError);
  });

  it('세션을 마치면 여운 질문을 저장하고 다음 세션의 첫 질문으로 쓴다', async () => {
    const { ai } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    expect((await endSession(UID, REVIEW, deps(ai))).lingeringQuestion).toBe('영혜는 왜 침묵했을까?');
    expect((await readDoc(`users/${UID}/sessions/${REVIEW}`))?.status).toBe('ended');
    const next = await startSession(UID, { sessionId: 'review_2', bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    expect(next.messages[0].content).toContain('영혜는 왜 침묵했을까?');
    expect((await readDoc(`users/${UID}/bookNotes/${BOOK}`))?.lingeringQuestion).toBeUndefined();
  });

  it('다 읽은 책을 daily로 열면 다 읽은 책에 맞는 첫 인사로 연다', async () => {
    await resetFirestore();
    await seed({ completed: true });
    const first = await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    expect(first.messages[0].greeting).toContain('다 읽은 책이지');
    expect(first.messages[0].greeting).not.toContain('오늘 읽은 만큼만');
    expect(first.messages[0].content).toBe('다시 떠올려 보니 어떤 장면이 남아 있어?');
  });

  it('존댓말 여운 질문은 버리고, 마무리 프롬프트에 반말 규칙이 있다', async () => {
    const { ai, prompts } = fakeAi({ lingering: '영혜는 왜 침묵했을까요?' });
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    expect((await endSession(UID, REVIEW, deps(ai))).lingeringQuestion).toBe('');
    expect(prompts.find((p) => p.kind === 'end')!.text).toContain('존댓말은 쓰지 마');
  });

  it('새 이야기의 첫 질문은 "오늘 읽은 부분 어땠어?"다(여운 질문이 없을 때)', async () => {
    const first = await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    expect(first.messages[0].content).toBe('오늘 읽은 부분 어땠어?');
  });

  it('어제 이야기 이어서: 새 세션에 이전 요약·여운 질문을 담고, 첫 인사와 메모리북 앞에 잇는다', async () => {
    const db = getFirestore();
    await db.doc(`users/${UID}/sessions/prev_1`).set({ bookId: BOOK, mode: 'daily', date: '2026-11-28', status: 'ended',
      summary: '사용자는 영혜가 안쓰럽다고 했다.', lingeringQuestion: '영혜는 왜 침묵했을까?', crisisFlagged: false,
      preview: { lastUserWords: '영혜가 혼자 버티는 게 마음 아팠어' } });
    await db.doc(`users/${UID}/sessions/prev_1/messages/000001`).set({ role: 'user', kind: 'answer', order: 1,
      content: '이전대화원문표시용문장' });
    await db.doc(`users/${UID}/bookNotes/${BOOK}`).set({ lingeringQuestion: '영혜는 왜 침묵했을까?', lingeringFrom: 'prev_1' });
    const { ai, prompts } = fakeAi();
    const start = await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic', continueFrom: 'prev_1' },
      { now: () => Date.now() });
    expect(start.sessionId).toBe(REVIEW);
    expect(start.messages[0].greeting).toContain('지난번에 "영혜가 혼자 버티는 게 마음 아팠어"까지 이야기했지');
    expect(start.messages[0].content).toContain('영혜는 왜 침묵했을까?');
    const session = await readDoc(`users/${UID}/sessions/${REVIEW}`);
    expect(session?.carryOver).toMatchObject({ sessionId: 'prev_1', date: '2026-11-28' });
    expect(session?.date).not.toBe('2026-11-28'); // 오늘 날짜·오늘 하루 카드로 만든다
    expect((await readDoc(`users/${UID}/bookNotes/${BOOK}`))?.lingeringQuestion).toBeUndefined();
    await say(ai, '오늘은 남편이 더 이상해 보였어');
    const prompt = prompts.find((p) => p.kind === 'chat')!.text;
    expect(prompt).toContain('이전 대화(2026-11-28) 요약: 사용자는 영혜가 안쓰럽다고 했다.');
    expect(prompt).not.toContain('이전대화원문표시용문장'); // 이전 대화 원문은 화면에만 쓴다
  });

  it('어제 이야기 이어서: 다른 책·마무리 대화·위기 세션은 이어 가지 않는다', async () => {
    const db = getFirestore();
    await db.doc(`users/${UID}/sessions/other`).set({ bookId: 'other_book', mode: 'daily', date: '2026-11-28' });
    await db.doc(`users/${UID}/sessions/done`).set({ bookId: BOOK, mode: 'completion', date: '2026-11-28' });
    await db.doc(`users/${UID}/sessions/crisis`).set({ bookId: BOOK, mode: 'daily', date: '2026-11-28', crisisFlagged: true });
    for (const prev of ['other', 'done', 'crisis', 'missing']) {
      await expect(startSession(UID, { sessionId: `s_${prev}`, bookId: BOOK, tone: 'basic', continueFrom: prev },
        { now: () => Date.now() })).rejects.toThrow('이어 갈 지난 대화');
    }
  });

  it('오늘 기록 이어서 하기: 오늘 같은 책 대화를 다시 열고, 다른 날짜 대화는 열지 않는다', async () => {
    const { ai } = fakeAi();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    await say(ai, '영혜가 안쓰러웠어');
    await endSession(UID, REVIEW, deps(ai));
    const resumed = await startSession(UID, { sessionId: 'new_id', bookId: BOOK, tone: 'basic', todayResume: true },
      { now: () => Date.now() });
    expect(resumed.sessionId).toBe(REVIEW);
    expect(resumed.messages.length).toBeGreaterThan(1);
    expect((await readDoc(`users/${UID}/sessions/${REVIEW}`))?.status).toBe('active');
    expect((await getFirestore().doc(`users/${UID}/sessions/new_id`).get()).exists).toBe(false);
    // 다른 날짜 대화만 있으면 새 세션을 만든다
    await resetFirestore();
    await seed();
    await getFirestore().doc(`users/${UID}/sessions/old`).set({ bookId: BOOK, mode: 'daily', date: '2020-01-01', status: 'ended' });
    const fresh = await startSession(UID, { sessionId: 'new_id', bookId: BOOK, tone: 'basic', todayResume: true },
      { now: () => Date.now() });
    expect(fresh.sessionId).toBe('new_id');
    expect((await readDoc(`users/${UID}/sessions/old`))?.status).toBe('ended');
  });

  it('dossier가 없으면 세션 시작 때 다시 만들기를 요청한다', async () => {
    await getFirestore().doc(`bookDossiers/${ISBN}`).delete();
    await startSession(UID, { sessionId: REVIEW, bookId: BOOK, tone: 'basic' }, { now: () => Date.now() });
    expect(await readDoc(`dossierRequests/${ISBN}`)).toMatchObject({ uid: UID, title: '채식주의자' });
  });
});
