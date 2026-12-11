/**
 * 작성: 2026-12-09 19:10 · 박건준
 * 목적: 연구 보관용 가명처리. 대화 글에서 사람을 알아볼 수 있는 표시를 정해진
 *       표시로 바꾼다. Firestore·AI를 쓰지 않는 순수 함수만 둔다.
 *       - 닉네임(·표시 이름) → "사용자"
 *       - 이메일 → [이메일], 전화번호 → [전화번호], 주민등록번호 → [주민번호],
 *         주소(도로명·지번·동호수) → [주소], 인터넷 주소 → [링크]
 *       - 사람 이름은 추측하지 않는다(한계. 책 인물 이름과 구별할 수 없다)
 *       - 주민등록번호는 하이픈이 있는 꼴만 본다(13자리 숫자는 ISBN과 겹친다)
 * 근거: 기획 — 최종기획서 5장 데이터 자산 "자동 가명처리(이름·연락처·주소·
 *       이메일)", 14단계 지시 "가명처리 규칙"
 */

/**
 * 작성: 2026-12-09 19:10 · 박건준
 * 변수: PSEUDONYM_VERSION
 * 목적: 가명처리 규칙 판. 규칙을 바꾸면 올린다(보관 문서에 함께 남긴다).
 */
export const PSEUDONYM_VERSION = 1;

/**
 * 작성: 2026-12-09 19:10 · 박건준
 * 변수: NOT_ADDRESS_UNIT
 * 목적: 숫자 뒤에 이 단위가 오면 주소가 아니다("집으로 2시간", "앞으로
 *       3년"). 도로명·지번 끝에 붙여 쓴다.
 */
const NOT_ADDRESS_UNIT = String.raw`(?!\d|\s?(?:시간|시|분|초|명|개|번째|번|년|월|일|살|세|권|장|쪽|페이지|층|킬로|km|미터|m\b|%|퍼센트|배|등|위|회|차|원|만|천|억|점|가지|마리|주|달))`;

/**
 * 작성: 2026-12-09 19:10 · 박건준
 * 변수: RULES
 * 목적: 바꿀 꼴과 표시. 순서대로 적용한다(링크·이메일을 먼저 바꿔 그 안의
 *       숫자가 전화번호로 잡히지 않게 한다).
 *       - 도로명: 앞의 시·도·구·군·읍·면 이름까지 함께 바꾼다
 *       - 지번: "○○동 12-3", "○○리 45번지"처럼 하이픈이나 "번지"가 있을 때만
 *       - 동호수: "1동 402호"
 */
const RULES: { pattern: RegExp; tag: string }[] = [
  { pattern: /(?:https?:\/\/|www\.)[^\s<>"'()[\]{}]+/giu, tag: '[링크]' },
  { pattern: /[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/gu, tag: '[이메일]' },
  { pattern: /(?<!\d)\d{6}\s?-\s?[1-8]\d{6}(?!\d)/gu, tag: '[주민번호]' },
  { pattern: /(?<![\d+])(?:\+82[-.\s]?1[016789]|01[016789])[-.\s]?\d{3,4}[-.\s]?\d{4}(?!\d)/gu, tag: '[전화번호]' },
  { pattern: /(?<!\d)0(?:2|[3-6][1-5]|70)[-.)\s]\s?\d{3,4}[-.\s]\d{4}(?!\d)/gu, tag: '[전화번호]' },
  {
    pattern: new RegExp(String.raw`(?:[가-힣]+(?:특별시|광역시|특별자치시|특별자치도|도|시|군|구|읍|면)\s)*` +
      String.raw`[가-힣]+\d*(?:로|길)(?:\s?\d+번?길)?\s?\d{1,5}(?:-\d{1,5})?` + NOT_ADDRESS_UNIT +
      String.raw`(?:\s?,?\s?\d{1,4}동)?(?:\s?\d{1,5}호)?`, 'gu'),
    tag: '[주소]',
  },
  {
    pattern: new RegExp(String.raw`[가-힣]+(?:동|리)\s?(?:\d{1,5}-\d{1,5}(?:번지)?|\d{1,5}번지)` + NOT_ADDRESS_UNIT, 'gu'),
    tag: '[주소]',
  },
  { pattern: /(?<!\d)\d{1,4}동\s?\d{1,5}호/gu, tag: '[주소]' },
];

/**
 * 작성: 2026-12-09 19:10 · 박건준
 * 함수: escapeRegExp
 * 목적: 글을 정규식 안에 그대로 넣을 수 있게 특수 문자를 막는다.
 * 인자: text — 글
 */
const escapeRegExp = (text: string): string => text.replace(/[.*+?^${}()|[\]\\]/gu, '\\$&');

/**
 * 작성: 2026-12-09 19:10 · 박건준
 * 함수: pseudonymize
 * 목적: 글 하나를 가명처리한다.
 *       - names(닉네임·표시 이름)는 두 글자 이상만 "사용자"로 바꾼다(한 글자는
 *         다른 낱말과 너무 자주 겹친다)
 *       - 도로명 꼴인데 낱말이 "으로"로 끝나면(조사) 주소로 보지 않는다
 * 인자: text — 원문
 *       names — 사용자를 부르는 이름들
 * 반환: 바꾼 글과 바꾼 개수
 */
export function pseudonymize(text: string, names: string[] = []): { text: string; replaced: number } {
  let out = text, replaced = 0;
  const usable = [...new Set(names.map((n) => n.trim()).filter((n) => [...n].length >= 2))]
    .sort((a, b) => b.length - a.length);
  for (const name of usable) {
    out = out.replace(new RegExp(escapeRegExp(name), 'gu'), () => { replaced++; return '사용자'; });
  }
  for (const rule of RULES) {
    out = out.replace(rule.pattern, (match) => {
      if (rule.tag === '[주소]' && /으로\s?\d/u.test(match)) return match;
      replaced++;
      return rule.tag;
    });
  }
  return { text: out, replaced };
}
