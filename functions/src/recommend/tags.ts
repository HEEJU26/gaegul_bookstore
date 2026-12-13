/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 목적: 추천 책 태그(그 책의 주제·분위기 낱말 0~3개, 15c). 취향 저격 대표
 *       카드의 "#희망 #성장"처럼 보인다(피그마 캡처 21).
 *       - AI 제안 책: AI가 쓴 tags를 정리한다
 *       - dossier 보완·같은 작가 책: 그 책 dossier의 themes 앞쪽
 *       - 다 읽기 전 책에도 보이므로 주제어만 둔다. 인물 이름(기준 책·추천 책
 *         dossier의 characters)과 같은 태그는 버린다
 *       태그 때문에 AI를 다시 부르지 않는다(틀린 태그는 버린다).
 * 근거: 기획 — 15c "취향 저격 대표 카드 태그를 책 주제로"
 */

/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 변수: TAG_LIMITS
 * 목적: 태그 하나의 최대 글자 수(공백 포함), 최대 낱말 수, 책 하나의 최대
 *       태그 수.
 * 근거: 기획 — 15c "각 8자 이하, 최대 3, 한 단어 또는 두 단어"
 */
export const TAG_LIMITS = { chars: 8, words: 2, max: 3 };

/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 함수: tagKey
 * 목적: 같은 태그·이름인지 비교할 열쇠(공백 빼고 소문자).
 * 인자: text — 글
 */
const tagKey = (text: string): string => text.replace(/\s+/gu, '').toLowerCase();

/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 변수: KOREAN_SURNAMES
 * 목적: 흔한 한국 성(한 글자). 세 글자 한국 이름(예: 선윤재)은 성을 뺀
 *       이름(윤재)으로도 불리므로 그 부분도 거른다.
 * 근거: 미확인 — 흔한 성 위주로 고른 목록. 빠진 성은 이름 전체로만 거른다
 */
const KOREAN_SURNAMES = new Set([...'김이박최정강조윤장임한오서신권황안송류유전홍고문양손배백허남심노하곽성차주우구민진나지엄채원천방공현함변염여추도소석선설마길연위표명기반왕금옥육인맹제모탁국어은편용예봉경']);

/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 함수: nameKeys
 * 목적: 인물 이름에서 거를 열쇠를 만든다. 이름 전체와 띄어 쓴 각 부분(두
 *       글자 이상)을 쓴다(예: "에밀 싱클레어" → 에밀싱클레어·에밀·싱클레어).
 *       흔한 성으로 시작하는 세 글자 한국 이름은 성을 뺀 두 글자도 쓴다
 *       (김영혜 → 김영혜·영혜).
 * 인자: names — 인물 이름
 */
export function nameKeys(names: string[]): string[] {
  const keys = new Set<string>();
  for (const name of names) {
    if (typeof name !== 'string') continue;
    for (const part of [name, ...name.split(/[\s·,]+/u)]) {
      const key = tagKey(part);
      const chars = [...key];
      if (chars.length >= 2) keys.add(key);
      if (chars.length === 3 && /^\p{Script=Hangul}+$/u.test(key) && KOREAN_SURNAMES.has(chars[0])) {
        keys.add(chars.slice(1).join(''));
      }
    }
  }
  return [...keys];
}

/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 함수: cleanTags
 * 목적: 태그 후보를 정리한다. 앞의 #과 겹친 공백을 지우고, 글자·숫자·
 *       공백이 아닌 문장부호가 있거나 8자를 넘거나 세 낱말 이상이거나 앞
 *       태그와 같거나 인물 이름이 들어 있으면 버린다. 앞에서부터 최대 max개.
 * 인자: raw — 후보(글 목록이 아니면 빈 목록)
 *       names — 거를 인물 이름(dossier characters의 name)
 *       max — 최대 개수. AI 출력을 처음 읽을 때는 넉넉히 두고 인물 이름을
 *       거른 뒤 3개로 자른다
 * 반환: 정리한 태그(# 없이)
 */
export function cleanTags(raw: unknown, names: string[] = [], max = TAG_LIMITS.max): string[] {
  if (!Array.isArray(raw)) return [];
  const banned = nameKeys(names);
  const out: string[] = [];
  const seen = new Set<string>();
  for (const item of raw) {
    if (typeof item !== 'string') continue;
    const tag = item.trim().replace(/^#+/u, '').trim().replace(/\s+/gu, ' ');
    if (!tag || /[^\p{L}\p{N} ]/u.test(tag)) continue;
    if ([...tag].length > TAG_LIMITS.chars || tag.split(' ').length > TAG_LIMITS.words) continue;
    const key = tagKey(tag);
    if (seen.has(key) || banned.some((name) => key.includes(name))) continue;
    seen.add(key);
    out.push(tag);
    if (out.length >= max) break;
  }
  return out;
}
