/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 클래스: RecommendConfig
 * 목적: 책 추천 조정값. 바꾸면 `scripts/try_recommend.ts`로 다시 확인한다.
 *       - aiMin·aiMax: AI에 받는 추천 권수
 *       - minResults: 이보다 적으면 AI를 한 번 더 부른다
 *       - maxResults: 돌려주는 최대 권수(AI + dossier 보완)
 *       - kakaoTimeoutMs: 카카오 검증 한 건의 시간 제한
 *       - knnMax: dossier 벡터 검색으로 붙이는 최대 권수
 *       - knnFetch: 벡터 검색으로 가져오는 후보 수(거르기 전)
 *       - knnMinSimilarity: 붙일 dossier의 최소 코사인 유사도
 *       - seenDays: 이 기간 안에 추천했던 책은 `seenBefore`로 표시
 *       - authorPages·authorMax: 같은 작가 탭의 카카오 검색 쪽 수와 최대 권수
 *       - signupBooks: 가입 추천 권수. 이보다 적으면 AI를 한 번 더 부른다
 */
export interface RecommendConfig {
  aiMin: number;
  aiMax: number;
  minResults: number;
  maxResults: number;
  kakaoTimeoutMs: number;
  knnMax: number;
  knnFetch: number;
  knnMinSimilarity: number;
  seenDays: number;
  authorPages: number;
  authorMax: number;
  signupBooks: number;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-08 23:10 · 박건준
 * 변수: RECOMMEND_CONFIG
 * 목적: 지금 쓰는 조정값.
 * 근거: 기획 — 11단계 결정 "AI 5~8권, 3권 미만이면 한 번 더, 카카오 최대
 *       8건·각 8초, dossier 보완 최대 2권, 최근 30일 재노출 표시".
 *       미확인 — knnMinSimilarity 0.8은 dossier가 아직 적어 보수적으로 둔 값
 *       (06의 dossier 임베딩은 요약+주제+분위기 한 덩어리).
 *       기획 — 피그마 수정안 D4 "가입 추천 대표 1권 + 선반 3권 = 4권"
 */
export const RECOMMEND_CONFIG: RecommendConfig = {
  aiMin: 5,
  aiMax: 8,
  minResults: 3,
  maxResults: 10,
  kakaoTimeoutMs: 8000,
  knnMax: 2,
  knnFetch: 10,
  knnMinSimilarity: 0.8,
  seenDays: 30,
  authorPages: 3,
  authorMax: 8,
  signupBooks: 4,
};
