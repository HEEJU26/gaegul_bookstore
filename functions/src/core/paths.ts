/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 목적: 서버 전용 Firestore 경로. 앱은 이 경로를 읽지도 쓰지도 못한다
 *       (`firestore.rules`의 "그 밖 거부").
 *       - `system/guard`: kill switch(`killed`, `reason`, `killedAt`,
 *         `killedBy`)
 *       - `system/usage_{YYYYMMDD}`: 그날(한국 시간) 전체·함수별 호출 수
 *       - `rateLimits/{uid}`: 함수별 1분 창 시작 시각과 호출 수
 *       - `requests/{uid}_{requestId}`: 중복 요청 결과와 `expireAt`
 * 근거: 기획 — 05단계 결정 "서버 전용 데이터 경로"
 */

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 변수: GUARD_DOC
 * 목적: kill switch 문서 경로.
 */
export const GUARD_DOC = 'system/guard';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: usageDoc
 * 목적: 그날 사용량 문서 경로를 만든다.
 * 인자: dateKey — 한국 시간 날짜(`YYYYMMDD`)
 * 반환: `system/usage_{dateKey}`
 */
export const usageDoc = (dateKey: string): string => `system/usage_${dateKey}`;

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: rateLimitDoc
 * 목적: 계정의 호출 제한 문서 경로를 만든다.
 * 인자: uid — 사용자 id
 * 반환: `rateLimits/{uid}`
 */
export const rateLimitDoc = (uid: string): string => `rateLimits/${uid}`;

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: requestDoc
 * 목적: 중복 요청 결과 문서 경로를 만든다.
 * 인자: uid — 사용자 id
 *       requestId — 앱이 만든 요청 id(UUID)
 * 반환: `requests/{uid}_{requestId}`
 */
export const requestDoc = (uid: string, requestId: string): string => `requests/${uid}_${requestId}`;

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: kstDateKey
 * 목적: 시각을 한국 시간 날짜 문자열로 바꾼다.
 * 인자: ms — 기준 시각(밀리초)
 * 반환: `YYYYMMDD`
 * 식: 한국 시간 = UTC + 9시간
 */
export function kstDateKey(ms: number): string {
  const kst = new Date(ms + 9 * 60 * 60_000);
  const y = kst.getUTCFullYear();
  const m = String(kst.getUTCMonth() + 1).padStart(2, '0');
  const d = String(kst.getUTCDate()).padStart(2, '0');
  return `${y}${m}${d}`;
}

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 변수: RESEARCH_ARCHIVE
 * 목적: 연구 보관 모음(최상위, 서버 전용. 앱은 규칙으로 막힌다).
 */
export const RESEARCH_ARCHIVE = 'researchArchive';

/**
 * 작성: 2026-12-09 19:11 · 박건준
 * 함수: researchDoc
 * 목적: 연구 보관 문서 경로를 만든다.
 * 인자: id — 보관 문서 id(찾기 키·세션 id 해시)
 * 반환: `researchArchive/{id}`
 */
export const researchDoc = (id: string): string => `${RESEARCH_ARCHIVE}/${id}`;

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 변수: REPORTS
 * 목적: AI 답변 신고 모음(최상위, 서버 전용. 앱은 규칙으로 막힌다).
 */
export const REPORTS = 'reports';

/**
 * 작성: 2026-12-09 19:27 · 박건준
 * 함수: reportDoc
 * 목적: 신고 문서 경로를 만든다.
 * 인자: id — 신고 문서 id(찾기 키·세션·순서 해시)
 * 반환: `reports/{id}`
 */
export const reportDoc = (id: string): string => `${REPORTS}/${id}`;
