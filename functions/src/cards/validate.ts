import { Material } from './evidence';

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 목적: 이야기 카드 작성 원칙 검증(서버). AI 출력이 사용자가 실제로 한 말만
 *       쓰는지 본다.
 *       - 인용(하루 카드 quotes, 책 카드 처음의 나·지금의 나·달라진 생각)은 한
 *         사용자 말의 연속 부분 문자열이어야 한다(공백만 맞춰 비교)
 *       - 글(한 줄·본문·섹션)에 개굴이 말이나 선택지 문구가 사용자 말에 없는
 *         채로 들어가면 안 된다(12자 이상 이어진 부분, 선택지는 통째로)
 *       - 글자 수 상한, 빈 섹션 없음
 *       틀리면 `CardFormatError`(이유)를 던진다. 부르는 쪽이 이유를 붙여 한 번
 *       다시 요청한다.
 * 근거: 기획 — 09단계 결정 "작성 원칙 검증(서버)", 최종기획서 4-2
 */

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 클래스: CardFormatError
 * 목적: 카드 출력 검증 실패. message는 이유(로그·다시 요청용, 카드 내용 없음).
 */
export class CardFormatError extends Error {
  /**
   * 작성: 2026-12-01 02:04 · 박건준
   * 함수: constructor
   * 목적: 오류를 만든다.
   * 인자: reason — 틀린 이유
   */
  constructor(reason: string) {
    super(reason);
    this.name = 'CardFormatError';
  }
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 변수: FORBIDDEN_RUN
 * 목적: 금지 출처 글이 이만큼(공백·문장부호 뺀 글자) 이어서 카드에 있으면
 *       베낀 것으로 본다.
 * 근거: 미확인 — 책 제목·인물 이름처럼 짧은 겹침은 허용하고 문장 조각은 잡도록
 *       정한 값
 */
const FORBIDDEN_RUN = 12;

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: bare
 * 목적: 비교용으로 공백·문장부호·따옴표를 뺀다.
 * 인자: text — 글
 */
export const bare = (text: string): string => text.replace(/[\s.,!?…~'"“”‘’「」『』()\-:;·]/gu, '');

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: spaced
 * 목적: 공백만 하나로 맞춘다(인용 원문 비교용).
 * 인자: text — 글
 */
const spaced = (text: string): string => text.replace(/\s+/gu, ' ').trim();

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: findSource
 * 목적: 인용이 어느 사용자 말의 연속 부분 문자열인지 찾는다.
 * 인자: quote — 인용
 *       materials — 사용자 말
 * 반환: 찾은 사용자 말. 없으면 null
 */
export function findSource(quote: string, materials: Material[]): Material | null {
  const q = spaced(quote);
  if ([...q].length < 2) return null;
  return materials.find((m) => spaced(m.said).includes(q)) ?? null;
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: checkForbidden
 * 목적: 글에 금지 출처(개굴이 말·선택지 문구)가 사용자 말에 없는 채로
 *       들어갔는지 본다.
 *       - 금지 글에서 12자씩 잘라 본 조각이 글에 있고 사용자 말에는 없으면 위반
 *       - 12자보다 짧은 선택지 문구(5자 이상)는 통째로 비교한다
 * 인자: field — 필드 이름(이유 문구용)
 *       text — 검사할 글
 *       forbidden — 금지 글
 *       materials — 사용자 말(여기 있는 조각은 허용)
 * 반환: 없음. 위반이면 `CardFormatError`
 */
export function checkForbidden(field: string, text: string, forbidden: string[], materials: Material[]): void {
  const target = bare(text);
  const allowed = materials.map((m) => bare(m.said)).join('|');
  for (const source of forbidden) {
    const f = bare(source);
    if (f.length < FORBIDDEN_RUN) {
      if (f.length >= 5 && target.includes(f) && !allowed.includes(f)) throw new CardFormatError(`${field}: 개굴이 말·선택지`);
      continue;
    }
    for (let i = 0; i + FORBIDDEN_RUN <= f.length; i++) {
      const piece = f.slice(i, i + FORBIDDEN_RUN);
      if (target.includes(piece) && !allowed.includes(piece)) throw new CardFormatError(`${field}: 개굴이 말·선택지`);
    }
  }
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: text
 * 목적: AI 출력 필드를 글로 읽고 길이를 검사한다.
 * 인자: o — AI 출력 객체
 *       key — 필드
 *       max — 최대 글자 수
 *       required — 비면 안 되면 true
 * 반환: 다듬은 글(없으면 빈 문자열)
 */
export function text(o: Record<string, unknown>, key: string, max: number, required = false): string {
  const value = typeof o[key] === 'string' ? (o[key] as string).trim() : '';
  if (required && !value) throw new CardFormatError(`${key}: 비었음`);
  if ([...value].length > max) throw new CardFormatError(`${key}: ${max}자 넘음`);
  return value;
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: decode
 * 목적: AI 응답을 JSON 객체로 읽는다.
 * 인자: raw — AI 응답 글
 * 반환: 객체. 아니면 `CardFormatError`
 */
export function decode(raw: string): Record<string, unknown> {
  try {
    const value = JSON.parse(raw) as unknown;
    if (typeof value === 'object' && value !== null && !Array.isArray(value)) return value as Record<string, unknown>;
  } catch {
    // 아래에서 오류로 바꾼다
  }
  throw new CardFormatError('JSON 아님');
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 클래스: DailyContent
 * 목적: 검증을 마친 하루 카드 내용.
 *       - quotes: 근거로 쓴 사용자 원문과 그 위치(세션·순서)
 */
export interface DailyContent {
  oneLine: string;
  body: string;
  comment: string;
  quotes: { text: string; sessionId: string; order: number }[];
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: validateDaily
 * 목적: 하루 카드 출력을 검증한다.
 *       - oneLine 1~80자, body 1~1,200자, comment 60자 이하·물음표 없음
 *       - quotes 1~3개, 각 2~120자, 사용자 말 원문 그대로
 *       - oneLine·body에 개굴이 말·선택지가 베껴 들어가지 않음
 * 인자: raw — AI 응답 글
 *       materials — 사용자 말
 *       forbidden — 금지 글
 * 반환: 하루 카드 내용
 */
export function validateDaily(raw: string, materials: Material[], forbidden: string[]): DailyContent {
  const o = decode(raw);
  const oneLine = text(o, 'oneLine', 80, true);
  const body = text(o, 'body', 1200, true);
  const comment = text(o, 'comment', 60);
  if (comment.includes('?')) throw new CardFormatError('comment: 질문');
  const quotes = Array.isArray(o.quotes) ? o.quotes.filter((q): q is string => typeof q === 'string' && !!q.trim()) : [];
  if (quotes.length < 1 || quotes.length > 3) throw new CardFormatError('quotes: 1~3개');
  const located = quotes.map((q) => {
    if ([...q.trim()].length > 120) throw new CardFormatError('quotes: 120자 넘음');
    const source = findSource(q, materials);
    if (!source) throw new CardFormatError('quotes: 사용자 원문 아님');
    return { text: spaced(q), sessionId: source.sessionId, order: source.order };
  });
  checkForbidden('oneLine', oneLine, forbidden, materials);
  checkForbidden('body', body, forbidden, materials);
  return { oneLine, body, comment, quotes: located };
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 클래스: BookContent
 * 목적: 검증을 마친 책 카드 내용(타임라인은 하루 카드 한 줄로 서버가 만든다).
 *       - sections: 실제로 언급한 섹션만(scene 인상 깊은 장면, comment 개굴이
 *         한마디, 감상 7개 이상이면 character 인물에 대한 생각, ifMe 나라면,
 *         change 달라진 생각 전·후 원문)
 */
export interface BookContent {
  title: string;
  summary: string;
  body: string;
  firstSelf: { text: string; sessionId: string; order: number; date: string };
  nowSelf: { text: string; sessionId: string; order: number; date: string };
  sections: Record<string, unknown>;
}

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 함수: validateBook
 * 목적: 책 카드 출력을 검증한다.
 *       - title 1~60자, summary 1~300자, body 1~2,000자
 *       - firstSelf·nowSelf: 서로 다른 사용자 말의 원문, 처음이 지금보다 앞
 *       - 섹션: scene·comment는 늘, character·ifMe·change는 감상 7개 이상일
 *         때만. 빈 섹션은 넣지 않는다(각 300자 이하)
 *       - change: before·after 둘 다 있거나 둘 다 없음, 서로 다른 말의 원문,
 *         before가 after보다 앞
 *       - 글에 개굴이 말·선택지가 베껴 들어가지 않음(comment는 개굴이 말이라
 *         제외)
 * 인자: raw — AI 응답 글
 *       materials — 사용자 말(시간 순)
 *       forbidden — 금지 글
 * 반환: 책 카드 내용
 */
export function validateBook(raw: string, materials: Material[], forbidden: string[]): BookContent {
  const o = decode(raw);
  const title = text(o, 'title', 60, true);
  const summary = text(o, 'summary', 300, true);
  const body = text(o, 'body', 2000, true);
  const index = (m: Material) => materials.indexOf(m);
  const quoteOf = (key: string) => {
    const value = text(o, key, 160, true);
    const source = findSource(value, materials);
    if (!source) throw new CardFormatError(`${key}: 사용자 원문 아님`);
    return { source, value: { text: spaced(value), sessionId: source.sessionId, order: source.order, date: source.date } };
  };
  const first = quoteOf('firstSelf');
  const now = quoteOf('nowSelf');
  if (index(first.source) >= index(now.source)) throw new CardFormatError('firstSelf: 지금의 나보다 앞의 말이어야 함');
  const extended = materials.length >= 7;
  const sections: Record<string, unknown> = {};
  for (const key of ['scene', 'comment', ...(extended ? ['character', 'ifMe'] : [])]) {
    const value = text(o, key, 300);
    if (value) sections[key] = value;
  }
  if (extended) {
    const before = text(o, 'changeBefore', 160);
    const after = text(o, 'changeAfter', 160);
    if (!!before !== !!after) throw new CardFormatError('change: 전·후 중 하나만 있음');
    if (before) {
      const b = findSource(before, materials), a = findSource(after, materials);
      if (!b || !a) throw new CardFormatError('change: 사용자 원문 아님');
      if (index(b) >= index(a)) throw new CardFormatError('change: 처음 생각이 나중 생각보다 앞이어야 함');
      sections.change = { before: spaced(before), after: spaced(after) };
    }
  }
  for (const [field, value] of [['title', title], ['summary', summary], ['body', body],
    ['scene', sections.scene], ['character', sections.character], ['ifMe', sections.ifMe]] as const) {
    if (typeof value === 'string') checkForbidden(field, value, forbidden, materials);
  }
  return { title, summary, body, firstSelf: first.value, nowSelf: now.value, sections };
}
