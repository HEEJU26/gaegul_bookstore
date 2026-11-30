/**
 * 작성: 2026-11-29 16:57 · 박건준
 * 변수: REGION, MAX_INSTANCES
 * 목적: 모든 함수의 기본 리전과 인스턴스 상한. 함수마다 더 낮출 수 있다.
 * 근거: 기획 — 05단계 결정 "리전 asia-northeast3, maxInstances 10"
 */
export const REGION = 'asia-northeast3'; // 서울
export const MAX_INSTANCES = 10; // 함수 하나의 동시 인스턴스 상한

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 변수: RATE_LIMITS
 * 목적: 계정별 1분 창 호출 상한. 함수 정의(`guardedCall`의 `rateLimit`)는
 *       여기 값만 쓴다.
 *       - ai: AI를 부르는 함수 기본값(07·11단계에서 쓴다)
 *       - kakaoSearch: 추천 검증이 한 번에 책 5~8권을 조회해 더 넉넉하다
 * 근거: 기획 — 05단계 결정 "AI 함수 20회, kakaoSearch 60회"
 */
export const RATE_LIMITS = {
  ai: 20,
  kakaoSearch: 60,
} as const;

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 변수: RATE_WINDOW_MS, GUARD_CACHE_MS, REQUEST_TTL_MS, PENDING_STALE_MS,
 *       DEFAULT_DAILY_CALL_LIMIT, KAKAO_TIMEOUT_MS
 * 목적: 안전장치 시간·수량 값.
 * 근거: 기획 — 05단계 결정(1분 창, kill switch 30초 캐시, 결과 보관 24시간,
 *       일일 5000회, 카카오 10초). 미확인 — 처리 중 표시를 버리는 10분은
 *       함수가 죽었을 때 같은 요청이 영원히 막히지 않게 둔 값
 */
export const RATE_WINDOW_MS = 60_000; // 호출 제한 창
export const GUARD_CACHE_MS = 30_000; // system/guard 메모리 캐시
export const REQUEST_TTL_MS = 24 * 60 * 60_000; // 중복 요청 결과 보관
export const PENDING_STALE_MS = 10 * 60_000; // 이보다 오래된 처리 중 표시는 무시
export const DEFAULT_DAILY_CALL_LIMIT = 5000; // 하루 전체 호출 임계치 기본값
export const KAKAO_TIMEOUT_MS = 10_000; // 카카오 응답 대기

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 변수: DOSSIER_DAILY_PER_USER, DOSSIER_MAX_INSTANCES, DOSSIER_RETRY_AFTER_MS,
 *       DOSSIER_PENDING_STALE_MS, NL_TIMEOUT_MS, AI_TIMEOUT_MS,
 *       EMBEDDING_DIMENSIONS
 * 목적: 책 정보(dossier) 생성 값.
 * 근거: 기획 — 06단계 결정(사용자별 하루 30권, 인스턴스 5, 실패·미룸은
 *       1시간 뒤 다시, 처리 중 10분, 국립중앙도서관 8초, 임베딩 1536차원).
 *       미확인 — AI 응답 대기 90초는 검색 grounding이 느릴 때를 보고 둔 값
 */
export const DOSSIER_DAILY_PER_USER = 30; // 사용자별 하루 새 dossier 생성 한도
export const DOSSIER_MAX_INSTANCES = 5; // createDossier 동시 인스턴스
export const DOSSIER_RETRY_AFTER_MS = 60 * 60_000; // failed·deferred를 다시 만들 수 있는 시간
export const DOSSIER_PENDING_STALE_MS = 10 * 60_000; // 이보다 오래된 pending은 새로 시작
export const NL_TIMEOUT_MS = 8_000; // 국립중앙도서관 서지정보 응답 대기
export const AI_TIMEOUT_MS = 90_000; // Gemini 호출 하나의 응답 대기
export const EMBEDDING_DIMENSIONS = 1536; // dossier 임베딩 차원
