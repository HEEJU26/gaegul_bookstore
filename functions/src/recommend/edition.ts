/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 목적: 추천 판본 규칙. 앱의 `recommendation_edition_filter.dart`(기존 개발팀)
 *       규칙을 서버로 옮겼다.
 *       - 특별판·묶음 상품은 추천하지 않는다(제목으로만 판단). 13단계부터
 *         보통 판본이 없고 특별판만 있는 책은 특별판을 고른다(큰글자 →
 *         기념 → 그 밖 특별판 → 리커버). 묶음·오디오북·전자책·필사집·
 *         덧붙인 묶음·다른 나라 말 판은 그래도 뺀다
 *       - 판본 메모(개정판·양장본 등)만 다른 같은 작품은 같은 책으로 본다
 * 근거: 기획 — 11단계 결정 "판본 거르기를 서버로 옮긴다"
 */

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-09 12:05 · 박건준
 * 변수: SPECIAL_PHRASE, SPECIAL_EDITION, BUNDLE_EDITION, BRACKET_NOTE,
 *       ORDINARY_NOTE, EDITION_SUFFIX
 * 목적: 판본 정규식(앱 규칙에 12f 특별판 표시를 더했다).
 *       - SPECIAL_EDITION: 스페셜·한정·리커버·기념·사인본·큰글자 등.
 *         12f: 필사집·필사 노트(필사적 같은 낱말은 빼려고 뒤에 집·노트·북·
 *         에디션·판·본이 붙을 때만), "+클래식"·"+플러스" 같은 덧붙인 묶음
 *         표시, "벚꽃 에디션"처럼 낱말 + 에디션, 중문판·대만판 같은 다른
 *         나라 말 판
 *       - BUNDLE_EDITION: 세트·전집·합본·패키지
 *       - BRACKET_NOTE: 괄호 안 메모
 *       - ORDINARY_NOTE: 개정판·양장본·문고판 같은 보통 판본 메모
 *       - EDITION_SUFFIX: 제목 끝 판본 표시
 * 근거: 12e 실제 확인 — 가입 추천이 "꽃을 보듯 너를 본다 필사집",
 *       "어쩌면 별들이 너의 슬픔을 가져갈지도 몰라+클래식"을 판본으로 골랐다
 */
const SPECIAL_PHRASE = '스페셜\\s*에디션|특별\\s*(?:판|에디션)|한정\\s*(?:판|에디션)|'
  + '리커버(?:\\s*(?:판|에디션))?|리\\s*커버\\s*판|'
  + '(?:컬렉터스?|콜렉터스?)\\s*에디션|기념\\s*(?:판|에디션)|'
  + '(?:친필\\s*)?사인\\s*본|'
  + '큰\\s*글[자씨]\\s*(?:책|도서|판|본)|대활자\\s*(?:본|판|도서)|'
  + '필사\\s*(?:집|노트|북|에디션|판|본)(?![가-힣])|\\+\\s*(?:클래식|플러스)|'
  + '[가-힣A-Za-z0-9]+\\s*에디션|(?:중문|영문|일문|대만|중국어|영어|일본어)\\s*판|'
  + '(?<![A-Za-z])(?:special|limited|anniversary|collector(?:s[’\']?|[’\']s)?)'
  + '[\\s-]+edition(?![A-Za-z])|'
  + '(?<![A-Za-z])large[\\s-]+print(?![A-Za-z])';
const SPECIAL_EDITION = new RegExp(SPECIAL_PHRASE, 'iu');
const BUNDLE_EDITION = new RegExp(
  '(?:^|[\\s(\\[（【:：/·+\\-]|\\d)(?:박스\\s*)?세트'
  + '(?=\\s*(?:$|[)\\]）】+]|(?:전|총)?\\s*\\d+\\s*권|\\((?:전|총)?\\s*\\d+\\s*권))|'
  + '(?:^|[\\s(\\[（【:：/·+\\-]|\\d)(?:전집|합본(?:판|본)?|패키지)'
  + '(?=\\s*(?:$|[)\\]）】+]|(?:전|총)?\\s*\\d))|'
  + '(?<![A-Za-z])(?:box(?:ed)?\\s*set|gift\\s*set)(?![A-Za-z])', 'iu');
const BRACKET_NOTE = /\([^()]*\)|\[[^[\]]*\]|（[^（）]*）|【[^【】]*】/gu;
const ORDINARY_NOTE = new RegExp(
  '^(?:\\d+\\s*(?:년|주년)\\s*)?(?:최신\\s*)?'
  + '(?:개정\\s*증보판|개정판|증보판|양장본|양장|반양장|문고판|보급판|일반판|무선본|초판|재판)'
  + '(?:\\s*[,·/]\\s*(?:양장본|양장|무선본))?$', 'iu');
const EDITION_SUFFIX = new RegExp(
  '(?:\\s+|\\s*[-–—:：]\\s*)(?:\\d+\\s*주년\\s*)?(?:' + SPECIAL_PHRASE
  + '|개정\\s*증보판|개정판|증보판|양장본|문고판|보급판|일반판)\\s*$', 'iu');

/**
 * 작성: 2026-12-01 19:08 · 박건준
 * 변수: MEDIA_EDITION
 * 목적: 오디오북·전자책 판본 정규식(종이책 추천에서 뺀다).
 * 근거: 11단계 실제 확인 — 카카오가 "82년생 김지영(e오디오북)"을 돌려줘
 *       추천 판본으로 골랐다
 */
const MEDIA_EDITION = /e?오디오\s*북|전자\s*책|e\s*북|(?<![A-Za-z])(?:e-?book|audio\s*book)(?![A-Za-z])/iu;

/**
 * 작성: 2026-12-09 12:05 · 박건준
 * 변수: FOREIGN_TITLE
 * 목적: 다른 나라 말 판본(중국어·일본어 제목) 정규식. 한자가 세 자 이상
 *       이어지거나 가나가 있으면 뺀다(한자 두 자 이하 부제는 남긴다).
 * 근거: 12f 실제 확인 — 카카오가 "불편한편의점 2 不便的便利店：人生充電站"처럼
 *       판 표시 없는 중국어판을 돌려줘 추천 판본으로 골랐다
 */
const FOREIGN_TITLE = /[぀-ヿ]|[一-鿿]{3,}/u;

/**
 * 작성: 2026-12-09 19:35 · 박건준
 * 변수: NEVER_SPECIAL
 * 목적: 특별판 중에서도 고르지 않는 판(필사집·필사 노트, "+클래식" 같은
 *       덧붙인 묶음, 중문판 같은 다른 나라 말 판).
 * 근거: 기획 — 13단계 "특별판만 있는 책": 필사집·묶음·오디오북·전자책·다른
 *       나라 말 판은 계속 제외
 */
const NEVER_SPECIAL = /필사\s*(?:집|노트|북|에디션|판|본)(?![가-힣])|\+\s*(?:클래식|플러스)|(?:중문|영문|일문|대만|중국어|영어|일본어)\s*판/iu;

/**
 * 작성: 2026-12-09 19:35 · 박건준
 * 변수: LARGE_PRINT, ANNIVERSARY, RECOVER
 * 목적: 특별판 종류(큰글자·기념·리커버) 정규식.
 */
const LARGE_PRINT = /큰\s*글[자씨]|대활자|(?<![A-Za-z])large[\s-]+print(?![A-Za-z])/iu;
const ANNIVERSARY = /기념\s*(?:판|에디션)|\d+\s*주년|(?<![A-Za-z])anniversary(?![A-Za-z])/iu;
const RECOVER = /리\s*커버/u;

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: textKey
 * 목적: 비교용 열쇠(소문자, 공백·문장부호 제거). 앱 `readingKey`와 같다.
 * 인자: value — 글
 */
export const textKey = (value: string): string =>
  value.toLowerCase().replace(/[\s.,!?;:'"“”‘’「」『』()[\]{}<>《》〈〉·\-_/\\]/gu, '');

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: splitAuthors
 * 목적: "저자1, 저자2"를 나눈다(`,` `;` `、`). 앱 `readingAuthors`와 같다.
 * 인자: value — 저자 글
 * 반환: 중복과 빈 값을 뺀 저자 목록
 */
export const splitAuthors = (value: string): string[] =>
  [...new Set(value.split(/[,;、]/u).map((s) => s.trim()).filter(Boolean))];

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-09 12:05 · 박건준
 * 함수: isSpecialEdition
 * 목적: 추천에서 뺄 특별판·묶음 상품·오디오북·전자책·다른 나라 말 판인지
 *       제목으로 판단한다.
 * 인자: title — 제목
 */
export const isSpecialEdition = (title: string): boolean =>
  SPECIAL_EDITION.test(title) || BUNDLE_EDITION.test(title) || MEDIA_EDITION.test(title)
  || FOREIGN_TITLE.test(title);

/**
 * 작성: 2026-12-09 19:35 · 박건준
 * 함수: isExcludedEdition
 * 목적: 특별판만 있어도 고르지 않는 판인지 본다(묶음·오디오북·전자책·다른
 *       나라 말 판·필사집·덧붙인 묶음).
 * 인자: title — 제목
 */
export const isExcludedEdition = (title: string): boolean =>
  BUNDLE_EDITION.test(title) || MEDIA_EDITION.test(title) || FOREIGN_TITLE.test(title) || NEVER_SPECIAL.test(title);

/**
 * 작성: 2026-12-09 19:35 · 박건준
 * 클래스: SpecialEdition
 * 목적: 고를 수 있는 특별판의 순서(작을수록 먼저)와 표시 이름.
 */
export interface SpecialEdition {
  rank: number;
  label: string;
}

/**
 * 작성: 2026-12-09 19:35 · 박건준
 * 함수: specialEdition
 * 목적: 고를 수 있는 특별판인지 보고 순서·표시 이름을 정한다. 큰글자판(0) →
 *       기념판(1) → 그 밖 특별판(2, 스페셜·한정·○○ 에디션·사인본) →
 *       리커버판(3).
 * 인자: title — 제목
 * 반환: 특별판 값. 보통 판본이거나 빼는 판이면 null
 * 근거: 기획 — 13단계 "특별판만 있는 책: 큰글자 → 기념 → 리커버 순(리커버는
 *       마지막)"
 */
export function specialEdition(title: string): SpecialEdition | null {
  if (!SPECIAL_EDITION.test(title) || isExcludedEdition(title)) return null;
  if (LARGE_PRINT.test(title)) return { rank: 0, label: '큰글자판' };
  if (ANNIVERSARY.test(title)) return { rank: 1, label: '기념판' };
  if (RECOVER.test(title)) return { rank: 3, label: '리커버판' };
  return { rank: 2, label: '특별판' };
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: workTitleKey
 * 목적: 같은 작품인지 비교할 제목 열쇠. 판본 메모와 끝의 판본 표시만 지우고
 *       진짜 부제와 권 번호는 남긴다.
 * 인자: title — 제목
 */
export function workTitleKey(title: string): string {
  let base = title.replace(BRACKET_NOTE, (text) => {
    const note = text.slice(1, -1).trim();
    return SPECIAL_EDITION.test(note) || ORDINARY_NOTE.test(note) ? '' : text;
  });
  base = base.replace(EDITION_SUFFIX, '').trim();
  return textKey(base || title);
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 클래스: WorkRef
 * 목적: 같은 작품 비교에 쓰는 책 값(ISBN·제목·저자 글).
 */
export interface WorkRef {
  isbn?: string | null;
  title: string;
  author: string;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: sameWork
 * 목적: 두 책이 판본만 다른 같은 작품인지 판단한다. ISBN이 같거나, 제목
 *       열쇠가 같고 저자 목록이 같으면(한쪽 저자가 비면 제목만) 같은 작품이다.
 * 인자: a·b — 비교할 책
 */
export function sameWork(a: WorkRef, b: WorkRef): boolean {
  if (a.isbn && b.isbn && a.isbn === b.isbn) return true;
  const title = workTitleKey(a.title);
  if (!title || title !== workTitleKey(b.title)) return false;
  if (!a.author.trim() || !b.author.trim()) return true;
  const authors = (v: string) => splitAuthors(v).map(textKey).filter(Boolean).sort().join('|');
  return authors(a.author) === authors(b.author);
}
