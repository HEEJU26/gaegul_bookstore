import { createHash, timingSafeEqual } from 'node:crypto';
import { getAuth } from 'firebase-admin/auth';
import { logger } from 'firebase-functions/v2';
import { defineSecret } from 'firebase-functions/params';
import { CallableRequest, HttpsError, onCall, onRequest } from 'firebase-functions/v2/https';
import { MESSAGES } from '../core/errors';
import { guardedCall } from '../core/guarded_call';
import { RATE_LIMITS } from '../core/limits';
import { GuardSettings, readSettings } from '../core/params';
import { consumeRateLimit } from '../core/rate_limit';
import { RESEARCH_HMAC_KEY } from '../research/archive';
import { AuthAdmin, isRecentLogin, purgeAccount } from './account';
import { KAKAO_APP_ID, KakaoApi, kakaoApi } from './kakao_api';

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 변수: KAKAO_ADMIN_KEY
 * 목적: 카카오 어드민 키(Secret Manager). 연결 끊기와 연결 해제 웹훅 확인에만
 *       쓴다. 저장소·로그에는 없다.
 */
export const KAKAO_ADMIN_KEY = defineSecret('KAKAO_ADMIN_KEY');

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 변수: SIGN_IN_PER_IP
 * 목적: 로그인 전 함수(`kakaoSignIn`)의 IP별 1분 호출 상한.
 * 근거: 기획 — 12단계 결정 "IP별 호출 제한(분당 10회)"
 */
export const SIGN_IN_PER_IP = 10;

/**
 * 작성: 2026-12-02 00:09 · 박건준
 * 변수: IP_LIMIT_TTL_MS
 * 목적: IP 호출 제한 문서(`rateLimits/ip_*`)를 지워도 되는 때(마지막 호출 + 1일).
 *       TTL 정책(`rateLimits`의 `expireAt`)이 지운다.
 * 근거: 기획 — 12b 결정 "rateLimits/ip_*에 expireAt"
 */
export const IP_LIMIT_TTL_MS = 24 * 60 * 60 * 1000;

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 함수: firebaseAuthAdmin
 * 목적: 실제 Firebase Auth 기능을 묶는다.
 */
export function firebaseAuthAdmin(): AuthAdmin {
  const auth = getAuth();
  return {
    exists: async (uid) => {
      try { await auth.getUser(uid); return true; } catch (error) {
        if ((error as { code?: string }).code === 'auth/user-not-found') return false;
        throw error;
      }
    },
    create: async (uid) => { await auth.createUser({ uid }); },
    // → 외부 API: Firebase Auth 커스텀 토큰(함수 서비스 계정의 서명 권한 필요)
    customToken: (uid) => auth.createCustomToken(uid, { provider: 'kakao' }),
    remove: async (uid) => { await auth.deleteUser(uid); },
  };
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 클래스: SignInDeps
 * 목적: 카카오 로그인에 쓰는 것(테스트에서 가짜로 바꾼다).
 */
export interface SignInDeps {
  kakao: KakaoApi;
  auth: AuthAdmin;
  now: () => number;
  settings: () => GuardSettings;
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 수정: 2026-12-02 00:09 · 박건준
 * 함수: runKakaoSignIn
 * 목적: 카카오 로그인 처리. 로그인 전 호출이라 `guardedCall` 대신 따로 막는다.
 *       1. App Check(`ENFORCE_APP_CHECK`가 true면 없을 때 거절, 아니면 경고)
 *       2. IP별 1분 10회(`rateLimits/ip_{IP 해시}`, 마지막 호출 1일 뒤 TTL로 지움)
 *       3. 입력: 카카오 액세스 토큰 1~512자(영문·숫자·`-_.~+/=`)
 *       4. 카카오 토큰 확인 → 앱 id가 개굴책방(1669547)이 아니면 거절 →
 *          사용자 정보의 회원번호가 같은지 본다
 *       5. Firebase 사용자 `kakao:{회원번호}`가 없으면 만들고 커스텀 토큰을
 *          돌려준다(같은 회원번호는 늘 같은 uid)
 *       로그에는 회원번호 앞 4자만 남긴다.
 * 인자: data — 요청 값(`accessToken`)
 *       app — App Check 확인 결과가 있으면 값
 *       ip — 요청 IP(모르면 빈 글)
 *       deps — 카카오·Auth·시계·설정
 * 반환: 커스텀 토큰
 * 근거: 기획 — 12단계 결정 "카카오 로그인 흐름"
 */
export async function runKakaoSignIn(data: unknown, app: unknown, ip: string, deps: SignInDeps): Promise<{ token: string }> {
  if (!app) {
    if (deps.settings().enforceAppCheck) throw new HttpsError('failed-precondition', MESSAGES.appCheck);
    logger.warn('App Check 토큰 없음(강제 꺼짐이라 통과)', { fn: 'kakaoSignIn' });
  }
  const ipKey = `ip_${createHash('sha256').update(ip || 'unknown').digest('hex').slice(0, 32)}`;
  await consumeRateLimit(ipKey, 'kakaoSignIn', SIGN_IN_PER_IP, deps.now(), IP_LIMIT_TTL_MS);
  const token = (data as { accessToken?: unknown } | null)?.accessToken;
  if (typeof token !== 'string' || token.length < 1 || token.length > 512 || !/^[A-Za-z0-9\-_.~+/=]+$/u.test(token)) {
    throw new HttpsError('invalid-argument', MESSAGES.badRequest);
  }
  // → 외부 API: 카카오 토큰 확인·사용자 정보
  const info = await deps.kakao.tokenInfo(token);
  if (info.appId !== KAKAO_APP_ID || !info.id) {
    logger.warn('다른 앱 카카오 토큰', { appId: info.appId });
    throw new HttpsError('permission-denied', '개굴책방 카카오 로그인이 아니에요. 다시 로그인해 주세요.');
  }
  const me = await deps.kakao.me(token);
  if (me.id !== info.id) throw new HttpsError('permission-denied', '카카오 로그인 정보를 확인하지 못했어요.');
  const uid = `kakao:${info.id}`;
  const existed = await deps.auth.exists(uid);
  if (!existed) await deps.auth.create(uid);
  logger.info('카카오 로그인', { id: info.id.slice(0, 4), created: !existed });
  return { token: await deps.auth.customToken(uid) };
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 함수: requestIp
 * 목적: 요청 IP를 읽는다(프록시 헤더의 첫 값 → 연결 IP).
 * 인자: request — callable 요청
 */
function requestIp(request: CallableRequest<unknown>): string {
  const forwarded = request.rawRequest?.headers?.['x-forwarded-for'];
  const first = (Array.isArray(forwarded) ? forwarded[0] : forwarded)?.split(',')[0]?.trim();
  return first || request.rawRequest?.ip || '';
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 함수: kakaoSignIn
 * 목적: 카카오 로그인(callable, 로그인 전). 입력: accessToken. 반환: 커스텀
 *       토큰(앱이 `signInWithCustomToken`).
 */
export const kakaoSignIn = onCall({ enforceAppCheck: false, timeoutSeconds: 20, memory: '256MiB' },
  (request) => runKakaoSignIn(request.data, request.app, requestIp(request),
    { kakao: kakaoApi(), auth: firebaseAuthAdmin(), now: () => Date.now(), settings: readSettings }));

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 수정: 2026-12-09 19:12 · 박건준
 * 함수: runDeleteAccount
 * 목적: 회원탈퇴 처리. 최근 로그인(5분 이내)이 아니면 `failed-precondition`
 *       ("다시 로그인해 줘")을 돌려준다. 맞으면 `purgeAccount`로 개인
 *       데이터·카카오 연결·Auth 사용자를 지운다.
 * 인자: uid — 사용자 id
 *       authTime — 로그인 시각(초)
 *       deps — Auth·카카오·어드민 키·연구 보관 비밀 키·시계
 * 반환: 지운 결과
 */
export async function runDeleteAccount(uid: string, authTime: number | null,
    deps: { auth: AuthAdmin; kakao: KakaoApi; adminKey: string; researchSecret: string; now: () => number }) {
  if (!isRecentLogin(authTime, deps.now())) {
    throw new HttpsError('failed-precondition', '본인 확인을 위해 다시 로그인해 줘.', { reason: 'recent-login' });
  }
  const result = await purgeAccount(uid, { auth: deps.auth, kakao: deps.kakao, adminKey: deps.adminKey, unlink: true,
    researchSecret: deps.researchSecret });
  return { deleted: true, kakaoUnlinked: result.kakaoUnlinked };
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 수정: 2026-12-09 19:12 · 박건준
 * 함수: deleteAccount
 * 목적: 회원탈퇴(callable). `guardedCall`(로그인·App Check·호출 제한)을
 *       쓰되 결과 보관(dedupe)은 끈다(지운 뒤 `requests`에 새로 쓰지 않으려고).
 */
export const deleteAccount = guardedCall('deleteAccount',
  { rateLimit: RATE_LIMITS.ai, validate: () => ({}), dedupe: false },
  (_input, ctx) => runDeleteAccount(ctx.uid, ctx.authTime, { auth: firebaseAuthAdmin(), kakao: kakaoApi(),
    adminKey: KAKAO_ADMIN_KEY.value(), researchSecret: RESEARCH_HMAC_KEY.value(), now: () => Date.now() }),
  { secrets: [KAKAO_ADMIN_KEY, RESEARCH_HMAC_KEY], timeoutSeconds: 300, memory: '512MiB' });

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 수정: 2026-12-09 19:12 · 박건준
 * 함수: runUnlinkWebhook
 * 목적: 카카오 연결 해제 알림 처리. `Authorization: KakaoAK {어드민 키}`가
 *       맞고 앱 id가 개굴책방이면 `kakao:{user_id}` 계정의 개인 데이터와 Auth
 *       사용자를 지운다(카카오 연결 끊기는 부르지 않는다). 맞지 않으면 401.
 * 인자: header — Authorization 헤더
 *       params — 요청 값(`app_id`, `user_id`, `referrer_type`)
 *       deps — Auth·어드민 키·연구 보관 비밀 키
 * 반환: HTTP 상태 코드
 * 근거: 표준 — Kakao Developers "연결 끊기 알림"(GET·POST, KakaoAK 헤더).
 *       기획 — 12단계 결정 "카카오 연결 해제 웹훅", 카카오 운영정책
 */
export async function runUnlinkWebhook(header: string, params: Record<string, unknown>,
    deps: { auth: AuthAdmin; adminKey: string; researchSecret: string }): Promise<number> {
  const expected = Buffer.from(`KakaoAK ${deps.adminKey}`), given = Buffer.from(header);
  // 시간 차이로 키를 추측하지 못하게 길이가 같을 때 고정 시간 비교를 쓴다
  if (!deps.adminKey || expected.length !== given.length || !timingSafeEqual(expected, given)) {
    logger.warn('카카오 연결 해제 알림 인증 실패');
    return 401;
  }
  const userId = String(params.user_id ?? '');
  if (Number(params.app_id) !== KAKAO_APP_ID || !/^\d{1,20}$/u.test(userId)) return 400;
  await purgeAccount(`kakao:${userId}`, { auth: deps.auth, kakao: kakaoApi(), adminKey: deps.adminKey, unlink: false,
    researchSecret: deps.researchSecret });
  logger.info('카카오 연결 해제 알림', { id: userId.slice(0, 4), referrer: String(params.referrer_type ?? '').slice(0, 40) });
  return 200;
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 수정: 2026-12-09 19:12 · 박건준
 * 함수: kakaoUnlinkWebhook
 * 목적: 카카오 연결 해제 알림(HTTPS, 서울). Kakao Developers에 이 함수 URL을
 *       등록한다(사람이 할 일).
 */
export const kakaoUnlinkWebhook = onRequest({ secrets: [KAKAO_ADMIN_KEY, RESEARCH_HMAC_KEY], timeoutSeconds: 120,
  memory: '256MiB' },
  async (req, res) => {
    const params = { ...(req.query as Record<string, unknown>),
      ...(typeof req.body === 'object' && req.body !== null ? req.body as Record<string, unknown> : {}) };
    const status = await runUnlinkWebhook(String(req.headers.authorization ?? ''), params,
      { auth: firebaseAuthAdmin(), adminKey: KAKAO_ADMIN_KEY.value(), researchSecret: RESEARCH_HMAC_KEY.value() });
    res.status(status).send(status === 200 ? 'ok' : 'rejected');
  });
