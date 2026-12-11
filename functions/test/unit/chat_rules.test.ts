import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { buildBookContext, bookMode, DossierView, loreFor } from '../../src/chat/book_context';
import { splitMemory } from '../../src/chat/memory_book';
import { catchphraseRule, replySchema, systemPrompt } from '../../src/chat/prompts/chat';
import { allowConnection, allowedQuestionTypes, planTurn } from '../../src/chat/turn_policy';
import { ChatMessage, CONNECTION_DENY, CONTINUE_REQUEST, isDenial, isMaterial, OPENING_CHOICES, parseReply, QUESTION_REQUEST,
  wantsExplanation,
  ReplyFormatError, repeatsPhrase, shouldSuggestStory } from '../../src/chat/turn_rules';

// 작성: 2026-11-30 19:06 · 박건준
// 수정: 2026-12-02 08:40 · 박건준
// 목적: 대화 규칙(앱 conversation_flow_test에서 옮긴 것)과 진행 규칙·책 맥락·
//       메모리북·지난 기록 연결 규칙을 확인한다.

let order = 0;
/** 사용자 메시지 */
const user = (content: string, kind = 'answer'): ChatMessage => ({ role: 'user', content, kind, order: order++ });
/** 개굴이 메시지 */
const bot = (content: string, extra: Partial<ChatMessage> = {}): ChatMessage =>
  ({ role: 'assistant', content, kind: 'reply', order: order++, ...extra });
/** AI 답 JSON */
const reply = (o: { text?: string; quote?: string; perspective?: string; choices?: unknown[]; type?: string; kind?: string } = {}) =>
  JSON.stringify({ kind: o.kind ?? 'talk', reply: o.text ?? '그 장면이 남았구나. 그때 어떤 마음이었어?', quote: o.quote ?? '',
    choices: o.choices ?? ['슬펐어', '기뻤어'], perspective: o.perspective ?? 'normal', questionType: o.type ?? 'emotion' });
const opts = { allowCounterpoint: false, suggestStory: false, allowedTypes: ['emotion', 'scene'] };

const session = { mode: 'high' as const, usedQuestionTypes: [] as string[], counterpointUsed: false, crisisLevel: 0 };

describe('대화 메시지 규칙(앱에서 옮김)', () => {
  it('주제·건너뛰기·잘 모르겠어·맞장구는 실제 감상으로 세지 않는다', () => {
    expect(isMaterial(user(OPENING_CHOICES[0].value, 'topic'))).toBe(false);
    expect(isMaterial(user(QUESTION_REQUEST, 'skip'))).toBe(false);
    expect(isMaterial(user('잘 모르겠어ㅠㅠ'))).toBe(false);
    expect(isMaterial(user('응'))).toBe(false);
    expect(isMaterial(user('ㅋㅋㅋ'))).toBe(false);
    expect(isMaterial(user('슬펐어'))).toBe(true);
  });

  it('지어낸 인용은 버리고 사용자가 한 말 그대로의 인용만 남긴다', () => {
    const messages = [user('친구를 도운 장면이 좋았어')];
    const good = parseReply(reply({ quote: '친구를 도운 장면', text: '친구를 도운 장면이 특히 남았네. 도움받은 친구는 어떤 기분이었을까?' }), messages, opts);
    const invented = parseReply(reply({ quote: '나도 왕따를 당했어' }), messages, opts);
    expect(good.quote).toBe('친구를 도운 장면');
    expect(invented.quote).toBe('');
    expect(good.choices[good.choices.length - 1].kind).toBe('unsure');
  });

  it('실제 감상 5개에서 이야기를 제안하고 더 이야기하면 다음 제안을 미룬다', () => {
    const messages = [0, 1, 2, 3].map((i) => user(`내 생각 ${i}`));
    messages.push(user('잘 모르겠어', 'unsure'));
    expect(shouldSuggestStory(messages)).toBe(false);
    messages.push(user('나중에는 생각이 조금 달라졌어'));
    expect(shouldSuggestStory(messages)).toBe(true);
    messages.push(user(CONTINUE_REQUEST, 'continue'));
    messages.push(user('아직 한 가지 더 이야기하고 싶어'));
    expect(shouldSuggestStory(messages)).toBe(false);
    messages.push(user('이제 다른 선택도 이해가 돼'));
    expect(shouldSuggestStory(messages)).toBe(true);
  });

  it('형식이 틀린 AI 답은 저장하지 않는다', () => {
    for (const raw of ['[]', 'not json', '{"reply":""}', reply({ choices: ['a\nb', 'c'] })]) {
      expect(() => parseReply(raw, [user('좋았어')], opts)).toThrow(ReplyFormatError);
    }
  });

  it('바로 앞 두 답의 구절(8자 이상)을 또 쓰면 다시 요청하고, 사용자 말 안의 구절은 괜찮다', () => {
    const messages = [bot('영혜가 고기를 다 내다 버리던 몽환적이고 충격적인 그 장면이 떠오르네. 어땠어?'),
      user('가족이라는 이름의 폭력 같았어'), bot('그 말이 묵직하네. 누가 가장 마음에 걸렸어?'), user('아버지가 너무했어')];
    expect(() => parseReply(reply({ text: '몽환적이고 충격적인 그 장면이 또 생각나네. 아버지는 왜 그랬을까?' }), messages, opts))
      .toThrow('되풀이');
    expect(() => parseReply(reply({ text: '가족이라는 이름의 폭력이라는 말이 남네. 아버지는 왜 그랬을까?' }), messages, opts))
      .not.toThrow();
    expect(repeatsPhrase('전혀 다른 말이야', ['영혜가 고기를 다 내다 버리던'], [])).toBe(false);
  });

  it('질문이 여럿이거나 되풀이되거나 너무 긴 답은 다시 요청한다', () => {
    const messages = [bot('어떤 기분이 들었어?'), user('기뻤어')];
    for (const text of ['왜 기뻤어? 어떤 장면이었어?', '기뻤구나. 어떤 기분이 들었어?', '하나야. 둘이야. 셋이야. 넷이야. 다섯이야. 여섯이야.', '가'.repeat(601)]) {
      expect(() => parseReply(reply({ text }), messages, opts)).toThrow(ReplyFormatError);
    }
    expect(() => parseReply(reply({ perspective: 'opposite', text: '다르게 볼 수도 있지 않을까?' }), messages, opts))
      .toThrow(ReplyFormatError);
  });

  it('반대편 답의 선택지는 "다른 해석도 이해돼"·"내 생각은 그대로야"로 정해진다', () => {
    const parsed = parseReply(reply({ perspective: 'opposite', text: '나는 반대로 생각해 봤어. 그렇게 보면 서툴렀던 거 아닐까?' }),
      [user('장미가 너무 이기적이었어')], { ...opts, allowCounterpoint: true });
    expect(parsed.counterpoint).toBe(true);
    expect(parsed.choices.map((c) => c.label)).toEqual(['다른 해석도 이해돼', '내 생각은 그대로야', '잘 모르겠어']);
  });

  it('허락되지 않은 질문 유형은 none으로 바꾼다', () => {
    expect(parseReply(reply({ type: 'intent' }), [user('좋았어')], opts).questionType).toBe('none');
  });

  it('사용자 말을 거의 그대로 되풀이한 답은 다시 요청하고, 짧은 인용은 허용한다', () => {
    const said = [user('제목이 왜 이렇게 지어졌는지 계속 생각하게 되는 책이었어')];
    for (const text of ['제목이 왜 그렇게 지어졌는지 계속 생각하게 되는 책이었어',
      '제목이 왜 이렇게 지어졌는지 계속 생각하게 되는 책이었어. 마음이 울컥해지더라. 어떤 느낌이었어?']) {
      expect(() => parseReply(reply({ text }), said, opts)).toThrow(ReplyFormatError);
    }
    expect(parseReply(reply({ text: '계속 생각하게 되는 책이었구나. 제목에서 뭐가 제일 걸렸어?' }), said, opts).content)
      .toContain('계속 생각하게');
    // 받아 주는 문장("~였구나")은 사용자 목소리가 아니라 괜찮다
    expect(parseReply(reply({ text: '제목이 왜 이렇게 지어졌는지 계속 생각하게 되는 책이었구나. 어떤 장면에서 그랬어?' }),
      said, opts).content).toContain('책이었구나');
  });

  it('반대로 말하지 않은 반대편, 내부 말, 묻지 않은 민감한 장면은 다시 요청한다', () => {
    const said = [user('남편은 잘못이 없다고 생각해')];
    const turn = { ...opts, allowCounterpoint: true };
    expect(() => parseReply(reply({ perspective: 'opposite', text: '나도 그렇게 생각해. 남편은 어땠어?' }), said, turn))
      .toThrow(ReplyFormatError);
    expect(() => parseReply(reply({ text: '반대편 규칙에 따라 말할게. 남편은 어땠어?' }), said, opts)).toThrow(ReplyFormatError);
    expect(() => parseReply(reply({ text: '손목을 긋던 장면이 강렬했어. 어땠어?' }), said, opts)).toThrow(ReplyFormatError);
    expect(() => parseReply(reply({ choices: ['자해 장면', '가족 모임'] }), said, opts)).toThrow(ReplyFormatError);
    // 사용자가 먼저 말했으면 받아서 이야기할 수 있다
    expect(parseReply(reply({ text: '그 자해 장면이 계속 남았구나. 어떤 마음이었어?' }), [user('자해 장면이 충격이었어')], opts)
      .content).toContain('자해');
  });

  it('입버릇은 문장 수에 세지 않는다', () => {
    const text = '정리하면 이거야. 영혜는 끝까지 버텼어. 가족은 그걸 못 받아들였지. 너는 누구 편이야?';
    expect(parseReply(reply({ text }), [user('영혜가 답답했어')], opts).content).toBe(text);
    expect(() => parseReply(reply({ text: '하나야. 둘이야. 셋이야. 넷이야. 다섯이야. 여섯이야?' }), [user('영혜가 답답했어')], opts))
      .toThrow(ReplyFormatError);
  });

  it('바로 앞 답에서 입버릇을 썼으면 이번에는 쓰지 말라고 한다', () => {
    const opening: ChatMessage = { role: 'assistant', kind: 'opening', content: '흐앙… 어서 와' };
    expect(catchphraseRule('soft', [opening, user('좋았어')])).toBe('');
    expect(catchphraseRule('soft', [bot('흐앙… 그 마음 알 것 같아. 어떤 장면이었어?'), user('좋았어')])).toContain('입버릇 없이');
    expect(catchphraseRule('fact', [bot('흐앙… 그 마음 알 것 같아.'), user('좋았어')])).toBe('');
  });
});

describe('진행 규칙', () => {
  it('같은 질문 유형을 연속으로 쓰지 않고, 제목 기반 모드는 해석·작가 의도를 뺀다', () => {
    expect(allowedQuestionTypes('high', ['scene'], 1, 0).types).not.toContain('scene');
    expect(allowedQuestionTypes('title', [], 1, 0).types).toEqual(['emotion', 'character', 'scene', 'change']);
    expect(allowedQuestionTypes('medium', [], 1, 0).types).not.toContain('intent');
    expect(allowedQuestionTypes('high', [], 1, 1).types).not.toContain('symbol');
  });

  it('감상 3개가 넘었는데 한 유형만 썼으면 새 유형만 허락한다', () => {
    const { types, preferNewType } = allowedQuestionTypes('high', ['emotion', 'emotion'], 3, 0);
    expect(preferNewType).toBe(true);
    expect(types).not.toContain('emotion');
  });

  it('반대편은 실제 생각 2개 뒤에, 질문 차례·위기·이미 쓴 세션에서는 허락하지 않는다', () => {
    const messages = [user('인물 이야기', 'topic'), user('안타까웠어')];
    expect(planTurn(messages, session).counterpointAllowed).toBe(false);
    messages.push(user('도와줄 친구가 있었으면 좋겠어'));
    expect(planTurn(messages, session).counterpointAllowed).toBe(true);
    expect(planTurn([...messages, user('넌 어떻게 생각해?')], session).counterpointAllowed).toBe(false);
    expect(planTurn(messages, { ...session, crisisLevel: 1 }).counterpointAllowed).toBe(false);
    expect(planTurn(messages, { ...session, counterpointUsed: true }).counterpointAllowed).toBe(false);
  });

  it('반대편이 허락되지 않으면 답 스키마에 opposite가 없다', () => {
    const plan = planTurn([user('좋았어')], session);
    expect(JSON.stringify(replySchema(plan))).not.toContain('opposite');
  });
});

describe('책 맥락과 책갈피', () => {
  const dossier: DossierView = {
    status: 'ready', confidence: 'high', summary: '소개', themes: ['우정'], moods: ['따뜻함'],
    characters: [{ name: '영혜', role: '주인공', description: '고기를 먹지 않는다' }, { name: '인혜', role: '언니', description: '가게를 한다' }],
    plotSegments: [0, 20, 40, 60, 80].map((p, i) => ({ order: i + 1, approxStartPercent: p, title: `구간${i + 1}`, summary: `요약${i + 1}` })),
  };
  const book = { title: '책', author: '저자', isbn: '9788936433598', completed: false };

  it('dossier 상태·확신도로 대화 방식을 정한다', () => {
    expect(bookMode(dossier)).toBe('high');
    expect(bookMode({ ...dossier, confidence: 'medium' })).toBe('medium');
    expect(bookMode({ ...dossier, status: 'unknown' })).toBe('title');
    expect(bookMode(null)).toBe('title');
  });

  it('다 읽기 전에는 줄거리 구간·책 전체 요약·결말을 주지 않고 주제·분위기만 준다', () => {
    const ctx = buildBookContext(book, dossier, ['결말'], '');
    expect(ctx.data.readState).toBe('reading');
    expect(ctx.data.readSegments).toBeUndefined();
    expect(ctx.data.summary).toBeUndefined();
    expect(ctx.data.ending).toBeUndefined();
    expect(ctx.data).toMatchObject({ themes: ['우정'], moods: ['따뜻함'] });
  });

  it('다 읽기 전에도 스포일러 없는 소개(intro)는 준다(없거나 비면 뺀다)', () => {
    expect(buildBookContext(book, { ...dossier, intro: '앞부분 소개' }, [], '').data.intro).toBe('앞부분 소개');
    expect(buildBookContext(book, { ...dossier, intro: ' ' }, [], '').data.intro).toBeUndefined();
    expect(buildBookContext(book, dossier, [], '').data.intro).toBeUndefined();
  });

  it('다 읽은 뒤에는 요약·구간 전부·결말을 준다', () => {
    const done = buildBookContext({ ...book, completed: true }, dossier, ['결말'], '');
    expect(done.data.readState).toBe('completed');
    expect(done.data.summary).toBe('소개');
    expect((done.data.readSegments as unknown[]).length).toBe(5);
    expect(done.data.ending).toEqual(['결말']);
  });

  it('다 읽기 전 프롬프트는 결말·뒷부분 질문을 다 읽은 뒤로 미루라고 지시한다', () => {
    const rules = systemPrompt('basic', planTurn([user('결말 알려 줘')], session), buildBookContext(book, dossier, [], ''), 0);
    expect(rules).toContain('다 읽고 나서 같이 이야기하자');
    expect(rules).not.toContain('askOnly');
  });

  it('로어북은 사용자 말에 이름이 나온 인물만 넣는다', () => {
    expect(loreFor(dossier.characters, '영혜가 안쓰러웠어').map((c) => c.name)).toEqual(['영혜']);
    const ctx = buildBookContext(book, dossier, [], '영혜가 안쓰러웠어');
    expect((ctx.data.characters as { name: string }[]).map((c) => c.name)).toEqual(['영혜']);
  });

  it('제목 기반 모드에서는 제목·저자만 넣는다', () => {
    const ctx = buildBookContext(book, { ...dossier, status: 'unknown' }, [], '');
    expect(ctx.data).toEqual({ title: '책', author: '저자', mode: 'title', readState: 'reading' });
    expect(systemPrompt('basic', planTurn([user('좋았어')], { ...session, mode: 'title' }), ctx, 0)).toContain('내용(줄거리·인물)을 확실히 알지 못해');
  });
});

describe('메모리북', () => {
  it('최근 10턴(20개)은 그대로 두고, 그 앞이 10개 넘게 쌓이면 요약으로 넘긴다', () => {
    const many = (n: number) => Array.from({ length: n }, (_, i) => (i % 2 ? bot(`답${i}`) : user(`말${i}`)));
    expect(splitMemory(many(20)).older).toHaveLength(0);
    expect(splitMemory(many(28)).older).toHaveLength(0);
    const split = splitMemory(many(31));
    expect(split.older).toHaveLength(11);
    expect(split.recent).toHaveLength(20);
  });
});

describe('지난 기록 연결 규칙', () => {
  const memories = [{ id: 'session_old_0', said: '친구를 끝까지 도운 장면이 따뜻했어', bookTitle: '어린 왕자' }];
  const connect = (text: string, memoryQuote: string, memoryId = 'session_old_0') => JSON.stringify({ reply: text, quote: '',
    choices: ['응 비슷했어'], perspective: 'normal', questionType: 'connection', memoryId, memoryQuote });
  const connectOpts = { ...opts, allowedTypes: ['connection', 'emotion'], memories };

  it('기억 원문의 말과 책 제목을 넣은 연결만 통과하고, "그건 좀 달라"를 붙인다', () => {
    const parsed = parseReply(connect("지난번 『어린 왕자』 이야기할 때 '친구를 끝까지 도운'이라고 했잖아. 이번에도 그랬어?",
      '친구를 끝까지 도운'), [user('영혜를 도와주고 싶었어')], connectOpts);
    expect(parsed.connection).toBe('session_old_0');
    expect(parsed.choices.map((c) => c.label)).toEqual(['응 비슷했어', CONNECTION_DENY, '잘 모르겠어']);
  });

  it('원문에 없는 말, 다른 책 제목, 받지 않은 기억 id, 기억 없이 "지난번 …했잖아"는 다시 요청한다', () => {
    const said = [user('영혜를 도와주고 싶었어')];
    for (const raw of [
      connect("지난번 『어린 왕자』 이야기할 때 '친구가 미웠어'라고 했잖아. 이번엔?", '친구가 미웠어'),
      connect("지난번 『데미안』 이야기할 때 '친구를 끝까지 도운'이라고 했잖아. 이번엔?", '친구를 끝까지 도운'),
      connect("지난번 『어린 왕자』 이야기할 때 '친구를 끝까지 도운'이라고 했잖아. 이번엔?", '친구를 끝까지 도운', 'other_0'),
    ]) {
      expect(() => parseReply(raw, said, connectOpts)).toThrow(ReplyFormatError);
    }
    expect(() => parseReply(reply({ text: '지난번에 네가 슬펐다고 했잖아. 이번엔 어때?' }), said, opts)).toThrow(ReplyFormatError);
  });

  it('부정하는 말을 알아본다', () => {
    for (const t of [CONNECTION_DENY, '그거 아닌데', '상관없어', '별로 관련 없는 것 같아', '아니야 달라']) expect(isDenial(t)).toBe(true);
    for (const t of ['응 비슷했어', '맞아 그런 느낌이었어']) expect(isDenial(t)).toBe(false);
    expect(isMaterial(user(CONNECTION_DENY))).toBe(false);
  });

  it('연결 차례: 세 번째 턴부터, 세션당 1회, 위기 0단계, 질문한 차례가 아닐 때만', () => {
    const talk = [user('영혜가 답답했어요 정말'), bot('어땠어?'), user('가족들이 너무했어요'), bot('그랬구나?'),
      user('그래도 영혜가 끝까지 버틴 게 대단했어')];
    const base = { ...session, turnCount: 2, memorySearches: 0 };
    expect(planTurn(talk, base).connectionEligible).toBe(true);
    expect(planTurn(talk, { ...base, turnCount: 1 }).connectionEligible).toBe(false);
    expect(planTurn(talk, { ...base, connectionUsed: true }).connectionEligible).toBe(false);
    expect(planTurn(talk, { ...base, crisisLevel: 1 }).connectionEligible).toBe(false);
    expect(planTurn(talk, { ...base, memorySearches: 3 }).connectionEligible).toBe(false);
    expect(planTurn([...talk, bot('응?'), user('넌 어떻게 생각해?')], base).connectionEligible).toBe(false);
    // 반대편을 아직 안 썼으면 감상 2개째 차례는 반대편에 먼저 준다
    expect(planTurn(talk.slice(0, 3), { ...base }).connectionEligible).toBe(false);
    const plan = allowConnection(planTurn(talk, base));
    expect(plan.allowedTypes[0]).toBe('connection');
    expect(plan.counterpointAllowed).toBe(false);
    expect(allowedQuestionTypes('high', [], 1, 0).types).not.toContain('connection');
  });

  it('바로 앞 답이 이야기 만들기를 권했으면 이번에는 다시 권하지 않는다', () => {
    const five = ['하나 같은 생각', '둘 같은 생각', '셋 같은 생각', '넷 같은 생각', '다섯 같은 생각'].flatMap((t) => [bot('어땠어?'), user(t)]);
    expect(planTurn(five, session).suggestStory).toBe(true);
    const again = [...five, bot('한 장으로 남겨 볼까?', { suggestStory: true }), user('여섯 번째 생각도 있어')];
    expect(planTurn(again, session).suggestStory).toBe(false);
    expect(planTurn([...again, bot('그렇구나?'), user('일곱 번째 생각이야')], session).suggestStory).toBe(true);
  });

  it('기억 검색·대화 코드에는 다른 사용자 기록으로 가는 경로(collectionGroup)가 없다', () => {
    for (const dir of ['src/memory', 'src/chat']) {
      for (const file of readdirSync(dir).filter((f) => f.endsWith('.ts'))) {
        expect(readFileSync(join(dir, file), 'utf8')).not.toMatch(/collectionGroup\(/);
      }
    }
  });
});

describe('설명 차례와 깊이 있는 답(12d)', () => {
  const long = (n: number) => '아브락사스는 선과 악을 함께 품은 신이야. '.repeat(Math.ceil(n / 10)).slice(0, n);

  it('설명 답(explain)은 2,500자까지 받고 문단·목록 줄바꿈을 남긴다. 넘으면 다시 요청한다', () => {
    const text = '아브락사스는 헤세가 그노시스 전통에서 가져온 이름이야.\n\n• 선과 악을 하나로 품는 신\n• 싱클레어가 두 세계를 함께 받아들이는 상징\n\n그래서 이 이름이 중요한 거야. 너는 어느 쪽 세계에 더 끌렸어?';
    const parsed = parseReply(reply({ kind: 'explain', text }), [user('아브락사스가 뭐야?')], opts);
    expect(parsed.kind).toBe('explain');
    expect(parsed.content).toContain('\n\n• 선과 악을');
    expect(() => parseReply(reply({ kind: 'explain', text: long(2400) }), [user('자세히 설명해 줘')], opts)).not.toThrow();
    expect(() => parseReply(reply({ kind: 'explain', text: long(2501) }), [user('자세히 설명해 줘')], opts)).toThrow('reply');
    expect(() => parseReply(reply({ kind: 'explain', text: '왜일까? 정말 왜일까? 너는 왜라고 봐?' }), [user('왜야?')], opts))
      .toThrow('문장 수');
    // 다시 요청한 답은 감상 답 7문장·물음표 둘까지 받는다
    const six = '하나야. 둘이야. 셋이야. 넷이야. 다섯이야. 그렇지 않아? 너는 어땠어?';
    expect(() => parseReply(reply({ text: six }), [user('좋았어')], opts)).toThrow('문장 수');
    expect(() => parseReply(reply({ text: six }), [user('좋았어')], { ...opts, lenient: true })).not.toThrow();
  });

  it('설명을 원했는데 300자 미만 감상 답(talk)이면 다시 요청하고, 감상 답은 600자까지 받는다', () => {
    const asked = { ...opts, wantExplain: true };
    expect(() => parseReply(reply(), [user('싱클레어와 데미안 관계를 어떻게 봐야 해?')], asked)).toThrow('설명 부족');
    expect(() => parseReply(reply({ kind: 'explain', text: '데미안은 싱클레어를 이끄는 거울 같은 인물이야. 너는 어떻게 봤어?' }),
      [user('관계를 어떻게 봐야 해?')], asked)).not.toThrow();
    expect(() => parseReply(reply({ text: `${'영혜의 마음이 이해되고 '.repeat(60)}`.slice(0, 590) + ' 너는?' }),
      [user('영혜가 답답했어')], opts)).not.toThrow();
    expect(wantsExplanation('아브락사스가 뭐야', false)).toBe(true);
    expect(wantsExplanation('헤세가 쓴 시대 배경 알려 줘', false)).toBe(true);
    expect(wantsExplanation('영혜가 답답했어', false)).toBe(false);
  });

  it('설명 답은 책 용어 되풀이를 8자가 아니라 24자 넘게 이어질 때만 되풀이로 본다', () => {
    const prev = bot('싱클레어와 데미안의 관계는 서로를 비추는 거울 같아. 너는 어땠어?');
    const again = '싱클레어와 데미안의 관계를 시대 배경으로 보면 더 넓어져. 1차 대전 전후의 불안이 깔려 있거든.';
    expect(() => parseReply(reply({ kind: 'explain', text: again }), [prev, user('시대 배경은?')], opts)).not.toThrow();
  });

  it('책 맥락: 다 읽기 전에도 작가·시대·개념·해석·읽기 안내는 넣고 줄거리·결말은 빼며, 모르는 책은 limited만', () => {
    const v4: DossierView = { status: 'ready', confidence: 'high', summary: '소개', themes: ['성장'], moods: ['몽환'],
      characters: [], plotSegments: [{ order: 1, approxStartPercent: 0, title: '구간1', summary: '요약1' }],
      authorContext: '헤세는 독일 작가다', historicalContext: '1차 대전 무렵', keyConcepts: [{ term: '아브락사스', explanation: '선과 악의 신' }],
      interpretations: ['자기 찾기의 이야기'], readingGuide: ['두 세계를 생각해 본다'] };
    const book = { title: '데미안', author: '헤르만 헤세', isbn: '9788937460449', completed: false };
    const reading = buildBookContext(book, v4, ['결말'], '');
    expect(reading.data).toMatchObject({ readState: 'reading', authorContext: '헤세는 독일 작가다',
      keyConcepts: [{ term: '아브락사스', explanation: '선과 악의 신' }], interpretations: ['자기 찾기의 이야기'] });
    expect(reading.data.summary).toBeUndefined();
    expect(reading.data.ending).toBeUndefined();
    const partial = buildBookContext(book, { ...v4, confidence: 'low' }, [], '');
    expect(partial.mode).toBe('title');
    expect(partial.data).toMatchObject({ authorContext: '헤세는 독일 작가다' });
    expect(partial.data.readSegments).toBeUndefined();
    const limited = buildBookContext(book, { ...v4, status: 'limited' }, [], '');
    expect(limited.data).toEqual({ title: '데미안', author: '헤르만 헤세', mode: 'title', readState: 'reading', limited: true });
    const prompt = systemPrompt('basic', planTurn([user('좋았어')], { ...session, mode: 'title' }), limited, 0);
    expect(prompt).toContain('자세히 모르는 책');
    expect(prompt).toContain('따옴표로 인용하지 마');
    const known = systemPrompt('basic', planTurn([user('좋았어')], session), reading, 0);
    expect(known).toContain('네가 원래 아는 일반 지식');
    expect(known).toContain('사용자가 직접 말한 장면·사건은 그 장면까지 깊게 설명해도 돼');
    expect(JSON.stringify(replySchema(planTurn([user('좋았어')], session)))).toContain('"explain"');
  });
});
