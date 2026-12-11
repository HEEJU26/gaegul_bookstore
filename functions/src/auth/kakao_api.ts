import { logger } from 'firebase-functions/v2';
import { HttpsError } from 'firebase-functions/v2/https';

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 변수: KAKAO_APP_ID
 * 목적: 개굴책방 카카오 앱 id. 다른 앱에서 받은 토큰을 거절하는 데 쓴다.
 * 근거: 기획 — 04단계 새 카카오 앱(1669547), 12단계 결정 "app_id가 1669547인지
 *       본다"
 */
export const KAKAO_APP_ID = 1669547;

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 변수: KAKAO_TIMEOUT_MS
 * 목적: 카카오 API 한 번의 시간 제한.
 * 근거: 미확인 — 카카오 책 검색(05)과 같은 값
 */
const KAKAO_TIMEOUT_MS = 10_000;

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 클래스: KakaoApi
 * 목적: 서버가 쓰는 카카오 사용자 API.
 *       - tokenInfo: 액세스 토큰 확인(`/v1/user/access_token_info`, 회원번호·앱 id)
 *       - me: 사용자 정보(`/v2/user/me`, 회원번호만 쓴다)
 *       - unlink: 연결 끊기(`/v1/user/unlink`, 어드민 키·회원번호)
 */
export interface KakaoApi {
  tokenInfo(accessToken: string): Promise<{ id: string; appId: number }>;
  me(accessToken: string): Promise<{ id: string }>;
  unlink(adminKey: string, userId: string): Promise<void>;
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 함수: kakaoApi
 * 목적: 실제 카카오 API 호출기를 만든다. 토큰이 틀리면(401) `unauthenticated`,
 *       그 밖의 실패는 `unavailable`. 로그에는 상태 코드만 남긴다(토큰·
 *       회원번호 없음).
 * 인자: fetchImpl — HTTP 요청 함수(테스트에서만 바꾼다)
 * 반환: 카카오 API 호출기
 * 근거: 표준 — Kakao Developers REST API(사용자 관리) 문서
 */
export function kakaoApi(fetchImpl: typeof fetch = fetch): KakaoApi {
  const call = async (path: string, init: RequestInit): Promise<Record<string, unknown>> => {
    let response: Response;
    try {
      // → 외부 API: 카카오 사용자 API
      response = await fetchImpl(`https://kapi.kakao.com${path}`, { ...init, signal: AbortSignal.timeout(KAKAO_TIMEOUT_MS) });
    } catch {
      throw new HttpsError('unavailable', '카카오에 연결하지 못했어요. 잠시 후 다시 시도해 주세요.');
    }
    if (response.status === 401 || response.status === 400) {
      logger.warn('카카오 토큰 거절', { path, status: response.status });
      throw new HttpsError('unauthenticated', '카카오 로그인 정보를 확인하지 못했어요. 다시 로그인해 주세요.');
    }
    if (!response.ok) {
      logger.warn('카카오 응답 오류', { path, status: response.status });
      throw new HttpsError('unavailable', '카카오 응답이 늦어요. 잠시 후 다시 시도해 주세요.');
    }
    const body = await response.json().catch(() => ({}));
    return (typeof body === 'object' && body !== null ? body : {}) as Record<string, unknown>;
  };
  const idOf = (v: unknown): string => (typeof v === 'number' || (typeof v === 'string' && /^\d+$/u.test(v)) ? String(v) : '');
  return {
    tokenInfo: async (token) => {
      const body = await call('/v1/user/access_token_info', { headers: { Authorization: `Bearer ${token}` } });
      return { id: idOf(body.id), appId: Number(body.app_id) };
    },
    me: async (token) => {
      const body = await call('/v2/user/me', { headers: { Authorization: `Bearer ${token}` } });
      return { id: idOf(body.id) };
    },
    unlink: async (adminKey, userId) => {
      await call('/v1/user/unlink', { method: 'POST', headers: { Authorization: `KakaoAK ${adminKey}`,
        'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ target_id_type: 'user_id', target_id: userId }).toString() });
    },
  };
}
