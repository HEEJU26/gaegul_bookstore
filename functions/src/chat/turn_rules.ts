/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 목적: 대화 메시지 규칙. 앱의 `conversation_turn.dart`(기존 개발팀)를 서버로
 *       옮겼다. 메시지 모양은 지금 대화 화면(`conversation_chat.dart`)이 읽는
 *       필드(role, content, kind, choices, quote, perspective, greeting,
 *       suggestStory, tone)를 그대로 쓴다.
 * 근거: 기획 — 최종기획서 4-1(대화), 4-2 "사용자가 실제로 한 말만 사용"
 */

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: ChoiceKind
 * 목적: 선택지 종류. answer(답), topic(주제), unsure(잘 모르겠어),
 *       compose(직접 쓰기).
 */
export type ChoiceKind = 'answer' | 'topic' | 'unsure' | 'compose';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: Choice
 * 목적: 선택지 칩 하나. `value`는 누르면 보내는 글이다.
 */
export interface Choice {
  label: string;
  value: string;
  kind: ChoiceKind;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: UserKind
 * 목적: 사용자 말 종류. answer(답), topic(주제 칩), skip(다른 질문),
 *       continue(더 이야기하기), unsure(잘 모르겠어), compose(직접 쓰기).
 */
export type UserKind = 'answer' | 'topic' | 'skip' | 'continue' | 'unsure' | 'compose';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 클래스: ChatMessage
 * 목적: 세션 메시지 하나(`users/{uid}/sessions/{sessionId}/messages`).
 *       - role: user·assistant
 *       - kind: 사용자 말 종류, 개굴이는 opening·reply·crisis
 *       - counterpoint: 반대편 개굴이 답이면 true(`perspective: opposite`와 같다)
 *       - crisis: 위기 안내 메시지면 그 단계(2·3)
 *       - order: 세션 안 순서(0부터)
 */
export interface ChatMessage {
  role: 'user' | 'assistant';
  content: string;
  kind: string;
  order: number;
  choices?: Choice[];
  quote?: string;
  perspective?: 'normal' | 'opposite';
  counterpoint?: boolean;
  greeting?: string;
  suggestStory?: boolean;
  tone?: string;
  questionType?: string;
  crisis?: number;
  bookDocumentId?: string;
  connection?: string; // 연결 질문이면 근거로 쓴 기억 청크 id(앱은 쓰지 않는다)
  answerKind?: 'explain' | 'talk'; // 개굴이 답 종류(12d, 설명·감상)
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 변수: QUESTION_REQUEST, CONTINUE_REQUEST
 * 목적: 앱 버튼이 보내는 조작 문구. 감상으로 세지 않는다. 앱의
 *       `conversationQuestionRequest`·`conversationContinueRequest`와 같아야 한다.
 */
export const QUESTION_REQUEST = '이 질문은 건너뛸게. 다른 질문을 해 줘.'; // "다른 질문" 버튼
export const CONTINUE_REQUEST = '조금 더 이야기하고 싶어.'; // "더 이야기하기" 버튼

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 변수: OPENING_CHOICES
 * 목적: 첫 질문의 주제 칩 세 개.
 */
export const OPENING_CHOICES: Choice[] = [
  { label: '💗 마음이 움직인 장면', value: '마음이 움직인 장면부터 이야기할래.', kind: 'topic' },
  { label: '👤 신경 쓰인 인물', value: '신경 쓰인 인물이나 글쓴이의 생각부터 이야기할래.', kind: 'topic' },
  { label: '💡 나라면?', value: '나라면 어땠을지 이야기할래.', kind: 'topic' },
];

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 변수: COUNTERPOINT_CHOICES
 * 목적: 반대편 개굴이 답의 선택지. 생각을 바꾸라고 요구하지 않게 양쪽을 연다.
 * 근거: 기획 — 최종기획서 4-1 반대편 개굴이 "선택지"
 */
export const COUNTERPOINT_CHOICES: Choice[] = [
  { label: '다른 해석도 이해돼', value: '다른 해석도 이해돼', kind: 'answer' },
  { label: '내 생각은 그대로야', value: '내 생각은 그대로야', kind: 'answer' },
];

/**
 * 작성: 2026-11-30 20:37 · 박건준
 * 변수: CATCHPHRASES
 * 목적: 성격별 입버릇. 프롬프트(`TONE_RULES`)와 답 검사가 같은 목록을 쓴다.
 *       - 답 검사: 입버릇은 문장 수에 세지 않는다
 *       - 프롬프트: 바로 앞 답에서 쓴 입버릇은 이번에 쓰지 않게 한다
 * 근거: 기획 — 최종기획서 4-1 "개굴이 성격 3종"(말버릇). 07단계 실제 확인에서
 *       T 개굴이(옛 팩트개굴)가 "정리하면 이거야."를 문장으로 세어 답 형식
 *       오류가 났다
 */
export const CATCHPHRASES: Record<string, string[]> = {
  basic: ['오 잠깐잠깐!', '개굴, 그거 궁금한데?'],
  soft: ['흐앙…', '개굴… 마음 아파'],
  fact: ['정리하면 이거야.', '개굴. 결론.'],
};

/**
 * 작성: 2026-11-30 20:37 · 박건준
 * 함수: catchphraseStem
 * 목적: 입버릇에서 끝 문장부호를 뗀 줄기를 만든다("흐앙…" → "흐앙").
 * 인자: phrase — 입버릇
 * 반환: 비교용 줄기
 */
const catchphraseStem = (phrase: string): string => phrase.replace(/[.!?…\s]+$/u, '');

/**
 * 작성: 2026-11-30 20:37 · 박건준
 * 함수: usedCatchphrase
 * 목적: 글에 그 성격의 입버릇이 들어 있는지 본다.
 * 인자: tone — 성격 id
 *       text — 개굴이 답
 * 반환: 들어 있으면 true
 */
export function usedCatchphrase(tone: string, text: string): boolean {
  return (CATCHPHRASES[tone] ?? []).some((phrase) => text.includes(catchphraseStem(phrase)));
}

/**
 * 작성: 2026-11-30 21:50 · 박건준
 * 변수: CONNECTION_DENY
 * 목적: 연결 질문에 붙는 "아니야" 선택지. 고르면 그 연결을 막고, 감상으로 세지
 *       않는다(`isControl`). 앱의 `conversation_turn.dart`와 같은 문구다.
 * 근거: 기획 — 08단계 결정 "선택지 '그건 좀 달라'"
 */
export const CONNECTION_DENY = '그건 좀 달라';

/**
 * 작성: 2026-11-30 21:50 · 박건준
 * 함수: isDenial
 * 목적: 연결 질문 바로 다음 사용자 말이 그 연결을 부정하는지 본다.
 * 인자: text — 사용자 말
 * 반환: "그건 좀 달라"를 골랐거나 "아닌데·상관없어·관련 없어" 같은 말이면 true
 * 근거: 기획 — 08단계 결정 "부정 예: '그거 아닌데', '상관없어'"
 */
export function isDenial(text: string): boolean {
  const t = text.trim();
  return t === CONNECTION_DENY ||
    /(아닌데|아니야|아니거든|아닌\s*것\s*같|그거\s*아니|그건\s*아니|상관\s*없|관련\s*없|관계\s*없|안\s*비슷|별로\s*안\s*비슷|다른\s*얘기|그건\s*좀\s*달라)/u.test(t);
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 변수: RECOMMENDED_TURNS
 * 목적: 이야기 만들기를 제안하는 실제 감상 수.
 * 근거: 미확인 — 기존 앱 값 5개를 그대로 옮겼다(09단계 카드 개편에서 바뀐다)
 */
export const RECOMMENDED_TURNS = 5;

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: plain
 * 목적: 끝 문장부호·공백을 지우고 비교용 글로 만든다.
 * 인자: text — 글
 * 반환: 공백 없는 글
 */
function plain(text: string): string {
  return text.trim().replace(/[.!?…ㅠㅜ\s]+$/u, '').replace(/\s+/gu, '');
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: isUncertain
 * 목적: "잘 모르겠어", "기억 안 나" 같은 확신 없는 답인지 판단한다.
 * 인자: text — 사용자 글
 * 반환: 정해 둔 표현이면 true
 */
export function isUncertain(text: string): boolean {
  return ['잘모르겠어', '모르겠어', '모르겠어요', '잘모르겠어요', '몰라', '몰라요', '잘모르겠는데',
    '생각이안나', '생각안나', '기억이안나', '기억안나'].includes(plain(text));
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-11-30 21:31 · 박건준
 * 함수: isControl
 * 목적: 사용자 메시지가 감상이 아닌 조작인지 판단한다(주제 칩·건너뛰기·더
 *       이야기하기·잘 모르겠어·짧은 맞장구·ㅋㅋ만 있는 말).
 * 인자: message — 메시지
 * 반환: 조작이면 true
 */
export function isControl(message: Pick<ChatMessage, 'content' | 'kind'>): boolean {
  if (typeof message.content !== 'string') return true;
  if (['topic', 'skip', 'continue', 'unsure', 'compose'].includes(message.kind)) return true;
  const text = message.content.trim();
  const short = plain(text);
  return text === QUESTION_REQUEST || text === CONTINUE_REQUEST || text === CONNECTION_DENY ||
    OPENING_CHOICES.some((c) => c.value === text || c.label === text) || isUncertain(text) ||
    ['다른질문', '다른질문해줘', '응', '응응', '네', '넵', '예', 'ㅇㅇ', '어', '그래', '알겠어', '알겠어요', '오케이']
      .includes(short) ||
    /^[ㅋㅎㅠㅜ\s.!?…]+$/u.test(text);
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: isMaterial
 * 목적: 이야기 카드 재료가 되는 실제 감상인지 판단한다.
 * 인자: message — 메시지
 * 반환: 사용자의 조작 아닌 말이면 true
 */
export function isMaterial(message: Pick<ChatMessage, 'role' | 'content' | 'kind'>): boolean {
  return message.role === 'user' && typeof message.content === 'string' && message.content.trim().length > 0 &&
    !isControl(message);
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: userKindOf
 * 목적: 사용자 글의 종류를 정한다(버튼 문구·잘 모르겠어·그 밖 답).
 * 인자: text — 사용자 글
 * 반환: 종류
 */
export function userKindOf(text: string): UserKind {
  if (text === QUESTION_REQUEST) return 'skip';
  if (text === CONTINUE_REQUEST) return 'continue';
  return isUncertain(text) ? 'unsure' : 'answer';
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: needsGentle
 * 목적: 마지막 답이 짧거나(12자 이하) 확신이 없어 쉬운 양자택일이 필요한지
 *       판단한다.
 * 인자: messages — 대화(마지막이 방금 사용자 말)
 * 반환: 필요하면 true
 * 근거: 미확인 — 짧은 답 기준 12자(기존 앱 값)
 */
export function needsGentle(messages: ChatMessage[]): boolean {
  const last = messages[messages.length - 1];
  if (!last || last.role !== 'user') return false;
  if (last.kind === 'unsure' || isUncertain(last.content)) return true;
  if (['topic', 'skip', 'continue'].includes(last.kind)) return false;
  return [...last.content.trim()].length <= 12;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: lastUserAsked
 * 목적: 마지막 사용자 말이 개굴이에게 묻는 질문인지 판단한다. 질문이면 답이
 *       먼저고 반대편 개굴이는 쓰지 않는다.
 * 인자: messages — 대화
 * 반환: 물음표로 끝나거나 "알아·기억나·왜·넌·어떻게 생각"이 있으면 true
 */
export function lastUserAsked(messages: ChatMessage[]): boolean {
  const last = [...messages].reverse().find((m) => m.role === 'user');
  if (!last || last.kind !== 'answer') return false;
  const text = last.content.trim();
  if (!text) return false;
  if (/[?？]$/u.test(text)) return true;
  return /(알아|기억나|어때|일까|을까|니\s*$|냐\s*$|왜(?!냐)|넌|너는|네 생각|어떻게 생각)/u.test(text);
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-11-30 21:31 · 박건준
 * 함수: shouldSuggestStory
 * 목적: 이번 차례에 이야기 만들기를 제안할지 정한다. 마지막 말이 실제 감상이고
 *       감상이 5개 이상일 때. "더 이야기하기"를 눌렀으면 그 뒤로 2개 더 쌓였을 때.
 * 인자: messages — 대화
 * 반환: 제안하면 true
 */
export function shouldSuggestStory(messages: ChatMessage[], recommended = RECOMMENDED_TURNS): boolean {
  const last = messages[messages.length - 1];
  const counts = materialCounts(messages);
  return suggestFromCounts(!!last && isMaterial(last), counts.materials, counts.lastContinueAt, recommended);
}

/**
 * 작성: 2026-11-30 21:50 · 박건준
 * 함수: materialCounts
 * 목적: 메시지에서 실제 감상 수와 마지막 "더 이야기하기" 때의 감상 수를 센다.
 *       서버는 이 값을 세션(`materialCount`, `lastContinueAt`)에 들고 다녀
 *       메시지를 전부 읽지 않는다.
 * 인자: messages — 메시지
 * 반환: 감상 수, 마지막 더 이야기하기 때의 감상 수(없으면 -1)
 */
export function materialCounts(messages: ChatMessage[]): { materials: number; lastContinueAt: number } {
  let materials = 0;
  let lastContinueAt = -1;
  for (const m of messages) {
    if (isMaterial(m)) materials++;
    if (m.role === 'user' && m.content === CONTINUE_REQUEST) lastContinueAt = materials;
  }
  return { materials, lastContinueAt };
}

/**
 * 작성: 2026-11-30 21:50 · 박건준
 * 함수: suggestFromCounts
 * 목적: 센 값으로 이야기 만들기를 제안할지 정한다(`shouldSuggestStory`와 같은
 *       규칙).
 * 인자: lastIsMaterial — 마지막 말이 실제 감상인지
 *       materials — 실제 감상 수
 *       lastContinueAt — 마지막 더 이야기하기 때의 감상 수(없으면 -1)
 *       recommended — 제안 기준 수
 * 반환: 제안하면 true
 */
export function suggestFromCounts(lastIsMaterial: boolean, materials: number, lastContinueAt: number,
    recommended = RECOMMENDED_TURNS): boolean {
  return lastIsMaterial && materials >= recommended && (lastContinueAt < 0 || materials >= lastContinueAt + 2);
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: canQuote
 * 목적: 이번 답에서 사용자 말을 인용해도 되는지 판단한다. 가장 최근 실제 답만,
 *       바로 앞 개굴이 답이 인용하지 않았을 때만.
 * 인자: messages — 대화
 * 반환: 인용해도 되면 true
 */
export function canQuote(messages: ChatMessage[]): boolean {
  const last = messages[messages.length - 1];
  if (!last || !isMaterial(last) || needsGentle(messages)) return false;
  for (let i = messages.length - 2; i >= 0; i--) {
    if (messages[i].role !== 'assistant') continue;
    return !(messages[i].quote ?? '').trim();
  }
  return true;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: lastQuestion
 * 목적: 글의 마지막 질문 문장을 공백 없이 뽑는다.
 * 인자: text — 개굴이 답
 * 반환: 마지막 질문. 없으면 빈 문자열
 */
function lastQuestion(text: string): string {
  const matches = text.match(/[^.!?。？！]*[?？]/gu);
  return matches ? matches[matches.length - 1].replace(/\s+/gu, '') : '';
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: ReplyFormatError
 * 목적: AI 답이 정해진 형식에 맞지 않을 때 던지는 오류.
 */
export class ReplyFormatError extends Error {
  /**
   * 작성: 2026-11-30 19:06 · 박건준
   * 함수: constructor
   * 목적: 오류를 만든다.
   * 인자: reason — 틀린 이유(로그용, 사용자 글 없음)
   */
  constructor(reason: string) {
    super(`대화 답 형식 오류: ${reason}`);
    this.name = 'ReplyFormatError';
  }
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 클래스: ParsedReply
 * 목적: 검사를 마친 개굴이 답.
 */
export interface ParsedReply {
  kind: 'explain' | 'talk';
  content: string;
  quote: string;
  choices: Choice[];
  counterpoint: boolean;
  questionType: string;
  connection: string;
}

/**
 * 작성: 2026-11-30 21:50 · 박건준
 * 클래스: MemoryRef
 * 목적: 답 검사에 넘기는 기억(연결 근거 확인용). said는 사용자가 그때 한 말이다.
 */
export interface MemoryRef {
  id: string;
  said: string;
  bookTitle: string;
}

/**
 * 작성: 2026-11-30 20:37 · 박건준
 * 수정: 2026-12-01 14:23 · 박건준
 * 변수: INTERNAL_WORDS, SENSITIVE_SCENES
 * 목적: 답 검사용 패턴.
 *       - INTERNAL_WORDS: 프롬프트의 자료·규칙 이름이 답에 새어 나온 것
 *       - SENSITIVE_SCENES: 사용자가 먼저 말하지 않으면 개굴이가 꺼내지 않는
 *         장면(자해·자살·성폭력)
 * 근거: 미확인 — 07단계 실제 확인에서 "반대편 규칙에 따라", 묻지 않은 자해
 *       장면 선택지가 나왔다. 프롬프트 규칙만으로는 막히지 않아 코드로 막는다
 */
const INTERNAL_WORDS = /(readSegments|readState|summary|intro|ending|규칙에 따라|반대편 규칙|책 자료)/iu;
const SENSITIVE_SCENES = /(자해|자살|손목을?\s*(긋|그었|그은|그어)|목을?\s*매|투신|성폭행|성폭력|강간)/u;

/**
 * 작성: 2026-11-30 21:50 · 박건준
 * 함수: connectionChunk
 * 목적: 연결 질문의 근거를 검사한다. 모두 맞아야 통과한다.
 *       - memoryId가 이번에 받은 기억 중 하나
 *       - memoryQuote(2~60자)가 그 기억의 사용자 말(said) 안에 그대로 있다
 *       - 답에 memoryQuote와 그 기억의 책 제목이 들어 있다
 * 인자: text — 개굴이 답
 *       o — AI 응답 객체(memoryId, memoryQuote)
 *       memories — 이번에 받은 기억
 * 반환: 근거로 쓴 청크 id. 틀리면 `ReplyFormatError('연결 근거')`
 * 근거: 기획 — 최종기획서 4-1 "연결 근거 문장 생성, 근거가 약하면 폐기",
 *       08단계 결정 "기억 원문에 없는 내용이면 버린다"
 */
function connectionChunk(text: string, o: Record<string, unknown>, memories: MemoryRef[]): string {
  const bare = (s: string) => s.replace(/[\s.,!?…~'"“”‘’「」『』]/gu, '');
  const memory = memories.find((m) => m.id === o.memoryId);
  const quote = typeof o.memoryQuote === 'string' ? o.memoryQuote.trim() : '';
  if (!memory || [...quote].length < 2 || [...quote].length > 60 || !bare(memory.said).includes(bare(quote)) ||
      !bare(text).includes(bare(quote)) || !bare(text).includes(bare(memory.bookTitle))) {
    throw new ReplyFormatError('연결 근거');
  }
  return memory.id;
}

/**
 * 작성: 2026-11-30 20:37 · 박건준
 * 수정: 2026-11-30 21:56 · 박건준
 * 함수: echoes
 * 목적: 답에 사용자 말을 거의 그대로 되풀이한 부분이 있는지 본다.
 *       공백·문장부호를 빼고 다음 중 하나면 되풀이로 본다.
 *       - 답 전체가 사용자 말과 편집 거리 20% 이하
 *       - 문장 하나가 사용자 말과 편집 거리 20% 이하이고 끝맺음(마지막 두
 *         글자)까지 같다(사용자 목소리로 말함). "~했구나"처럼 받아 주는 문장은
 *         괜찮다
 *       - 12자 이상인 사용자 말이 답 안에 통째로 있다
 *       인용(2~28자)은 사용자 말 일부라 걸리지 않는다.
 * 인자: reply — 개굴이 답
 *       userText — 마지막 사용자 말
 * 반환: 되풀이면 true
 * 근거: 미확인 — 07단계 실제 확인에서 사용자 말을 그대로 답으로 돌려준 경우가
 *       있었다. 20%·12자는 그 사례(조사 하나 차이)를 잡도록 잡은 값. 끝맺음
 *       조건은 08단계 실제 확인에서 "~쓰였구나" 같은 받아 주기가 두 번 걸려
 *       턴이 실패해서 더했다
 */
function echoes(reply: string, userText: string): boolean {
  const bare = (s: string) => s.replace(/[\s.!?…~,'"“”‘’]/gu, '');
  const user = bare(userText);
  if (user.length < 6) return false;
  if (user.length >= 12 && bare(reply).includes(user)) return true;
  const limit = Math.max(2, Math.floor(user.length * 0.2));
  if (distance(bare(reply), user) <= limit) return true;
  const sentences = (reply.match(/[^.!?。？！]+[.!?。？！]*/gu) ?? []).map(bare);
  return sentences.some((part) => distance(part, user) <= limit && part.slice(-2) === user.slice(-2));
}

/**
 * 작성: 2026-12-01 18:52 · 박건준
 * 변수: REPEAT_RUN
 * 목적: 앞 두 답과 이만큼(공백·문장부호 뺀 글자) 이어서 같은 구절이 있으면
 *       되풀이로 본다.
 * 근거: 기획 — 11단계 결정 "앞 두 답과 같은 구절(8자 이상) 되풀이 검사".
 *       10단계 실제 확인에서 "몽환적이고 충격적인 그 장면"을 세 번 되풀이했다
 */
const REPEAT_RUN = 8;

/**
 * 작성: 2026-12-02 08:40 · 박건준
 * 변수: REPLY_LIMITS
 * 목적: 답 종류별 길이 상한(글자)과 검사 값.
 * 근거: 기획 — 12d 결정 "설명 차례 서버 상한 2,500자, 감상 차례 600자 이하,
 *       설명을 원했는데 talk로 300자 미만이면 다시 요청". explainRun은 미확인 —
 *       설명 답은 책 용어·인물 이름을 되풀이할 수밖에 없어 8자 대신 24자로 본다
 */
export const REPLY_LIMITS = {
  explain: 2500, // 설명 차례 상한
  talk: 600, // 감상 차례 상한
  shortExplain: 300, // 설명을 원했는데 이보다 짧은 talk면 다시 요청
  explainRun: 24, // 설명 답의 되풀이 검사 길이
};

/**
 * 작성: 2026-12-02 08:40 · 박건준
 * 함수: wantsExplanation
 * 목적: 사용자 말이 설명을 원하는지 본다(물음표·의문 어미·"설명·알려·뭐야·왜·
 *       자세히"). 짧은 감상 답을 다시 요청하는 데 쓴다.
 * 인자: text — 사용자 말
 *       asked — 진행 계획이 본 "물었는지"(`lastUserAsked`)
 */
export function wantsExplanation(text: string, asked: boolean): boolean {
  return asked || /[?？]|설명|알려|뭐야|무슨 뜻|의미가|왜 |자세히/u.test(text);
}

/**
 * 작성: 2026-12-01 18:52 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 함수: repeatsPhrase
 * 목적: 새 답이 바로 앞 두 개굴이 답의 구절을 다시 쓰는지 본다. 사용자가 한
 *       말에 있는 구절(인용·받아 주기)은 되풀이로 보지 않는다.
 * 인자: reply — 새 답
 *       previous — 바로 앞 개굴이 답(최대 둘)
 *       userTexts — 사용자 말
 *       run — 같은 구절로 볼 길이(기본 8, 설명 답은 `REPLY_LIMITS.explainRun`)
 * 반환: run자 넘게 이어서 같은 구절이 있으면 true
 */
export function repeatsPhrase(reply: string, previous: string[], userTexts: string[], run = REPEAT_RUN): boolean {
  const bare = (s: string) => [...s.replace(/[\s.,!?…~'"“”‘’「」『』()·:;\-]/gu, '')];
  const target = bare(reply).join('');
  const said = userTexts.map((t) => bare(t).join('')).join('|');
  for (const prev of previous) {
    const chars = bare(prev);
    for (let i = 0; i + run <= chars.length; i++) {
      const piece = chars.slice(i, i + run).join('');
      if (target.includes(piece) && !said.includes(piece)) return true;
    }
  }
  return false;
}

/**
 * 작성: 2026-11-30 20:37 · 박건준
 * 함수: distance
 * 목적: 두 글의 편집 거리(레벤슈타인)를 구한다. 답은 360자 이하라 그대로 센다.
 * 인자: a, b — 비교할 글
 * 반환: 편집 거리
 */
function distance(a: string, b: string): number {
  const x = [...a], y = [...b];
  let row = Array.from({ length: y.length + 1 }, (_, j) => j);
  for (let i = 1; i <= x.length; i++) {
    const next = [i];
    for (let j = 1; j <= y.length; j++) {
      next[j] = Math.min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (x[i - 1] === y[j - 1] ? 0 : 1));
    }
    row = next;
  }
  return row[y.length];
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-12-02 08:57 · 박건준
 * 함수: parseReply
 * 목적: AI 답(JSON)을 검사해 저장할 개굴이 답으로 만든다. 기존 앱의
 *       `parseConversationReply` 규칙을 옮겼다.
 *       - 답 종류(12d): explain(설명)은 2,500자 이하·물음표 두 개 이하·문단
 *         유지, talk(감상)는 1~5문장·600자 이하·물음표 하나 이하(입버릇은
 *         세지 않는다). 설명을 원했는데(`wantExplain`) 300자 미만 talk면
 *         다시 요청한다. 다시 요청한 답(`lenient`)은 talk 7문장·물음표 둘까지
 *         받는다(평가에서 두 번 다 5문장을 넘겨 턴이 실패한 일이 있었다)
 *         마크다운 없음, 직전 두 답의 질문 반복 없음, 직전 두 답의 구절(8자
 *         이상) 되풀이 없음, 사용자 말 그대로 되풀이 없음, 내부 말(자료·규칙
 *         이름) 없음
 *       - 자해·자살·성폭력 장면: 사용자가 먼저 말하지 않았으면 답·선택지에
 *         넣지 않는다
 *       - 반대편: 허락된 차례에만, 질문 하나와 함께, "반대로·다르게"가 있어야
 *       - 선택지: 30자 이하 두 개까지, 이야기 제안 차례가 아니면 두 개 필수.
 *         끝에 '잘 모르겠어'를 늘 붙인다
 *       - 인용: 2~28자이고 마지막 사용자 말과 답 안에 그대로 있을 때만
 *       - 질문 유형: 허락된 목록 안의 값만(아니면 none)
 *       - 반대편 답의 선택지는 `COUNTERPOINT_CHOICES`로 바꾼다
 *       - 연결 질문: 근거 문장이 받은 기억의 사용자 말에서 그대로 따온 것이고
 *         책 제목이 답에 있어야 한다(`connectionChunk`). 기억을 받지 않았는데
 *         "지난번 …했잖아"라고 하면 다시 요청한다
 * 인자: raw — AI 응답 글
 *       messages — 대화(마지막이 방금 사용자 말)
 *       options — 반대편 허락, 이야기 제안, 허락된 질문 유형
 * 반환: 검사를 마친 답. 틀리면 `ReplyFormatError`
 * 근거: 기획 — 최종기획서 4-2 "질문·선택지·개굴이의 해석은 사용자 생각으로
 *       쓰지 않음". 문장 수 한도(앱은 3, 서버는 4)는 미확인 — 07단계 실제
 *       확인에서 3문장 한도로 턴이 실패해서 하나 늘렸다. 프롬프트는 2~3문장을
 *       그대로 권한다
 */
export function parseReply(raw: string, messages: ChatMessage[],
    options: { allowCounterpoint: boolean; suggestStory: boolean; allowedTypes: string[]; memories?: MemoryRef[];
      wantExplain?: boolean; lenient?: boolean }): ParsedReply {
  if (raw.length > 30000) throw new ReplyFormatError('너무 김');
  let decoded: unknown;
  try {
    decoded = JSON.parse(raw);
  } catch {
    throw new ReplyFormatError('JSON 아님');
  }
  if (typeof decoded !== 'object' || decoded === null) throw new ReplyFormatError('객체 아님');
  const o = decoded as Record<string, unknown>;
  const reply = o.reply, rawQuote = o.quote ?? '', choices = o.choices ?? [];
  const perspective = o.perspective ?? 'normal';
  const kind = o.kind === 'explain' ? 'explain' : 'talk';
  const max = kind === 'explain' ? REPLY_LIMITS.explain : REPLY_LIMITS.talk;
  if (typeof reply !== 'string' || !reply.trim() || [...reply].length > max) throw new ReplyFormatError('reply');
  if (typeof rawQuote !== 'string' || rawQuote.length > 100) throw new ReplyFormatError('quote');
  if (!Array.isArray(choices) || choices.length > 3) throw new ReplyFormatError('choices');
  if (perspective !== 'normal' && perspective !== 'opposite') throw new ReplyFormatError('perspective');
  // 문단(빈 줄)과 목록 줄바꿈은 남기고 줄 안의 공백만 하나로 줄인다
  const text = reply.split('\n').map((line) => line.replace(/[ \t]+/gu, ' ').trim()).join('\n')
    .replace(/\n{3,}/gu, '\n\n').trim();
  const questions = (text.match(/[?？]/gu) ?? []).length;
  // 입버릇("정리하면 이거야." 등)은 문장으로 세지 않는다
  const body = Object.values(CATCHPHRASES).flat().reduce((acc, phrase) => acc.split(phrase).join(' '), text);
  const sentences = (body.match(/[^.!?。？！\n]+[.!?。？！]*/gu) ?? []).filter((s) => /[가-힣a-zA-Z0-9]/u.test(s)).length;
  if (sentences < 1) throw new ReplyFormatError('문장 수');
  // 다시 요청한 답(lenient)은 감상 답이 조금 길어도(7문장·물음표 둘) 받는다
  const talkMax = options.lenient ? { questions: 2, sentences: 7 } : { questions: 1, sentences: 5 };
  if (kind === 'talk' && (questions > talkMax.questions || sentences > talkMax.sentences)) throw new ReplyFormatError('문장 수');
  if (kind === 'explain' && questions > 2) throw new ReplyFormatError('문장 수');
  // 사용자가 설명을 원했는데 짧은 감상 답으로 넘기면 다시 요청한다
  if (options.wantExplain && kind === 'talk' && [...text].length < REPLY_LIMITS.shortExplain) {
    throw new ReplyFormatError('설명 부족');
  }
  if (perspective === 'opposite' && (!options.allowCounterpoint || questions !== 1)) {
    throw new ReplyFormatError('반대편 차례 아님');
  }
  if (perspective === 'opposite' && !/(반대로|다르게)/u.test(text)) throw new ReplyFormatError('반대편 말머리');
  if (INTERNAL_WORDS.test(text)) throw new ReplyFormatError('내부 말');
  // 자해·자살·성폭력 장면은 사용자가 먼저 말했을 때만(답과 선택지 모두)
  const choiceText = Array.isArray(choices) ? choices.filter((c) => typeof c === 'string').join(' ') : '';
  if (SENSITIVE_SCENES.test(`${text} ${choiceText}`) &&
      !messages.some((m) => m.role === 'user' && SENSITIVE_SCENES.test(m.content))) {
    throw new ReplyFormatError('민감한 장면');
  }
  if (text.includes('```') || text.includes('**')) throw new ReplyFormatError('마크다운');
  // 사용자 말을 (거의) 그대로 되풀이한 문장이 있으면 다시 요청한다
  const lastUser = [...messages].reverse().find((m) => m.role === 'user');
  if (lastUser && isMaterial(lastUser) && echoes(text, lastUser.content)) throw new ReplyFormatError('따라 말하기');
  const question = lastQuestion(text);
  if (question && messages.filter((m) => m.role === 'assistant').slice(-2)
    .some((m) => lastQuestion(m.content) === question)) {
    throw new ReplyFormatError('질문 반복');
  }
  // 바로 앞 두 답의 구절(8자 이상)을 다시 쓰면 다시 요청한다(사용자 말 안의 구절은 괜찮다)
  if (repeatsPhrase(text, messages.filter((m) => m.role === 'assistant' && m.kind !== 'opening').slice(-2)
    .map((m) => m.content ?? ''), messages.filter((m) => m.role === 'user').map((m) => m.content),
    kind === 'explain' ? REPLY_LIMITS.explainRun : undefined)) {
    throw new ReplyFormatError('되풀이');
  }
  const clean: Choice[] = [];
  for (const choice of choices) {
    if (typeof choice !== 'string' || !choice.trim() || choice.includes('\n') || [...choice.trim()].length > 30) {
      throw new ReplyFormatError('선택지 형식');
    }
    const label = choice.trim();
    if (clean.some((c) => c.value === label) || isUncertain(label)) continue;
    clean.push({ label, value: label, kind: label === '직접 이야기할게' ? 'compose' : 'answer' });
  }
  // 연결 질문은 선택지 하나면 된다(둘째 자리에 "그건 좀 달라"를 붙인다)
  const needed = o.questionType === 'connection' && (options.memories ?? []).length > 0 ? 1 : 2;
  if (!options.suggestStory && clean.length < needed) throw new ReplyFormatError('선택지 부족');
  const quote = rawQuote.trim();
  const last = messages[messages.length - 1];
  const actualQuote = canQuote(messages) && [...quote].length >= 2 && [...quote].length <= 28 &&
    last.content.includes(quote) && text.includes(quote) ? quote : '';
  const type = typeof o.questionType === 'string' && options.allowedTypes.includes(o.questionType) ? o.questionType : 'none';
  const counterpoint = options.allowCounterpoint && perspective === 'opposite';
  const connection = type === 'connection' ? connectionChunk(text, o, options.memories ?? []) : '';
  // 받은 기억 없이 "지난번 …했잖아"처럼 지난 기록을 지어내면 다시 요청한다
  if (!connection && /지난번.{0,60}(했잖아|말했잖아|그랬잖아|했었잖아)/u.test(text)) throw new ReplyFormatError('연결 근거');
  // 반대편 개굴이의 선택지는 생각 변화를 강요하지 않는 두 개로 정해 둔다.
  // 연결 질문은 둘째 선택지 자리에 "그건 좀 달라"를 둔다
  const picked: Choice[] = counterpoint ? COUNTERPOINT_CHOICES
    : connection ? [...clean.slice(0, 1), { label: CONNECTION_DENY, value: CONNECTION_DENY, kind: 'answer' }]
    : clean.slice(0, 2);
  return {
    kind,
    content: text,
    quote: actualQuote,
    choices: [...picked, { label: '잘 모르겠어', value: '잘 모르겠어', kind: 'unsure' }],
    counterpoint,
    questionType: type,
    connection,
  };
}
