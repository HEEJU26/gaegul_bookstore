/**
 * 작성: 2026-11-30 21:41 · 박건준
 * 목적: 개인 기억 검색의 조정값(가중치·임계값)을 한곳에 둔다. 값은 평가 세트
 *       (`test/fixtures/memory_eval/`, `scripts/eval_memory.ts`)로 정한다.
 * 근거: 기획 — 08단계 결정 "가중치·임계값은 rank_config.ts 한곳에 두고, 평가
 *       세트로 정한다"
 */

/**
 * 작성: 2026-11-30 21:41 · 박건준
 * 클래스: RankConfig
 * 목적: 검색·리랭킹 설정 모양.
 *       - sameBookK·otherBookK: 같은 책·다른 책 후보 수(각 10)
 *       - otherFetch: 다른 책 후보를 고르려고 책 구분 없이 가져오는 수(같은 책
 *         청크를 빼고 otherBookK개를 남긴다)
 *       - topK: 대화에 넣는 최대 개수
 *       - weights: 점수 = similarity×유사도 + recency×최근성 + sameBook×같은 책
 *       - recencyHalfLifeDays: 최근성이 절반이 되는 날 수
 *       - mmrLambda: MMR에서 점수 비중(1이면 중복을 보지 않는다)
 *       - minSimilarity·minSimilarityOther: 같은 책·다른 책 청크가 넘어야 하는
 *         코사인 유사도
 *       - spoilerMarginPercent: 같은 책을 다 읽지 않았을 때, 지금 위치보다 이만큼
 *         넘게 뒤에서 남긴 기록은 거른다
 */
export interface RankConfig {
  sameBookK: number;
  otherBookK: number;
  otherFetch: number;
  topK: number;
  weights: { similarity: number; recency: number; sameBook: number };
  recencyHalfLifeDays: number;
  mmrLambda: number;
  minSimilarity: number;
  minSimilarityOther: number;
  spoilerMarginPercent: number;
}

/**
 * 작성: 2026-11-30 21:41 · 박건준
 * 변수: RANK_CONFIG
 * 목적: 지금 쓰는 조정값.
 * 근거: 미확인 — 처음 값(평가 세트 조정 전). 조정 결과는 08 보고서 3장
 */
export const RANK_CONFIG: RankConfig = {
  sameBookK: 10,
  otherBookK: 10,
  otherFetch: 30,
  topK: 3,
  weights: { similarity: 1, recency: 0.1, sameBook: 0.05 },
  recencyHalfLifeDays: 30,
  mmrLambda: 0.7,
  minSimilarity: 0.65,
  minSimilarityOther: 0.65,
  spoilerMarginPercent: 5,
};
