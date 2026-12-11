import { Material } from '../evidence';

/**
 * 작성: 2026-12-01 02:08 · 박건준
 * 목적: 이야기 카드 프롬프트와 출력 스키마. 앱의 이야기 초안 지시
 *       (`draftInstruction`·`draftOutputInstruction`)를 옮겨 하루 카드·책
 *       카드로 나눴다.
 *       - 책 정보는 제목·저자만 넣는다(카드는 사용자 말 정리라 책 내용을 쓰지
 *         않는다. 카카오 값은 제목·저자뿐)
 *       - 사용자 말은 JSON으로 넣어 지시와 구분한다
 * 근거: 기획 — 최종기획서 4-2 "이야기 카드", 09단계 결정 "프롬프트는
 *       functions/src/cards/prompts/에 둔다"
 */

/**
 * 작성: 2026-12-01 02:08 · 박건준
 * 수정: 2026-12-02 00:09 · 박건준
 * 변수: CARD_RULES
 * 목적: 하루·책 카드 공통 작성 원칙(앱 초안 지시를 옮김). 12b에서 "하지 않은
 *       말·평가를 사실처럼 덧붙이지 않는다(제목은 해석 허용)"를 더했다.
 * 근거: 기획 — 12b 결정 "카드 글 덧붙임"(09 검토 요청)
 */
const CARD_RULES = `너는 사용자의 독서 감상을 정리하는 편집자야. 지금은 대화가 아니라 이야기 카드를 쓰는 단계야.
- [사용자 말]의 said에 있는 감상만 사용자 시점의 1인칭 글로 자연스럽게 이어. 감상이 적으면 짧게 정리하고 분량을 억지로 늘리지 마.
- question은 개굴이가 물은 말이야. 맥락을 이해하는 데만 쓰고 사용자 생각처럼 쓰지 마.
- 개굴이의 해석·반대 의견·지난 기록 연결 질문, 사용자가 고르지 않은 선택지는 사용자 생각이 아니야.
- 사용자가 말하지 않은 감정, 경험, 책의 사건이나 교훈을 더하지 마. 책 줄거리를 설명하지 마.
- 사용자가 하지 않은 말·평가를 사실처럼 덧붙이지 마(예: 말하지 않은 "깊이 감동했다", "인생 책이 됐다"). 제목(oneLine·title)만 사용자 말을 묶은 해석까지 써도 돼.
- 질문에 대한 답 형식이 아니라 하나의 독립된 글로 써. 인사, 안내, 질문, 독자에게 말을 거는 문장, 마크다운은 넣지 마.
- 인용하라는 필드는 [사용자 말]의 said에서 이어진 원문을 글자 그대로 복사해. 고치거나 줄이지 마.
- 개굴이 한마디(comment)도 said에 있는 생각에만 반응해. question에 나온 개굴이의 해석이나 표현을 사용자가 그렇게 생각한 것처럼 칭찬하지 마.`;

/**
 * 작성: 2026-12-01 02:08 · 박건준
 * 수정: 2026-12-01 14:14 · 박건준
 * 함수: materialJson
 * 목적: 사용자 말 목록을 프롬프트용 JSON으로 만든다.
 * 인자: materials — 사용자 말
 *       withPlace — 날짜·마무리 대화 표시를 넣으면 true(책 카드)
 */
function materialJson(materials: Material[], withPlace: boolean): string {
  return JSON.stringify(materials.map((m) => ({ id: m.id, ...(withPlace ? { date: m.date,
    completion: m.mode === 'completion' } : {}),
  question: m.question, said: m.said })));
}

/**
 * 작성: 2026-12-01 02:08 · 박건준
 * 함수: dailyPrompt
 * 목적: 하루 카드(나의 이야기) 프롬프트를 만든다.
 * 인자: book — 책 제목·저자
 *       date — 한국 날짜
 *       materials — 그날 그 책의 사용자 말
 * 반환: 프롬프트
 */
export function dailyPrompt(book: { title: string; author: string }, date: string, materials: Material[]): string {
  return `${CARD_RULES}

오늘의 이야기 카드(하루 카드)를 JSON으로 써.
- oneLine: 오늘의 한 줄. 사용자 생각의 핵심을 사용자 목소리로 40자 안팎(최대 80자).
- body: 그 생각들을 이어 쓴 1~3문단 글(최대 1,200자). 문단은 줄바꿈으로 나눠.
- comment: 개굴이가 사용자의 구체적인 생각 하나에 반응하는 한 문장(45자 이내, 친근한 반말, 질문 금지, 매번 같은 칭찬 금지).
- quotes: 이 카드의 근거로 쓴 사용자 말을 said에서 그대로 복사한 원문 1~3개(각 120자 이내).

[책] ${JSON.stringify({ title: book.title, author: book.author })}
[날짜] ${date}
[사용자 말]
${materialJson(materials, false)}`;
}

/**
 * 작성: 2026-12-01 02:08 · 박건준
 * 변수: DAILY_SCHEMA
 * 목적: 하루 카드 출력 스키마.
 */
export const DAILY_SCHEMA = {
  type: 'object',
  properties: {
    oneLine: { type: 'string' }, body: { type: 'string' }, comment: { type: 'string' },
    quotes: { type: 'array', items: { type: 'string' } },
  },
  required: ['oneLine', 'body', 'comment', 'quotes'],
} as const;

/**
 * 작성: 2026-12-01 02:08 · 박건준
 * 수정: 2026-12-01 14:14 · 박건준
 * 함수: bookPrompt
 * 목적: 책 카드(다 읽은 이야기) 프롬프트를 만든다. 감상 7개 이상이면 확장
 *       섹션(인물에 대한 생각, 나라면, 달라진 생각)을 함께 쓴다.
 * 인자: book — 책 제목·저자
 *       materials — 그 책의 모든 사용자 말(날짜 순서)
 * 반환: 프롬프트
 */
export function bookPrompt(book: { title: string; author: string }, materials: Material[]): string {
  const extended = materials.length >= 7;
  return `${CARD_RULES}

이 책을 다 읽은 사용자의 책 카드("다 읽은 이야기")를 JSON으로 써. [사용자 말]은 날짜 순서이고 completion=true는 다 읽은 뒤 나눈 말이야.
- title: 이 책과 함께한 생각을 담은 제목(최대 60자).
- summary: 사용자 생각의 핵심 요약 1~2문장(최대 300자).
- body: 처음부터 끝까지 생각이 어떻게 이어졌는지 쓴 종합 글(2~4문단, 최대 2,000자).
- firstSelf: 처음의 나. 앞쪽 사용자 말 하나에서 그대로 복사한 원문(최대 160자).
- nowSelf: 지금의 나. firstSelf보다 뒤의 다른 사용자 말에서 그대로 복사한 원문(최대 160자).
- scene: 사용자가 인상 깊다고 말한 장면 정리(사용자가 장면을 말하지 않았으면 빈 문자열, 최대 300자).
- comment: 개굴이 한마디(45자 이내, 친근한 반말, 질문 금지).${extended ? `
- character: 사용자가 인물에 대해 한 생각 정리(말하지 않았으면 빈 문자열, 최대 300자).
- ifMe: 사용자가 "나라면" 하고 말한 생각 정리(말하지 않았으면 빈 문자열, 최대 300자).
- changeBefore·changeAfter: 같은 주제에서 사용자가 실제로 생각을 바꿨다고 표현한 경우에만, 처음 생각과 나중 생각을 사용자 말에서 그대로 복사(각 160자 이내). 서로 다른 말이면 처음 생각이 앞의 말이어야 하고, 한 말 안에서 "처음엔 …했는데 지금은 …"처럼 밝혔으면 그 말의 앞부분과 뒷부분을 겹치지 않게 나눠 복사해. 반대 의견에 동의하지 않았거나 변화가 분명하지 않으면 둘 다 빈 문자열. 다른 주제로 넘어간 것을 생각이 바뀐 것으로 보지 마.` : ''}

[책] ${JSON.stringify({ title: book.title, author: book.author })}
[사용자 말]
${materialJson(materials, true)}`;
}

/**
 * 작성: 2026-12-01 02:08 · 박건준
 * 함수: bookSchema
 * 목적: 책 카드 출력 스키마. 확장 섹션은 감상 7개 이상일 때만 둔다.
 * 인자: extended — 확장 섹션을 쓰면 true
 */
export function bookSchema(extended: boolean): object {
  const fields = ['title', 'summary', 'body', 'firstSelf', 'nowSelf', 'scene', 'comment',
    ...(extended ? ['character', 'ifMe', 'changeBefore', 'changeAfter'] : [])];
  return { type: 'object', properties: Object.fromEntries(fields.map((f) => [f, { type: 'string' }])), required: fields };
}
