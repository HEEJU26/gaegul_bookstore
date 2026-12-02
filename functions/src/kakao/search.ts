import { logger } from 'firebase-functions/v2';
import { defineSecret } from 'firebase-functions/params';
import { HttpsError } from 'firebase-functions/v2/https';
import { invalidArgument } from '../core/errors';
import { guardedCall } from '../core/guarded_call';
import { KAKAO_TIMEOUT_MS, RATE_LIMITS } from '../core/limits';

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 변수: KAKAO_REST_API_KEY
 * 목적: 카카오 REST API 키. Secret Manager에만 있고 앱·저장소에는 없다.
 */
export const KAKAO_REST_API_KEY = defineSecret('KAKAO_REST_API_KEY');

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 변수: TARGETS
 * 목적: 검색 대상으로 받는 값. 없으면 전체 검색이다.
 * 근거: 표준 — 카카오 책 검색 API `target`
 */
export const TARGETS = ['title', 'isbn', 'publisher', 'person'] as const;

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 클래스: KakaoSearchInput
 * 목적: 검사를 마친 검색 입력.
 */
export interface KakaoSearchInput {
  query: string;
  page: number;
  target?: (typeof TARGETS)[number];
}

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 수정: 2026-12-02 08:20 · 박건준
 * 클래스: KakaoBook
 * 목적: 앱에 돌려주는 책 한 권. 앱의 `ShelfBook.fromJson`이 읽는 필드만 둔다.
 */
export interface KakaoBook {
  title: string;
  authors: string[];
  publisher: string;
  isbn: string;
  thumbnail: string;
  contents: string;
  url: string;
  translators?: string[];
  datetime?: string;
}

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 클래스: KakaoSearchResult
 * 목적: 앱에 돌려주는 검색 결과. 카카오 응답 모양(`documents`, `meta`)을 따른다.
 */
export interface KakaoSearchResult {
  documents: KakaoBook[];
  meta: { is_end: boolean; total_count: number };
}

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: validateSearch
 * 목적: 검색 입력을 검사한다. 앱의 `KakaoBookApi.search`와 같은 규칙이다.
 *       - query: 앞뒤 공백을 지운 1~100자
 *       - page: 정수 1~50
 *       - target: 없음 또는 `TARGETS`의 값
 * 인자: data — 요청 값
 * 반환: 검사를 마친 입력. 틀리면 `invalid-argument`
 */
export function validateSearch(data: Record<string, unknown>): KakaoSearchInput {
  const query = typeof data.query === 'string' ? data.query.trim() : '';
  if (query.length === 0) throw invalidArgument('검색어를 써 줘.');
  if (query.length > 100) throw invalidArgument('검색어는 100자까지 쓸 수 있어.');
  const page = data.page ?? 1;
  if (typeof page !== 'number' || !Number.isInteger(page) || page < 1 || page > 50) {
    throw invalidArgument('검색 페이지 범위를 벗어났어.');
  }
  const target = data.target;
  if (target !== undefined && target !== null &&
      !(typeof target === 'string' && (TARGETS as readonly string[]).includes(target))) {
    throw invalidArgument('지원하지 않는 검색 방식이야.');
  }
  return { query, page, target: (target ?? undefined) as KakaoSearchInput['target'] };
}

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 수정: 2026-12-02 08:20 · 박건준
 * 함수: pickBook
 * 목적: 카카오 응답의 책 하나에서 앱이 쓰는 필드만 고른다. 문자열이 아닌 값은
 *       빈 문자열로 둔다.
 * 인자: raw — 카카오 `documents`의 항목
 * 반환: 고른 책
 */
export function pickBook(raw: unknown): KakaoBook {
  const item = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, unknown>;
  const text = (key: string) => (typeof item[key] === 'string' ? (item[key] as string) : '');
  return {
    title: text('title'),
    authors: Array.isArray(item.authors) ? item.authors.filter((a): a is string => typeof a === 'string') : [],
    publisher: text('publisher'),
    isbn: text('isbn'),
    thumbnail: text('thumbnail'),
    contents: text('contents'),
    url: text('url'),
    // 옮긴이·나온 날: 책 자료(dossier) 서버 확인용(AI에 넣지 않는다)
    translators: Array.isArray(item.translators) ? item.translators.filter((a): a is string => typeof a === 'string') : [],
    datetime: text('datetime'),
  };
}

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: searchKakao
 * 목적: 카카오 `/v3/search/book`을 부르고 결과에서 필요한 필드만 돌려준다.
 *       - 한 쪽 20권, 정확도순, 시간 제한 10초
 *       - 응답은 저장하지 않는다(캐시 없음). 로그에는 검색어 길이만 남긴다
 *       - 401·403 → `failed-precondition`(서버 키 설정 문제), 429 →
 *         `resource-exhausted`, 그 밖의 실패·시간 초과·형식 오류 →
 *         `unavailable`
 * 인자: input — 검사를 마친 입력
 *       key — 카카오 REST API 키
 *       fetchImpl — HTTP 요청 함수. 테스트에서만 바꾼다
 * 반환: 검색 결과
 * 근거: 기획 — 최종기획서 5장 "카카오 사용 원칙"(화면 표시에만 쓰고 저장하지
 *       않음)
 */
export async function searchKakao(input: KakaoSearchInput, key: string,
    fetchImpl: typeof fetch = fetch): Promise<KakaoSearchResult> {
  if (!key.trim()) throw new HttpsError('failed-precondition', '책 검색 설정이 아직 끝나지 않았어.');
  const params = new URLSearchParams({ query: input.query, size: '20', page: String(input.page), sort: 'accuracy' });
  if (input.target) params.set('target', input.target);
  let response: Response;
  try {
    // → 외부 API: 카카오 책 검색
    response = await fetchImpl(`https://dapi.kakao.com/v3/search/book?${params}`, {
      headers: { Authorization: `KakaoAK ${key.trim()}` },
      signal: AbortSignal.timeout(KAKAO_TIMEOUT_MS),
    });
  } catch (error) {
    const timeout = error instanceof Error && (error.name === 'TimeoutError' || error.name === 'AbortError');
    logger.warn('카카오 검색 연결 실패', { timeout, queryLength: input.query.length });
    throw new HttpsError('unavailable', timeout
      ? '책 검색이 늦어지고 있어. 잠시 뒤에 다시 찾아봐.'
      : '책 검색에 연결하지 못했어. 잠시 뒤에 다시 찾아봐.');
  }
  logger.info('카카오 검색', { status: response.status, queryLength: input.query.length,
    page: input.page, target: input.target ?? null });
  if (response.status === 401 || response.status === 403) {
    logger.error('카카오 검색 키 거절', { status: response.status });
    throw new HttpsError('failed-precondition', '책 검색 설정에 문제가 있어. 잠시 뒤에 다시 해 줘.');
  }
  if (response.status === 429) {
    throw new HttpsError('resource-exhausted', '책 검색 요청이 많아. 잠시 뒤에 다시 해 줘.');
  }
  if (!response.ok) {
    throw new HttpsError('unavailable', `책 검색 응답 오류(${response.status}). 잠시 뒤에 다시 해 줘.`);
  }
  let body: unknown;
  try {
    body = await response.json();
  } catch {
    throw new HttpsError('unavailable', '책 검색 결과를 읽지 못했어. 잠시 뒤에 다시 해 줘.');
  }
  const json = (typeof body === 'object' && body !== null ? body : {}) as Record<string, unknown>;
  const meta = json.meta as Record<string, unknown> | undefined;
  if (!Array.isArray(json.documents) || typeof meta !== 'object' || meta === null) {
    throw new HttpsError('unavailable', '책 검색 결과를 읽지 못했어. 잠시 뒤에 다시 해 줘.');
  }
  return {
    documents: json.documents.map(pickBook),
    meta: {
      is_end: meta.is_end !== false,
      total_count: typeof meta.total_count === 'number' ? meta.total_count : json.documents.length,
    },
  };
}

/**
 * 작성: 2026-11-29 17:15 · 박건준
 * 함수: kakaoSearch
 * 목적: 카카오 책 검색 프록시(callable). 공통 안전장치를 거친 뒤
 *       `searchKakao`를 부른다.
 *       - 호출 제한: 계정별 1분 60회(`RATE_LIMITS.kakaoSearch`)
 *       - 중복 요청 결과는 보관하지 않는다(다시 검색해도 결과가 같고, 카카오
 *         응답을 저장하지 않는 원칙)
 *       - 시간 제한 20초(카카오 10초 + 안전장치)
 */
export const kakaoSearch = guardedCall('kakaoSearch',
  { rateLimit: RATE_LIMITS.kakaoSearch, validate: validateSearch, dedupe: false },
  (input) => searchKakao(input, KAKAO_REST_API_KEY.value()),
  { secrets: [KAKAO_REST_API_KEY], timeoutSeconds: 20, memory: '256MiB' });
