import { Material } from './evidence';

/**
 * 작성: 2026-12-01 02:04 · 박건준
 * 목적: 이야기 카드 작성 원칙 검증(서버). AI 출력이 사용자가 실제로 한 말만
 *       쓰는지 본다.
 *       - 인용(하루 카드 quotes, 책 카드 처음의 나·지금의 나·달라진 생각)은 한
 *         사용자 말의 연속 부분 문자열이어야 한다(공백만 맞춰 비교). 하루 카드
 *         인용과 처음의 나·지금의 나는 한 말 전체를 문장부호나 조사만 틀리게
 *         옮겼으면 그 말의 원문으로 바꿔 저장한다(`locateQuote`)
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
 * 작성: 2026-12-01 02:37 · 박건준
 * 변수: PARTICLES
 * 목적: 인용을 바로잡을 때 서로 바뀌어도 되는 조사 글자. 뜻을 바꿀 수 있는
 *       "도·만"과 부정("안·못")은 넣지 않는다.
 */
const PARTICLES = new Set([...'은는이가을를와과의에']);

/**
 * 작성: 2026-12-01 02:37 · 박건준
 * 함수: particleSwaps
 * 목적: 두 글(공백·문장부호 뺀 것)이 같은 길이이고 다른 글자가 조사끼리
 *       바뀐 것뿐이면 바뀐 자리 수를, 아니면 -1을 돌려준다.
 * 인자: a·b — 비교할 글
 */
function particleSwaps(a: string, b: string): number {
  const x = [...a], y = [...b];
  if (x.length !== y.length) return -1;
  let swaps = 0;
  for (let i = 0; i < x.length; i++) {
    if (x[i] === y[i]) continue;
    if (!PARTICLES.has(x[i]) || !PARTICLES.has(y[i])) return -1;
    swaps++;
  }
  return swaps;
}

/**
 * 작성: 2026-12-01 02:37 · 박건준
 * 함수: locateQuote
 * 목적: 인용의 원문 위치를 찾는다. 이어진 원문이면 그대로 두고, 한 말
 *       전체를 문장부호나 조사만 다르게 옮겼으면(공백·문장부호 뺀 글자가
 *       같은 길이, 조사끼리 바뀐 자리 2곳 이하) 그 말의 원문으로 바꾼다.
 *       글자를 넣거나 뺀 것(부정 "안" 등)은 바로잡지 않는다.
 * 인자: quote — 인용
 *       materials — 사용자 말
 * 반환: 찾은 사용자 말과 저장할 원문. 없으면 null
 * 근거: 실제 확인(try_card) — 모델이 "데미안은"을 "데미안이"로 옮기는 식으로
 *       조사 하나를 바꿔 8번 중 3번 인용 검사에 걸렸다. 저장하는 글은 늘
 *       사용자 원문이라 원칙은 그대로다
 */
export function locateQuote(quote: string, materials: Material[]): { source: Material; text: string } | null {
  const exact = findSource(quote, materials);
  if (exact) return { source: exact, text: spaced(quote) };
  const q = bare(quote);
  const source = materials.find((m) => {
    const swaps = particleSwaps(q, bare(m.said));
    return swaps >= 0 && swaps <= 2;
  });
  return source ? { source, text: spaced(source.said) } : null;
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
 *       - quotes 1~3개, 각 2~120자, 사용자 말 원문 그대로(`locateQuote`)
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
    const found = locateQuote(q, materials);
    if (!found) throw new CardFormatError('quotes: 사용자 원문 아님');
    if ([...found.text].length > 120) throw new CardFormatError('quotes: 120자 넘음');
    return { text: found.text, sessionId: found.source.sessionId, order: found.source.order };
  });
  checkForbidden('oneLine', oneLine, forbidden, materials);
  checkForbidden('body', body, forbidden, materials);
  return { oneLine, body, comment, quotes: located };
}

/**
 * 작성: 2026-12-01 02:35 · 박건준
 * 함수: changeOrdered
 * 목적: 달라진 생각의 전·후 순서를 본다. 다른 말이면 앞의 말이 전, 같은
 *       말이면 그 말 안에서 전이 후보다 앞에 있고 겹치지 않아야 한다.
 * 인자: b·before — 전 원문이 있는 말과 전 원문
 *       a·after — 후 원문이 있는 말과 후 원문
 *       index — 말의 순서
 * 근거: 실제 확인(try_card) — "처음엔 무서웠는데 지금은 …라고 생각해"처럼 한
 *       말에서 바뀐 생각을 밝히면 같은 말에서 전·후를 고른다
 */
function changeOrdered(b: Material, before: string, a: Material, after: string,
  index: (m: Material) => number): boolean {
  if (b !== a) return index(b) < index(a);
  const said = spaced(b.said);
  const at = said.indexOf(before);
  return said.indexOf(after, at + before.length) >= 0;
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
 *       - firstSelf·nowSelf: 서로 다른 사용자 말의 원문(`locateQuote`), 처음이
 *         지금보다 앞
 *       - 섹션: scene·comment는 늘, character·ifMe·change는 감상 7개 이상일
 *         때만. 빈 섹션은 넣지 않는다(각 300자 이하)
 *       - change: before·after 둘 다 있거나 둘 다 없음, 사용자 말의 원문,
 *         before가 after보다 앞(한 말 안에서 "처음엔 …했는데 지금은 …"처럼
 *         밝힌 변화는 같은 말에서 before가 앞에 있고 겹치지 않으면 된다)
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
    const found = locateQuote(text(o, key, 160, true), materials);
    if (!found) throw new CardFormatError(`${key}: 사용자 원문 아님`);
    if ([...found.text].length > 160) throw new CardFormatError(`${key}: 160자 넘음`);
    const { source } = found;
    return { source, value: { text: found.text, sessionId: source.sessionId, order: source.order, date: source.date } };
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
      if (!changeOrdered(b, spaced(before), a, spaced(after), index)) {
        throw new CardFormatError('change: 처음 생각이 나중 생각보다 앞이어야 함');
      }
      sections.change = { before: spaced(before), after: spaced(after) };
    }
  }
  for (const [field, value] of [['title', title], ['summary', summary], ['body', body],
    ['scene', sections.scene], ['character', sections.character], ['ifMe', sections.ifMe]] as const) {
    if (typeof value === 'string') checkForbidden(field, value, forbidden, materials);
  }
  return { title, summary, body, firstSelf: first.value, nowSelf: now.value, sections };
}
