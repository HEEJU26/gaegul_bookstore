import { vertexClient } from '../ai/gemini';
import { invalidArgument } from '../core/errors';
import { guardedCall } from '../core/guarded_call';
import { RATE_LIMITS } from '../core/limits';
import { readRecommendModel } from '../core/params';
import { KAKAO_REST_API_KEY, searchKakao } from '../kakao/search';
import { RecipeChips, recommend as runRecommend, RecommendDeps, RecommendInput } from './service';

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: text
 * 목적: 글 입력을 검사한다(앞뒤 공백 제거, 길이 상한).
 * 인자: value — 받은 값
 *       max — 최대 글자 수
 *       name — 필드 이름(문구용)
 *       required — 비면 안 되면 true
 */
function text(value: unknown, max: number, name: string, required = false): string {
  if (value === undefined || value === null) {
    if (required) throw invalidArgument(`${name}을(를) 다시 골라 줘.`);
    return '';
  }
  if (typeof value !== 'string' || [...value.trim()].length > max || (required && !value.trim())) {
    throw invalidArgument(`${name}을(를) 다시 골라 줘.`);
  }
  return value.trim();
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: list
 * 목적: 글 목록 입력을 검사한다(개수·글자 수 상한, `/` 없는 id).
 * 인자: value — 받은 값
 *       maxItems — 최대 개수
 *       maxLen — 항목 최대 글자 수
 *       name — 필드 이름(문구용)
 */
function list(value: unknown, maxItems: number, maxLen: number, name: string): string[] {
  if (value === undefined || value === null) return [];
  if (!Array.isArray(value) || value.length > maxItems) throw invalidArgument(`${name}을(를) 다시 골라 줘.`);
  return value.map((v) => {
    const t = text(v, maxLen, name, true);
    if (t.includes('/')) throw invalidArgument(`${name}을(를) 다시 골라 줘.`);
    return t;
  });
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: validateRecommend
 * 목적: 추천 입력을 검사한다.
 *       - mode: taste·recipe·signup
 *       - signup: signup(emotions 9개·interests 12개까지, 둘 중 하나는 있어야)
 *       - taste: tab(sameAuthor·similar) + baseBookId(서재 책 문서 id) 또는
 *         base(제목 100자·저자 100자·ISBN)
 *       - recipe: chips(recentBookIds 3개, kinds·moods·reasons 각 3개,
 *         length 짧게·보통·길게)
 *       - excludeKeys: 60개까지
 * 인자: data — 요청 값
 * 반환: 검사를 마친 입력
 */
export function validateRecommend(data: Record<string, unknown>): RecommendInput {
  const mode = data.mode;
  if (mode !== 'taste' && mode !== 'recipe' && mode !== 'signup') throw invalidArgument('추천 방식이 이상해. 다시 열어 줘.');
  const excludeKeys = list(data.excludeKeys, 60, 40, '제외할 책');
  if (mode === 'signup') {
    const s = (typeof data.signup === 'object' && data.signup !== null ? data.signup : {}) as Record<string, unknown>;
    const signup = { emotions: list(s.emotions, 9, 20, '요즘 감정'), interests: list(s.interests, 12, 20, '관심 분야') };
    if (!signup.emotions.length && !signup.interests.length) throw invalidArgument('요즘 감정이나 관심 분야를 골라 줘.');
    return { mode, signup, excludeKeys };
  }
  if (mode === 'taste') {
    const tab = data.tab;
    if (tab !== 'sameAuthor' && tab !== 'similar') throw invalidArgument('추천 탭이 이상해. 다시 골라 줘.');
    const baseBookId = text(data.baseBookId, 200, '기준 책');
    if (baseBookId) {
      if (baseBookId.includes('/')) throw invalidArgument('기준 책을 다시 골라 줘.');
      return { mode, tab, baseBookId, excludeKeys };
    }
    const b = (typeof data.base === 'object' && data.base !== null ? data.base : {}) as Record<string, unknown>;
    const isbn = text(b.isbn, 13, '기준 책 ISBN');
    return { mode, tab, excludeKeys, base: { title: text(b.title, 100, '기준 책 제목', true),
      author: text(b.author, 100, '기준 책 저자'), isbn: /^\d{13}$/u.test(isbn) ? isbn : null } };
  }
  const c = (typeof data.chips === 'object' && data.chips !== null ? data.chips : {}) as Record<string, unknown>;
  const length = text(c.length, 4, '분량') || '보통';
  if (!['짧게', '보통', '길게'].includes(length)) throw invalidArgument('분량을 다시 골라 줘.');
  const chips: RecipeChips = { recentBookIds: list(c.recentBookIds, 3, 200, '최근 읽은 책'),
    kinds: list(c.kinds, 3, 20, '책 종류'), moods: list(c.moods, 3, 20, '분위기'), reasons: list(c.reasons, 3, 20, '읽고 싶은 이유'),
    length };
  if (!chips.kinds.length) throw invalidArgument('책 종류를 하나 이상 골라 줘.');
  return { mode, chips, excludeKeys };
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: recommendDeps
 * 목적: 실제 AI·카카오 검색·시계를 묶는다.
 */
function recommendDeps(): RecommendDeps {
  return { ai: vertexClient(), model: readRecommendModel(),
    search: (input) => searchKakao(input, KAKAO_REST_API_KEY.value()), now: () => Date.now() };
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: recommend
 * 목적: 책 추천(callable). `guardedCall`, 계정별 1분 20회(`RATE_LIMITS.ai`).
 *       중복 요청은 `guardedCall`의 결과 보관 대신 추천 이력(요청 id =
 *       이력 id)으로 처리한다(결과에 들어가는 카카오 표시 값을 저장하지
 *       않으려고). 시간 제한 120초.
 * 근거: 기획 — 11단계 결정 "recommend", 최종기획서 5장 "카카오 응답은
 *       저장하지 않는다"
 */
export const recommend = guardedCall('recommend',
  { rateLimit: RATE_LIMITS.ai, validate: validateRecommend, dedupe: false },
  (input, ctx) => runRecommend(ctx.uid, ctx.requestId, input, recommendDeps()),
  { secrets: [KAKAO_REST_API_KEY], timeoutSeconds: 120, memory: '512MiB' });
