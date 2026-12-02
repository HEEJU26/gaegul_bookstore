import { logger } from 'firebase-functions/v2';
import { CallableOptions, CallableRequest, HttpsError, onCall } from 'firebase-functions/v2/https';
import { abandonRequest, finishRequest, startRequest } from './dedupe';
import { MESSAGES } from './errors';
import { isKilled } from './kill_switch';
import { GuardSettings, readSettings } from './params';
import { consumeRateLimit } from './rate_limit';
import { recordUsage } from './usage';

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 변수: UUID_PATTERN
 * 목적: `requestId` 형식(UUID, 하이픈 포함 36자).
 */
export const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 클래스: GuardedOptions
 * 목적: `guardedCall`로 감쌀 함수의 안전장치 설정.
 *       - rateLimit: 계정별 1분 창 상한(`limits.ts`의 `RATE_LIMITS` 값)
 *       - validate: 입력 검사. 맞으면 처리 함수에 넘길 값, 틀리면
 *         `invalid-argument`를 던진다. `requestId`는 그 전에 이미 검사했다
 *       - dedupe: 같은 `requestId`의 결과를 보관해 다시 돌려줄지(기본 true).
 *         결과를 저장하면 안 되는 함수(카카오 검색)는 false
 */
export interface GuardedOptions<I> {
  rateLimit: number;
  validate: (data: Record<string, unknown>) => I;
  dedupe?: boolean;
}

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 수정: 2026-12-01 19:38 · 박건준
 * 클래스: CallContext
 * 목적: 처리 함수에 넘기는 호출 정보. authTime은 ID 토큰의 로그인 시각
 *       (`auth_time`, 초. 탈퇴 전 최근 로그인 확인에 쓴다). 모르면 null.
 */
export interface CallContext {
  uid: string;
  requestId: string;
  authTime: number | null;
}

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 클래스: GuardRequest
 * 목적: 안전장치가 읽는 요청 값. `CallableRequest`의 일부다(테스트에서
 *       가짜 요청을 넘길 수 있게 따로 둔다).
 */
export type GuardRequest = Pick<CallableRequest<unknown>, 'auth' | 'app' | 'data'>;

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 클래스: GuardDeps
 * 목적: 바꿔 넣을 수 있는 시계와 설정(테스트용).
 */
export interface GuardDeps {
  now: () => number;
  settings: () => GuardSettings;
}

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 변수: defaultDeps
 * 목적: 실제 시계와 배포 매개변수.
 */
const defaultDeps: GuardDeps = { now: () => Date.now(), settings: readSettings };

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 수정: 2026-12-01 19:38 · 박건준
 * 함수: runGuarded
 * 목적: 안전장치를 차례로 거친 뒤 처리 함수를 부른다.
 *       1. 로그인 확인 → `unauthenticated`
 *       2. App Check 확인. `ENFORCE_APP_CHECK`가 false면 경고 로그만,
 *          true면 `failed-precondition`
 *       3. 입력 검사. `requestId`(UUID)는 공통, 나머지는 `validate`
 *       4. kill switch(`system/guard`, 30초 캐시) → `unavailable`
 *       5. 계정별 호출 제한(`rateLimits/{uid}`) → `resource-exhausted`
 *       6. 중복 요청(`requests/{uid}_{requestId}`). 끝난 결과는 그대로
 *          돌려주고, 처리 중이면 `aborted`
 *       7. 실제 처리
 *       8. 결과 저장(중복 요청용)과 일일 사용량 증가. 사용량이 임계치를
 *          넘으면 kill switch를 켠다
 *       로그에는 함수 이름, uid 앞 6자, 소요 시간, 결과 코드만 남기고 입력
 *       원문은 남기지 않는다.
 * 인자: name — 함수 이름(호출 제한·사용량 필드 이름)
 *       options — 안전장치 설정
 *       handler — 실제 처리 함수
 *       request — 요청
 *       deps — 시계와 설정. 테스트에서만 바꾼다
 * 반환: 처리 결과(중복 요청이면 저장한 결과)
 * 근거: 기획 — 05단계 지시 "공통 미들웨어 처리 순서", 최종기획서 5장 안전장치
 */
export async function runGuarded<I, O>(name: string, options: GuardedOptions<I>,
    handler: (input: I, ctx: CallContext) => Promise<O>, request: GuardRequest,
    deps: GuardDeps = defaultDeps): Promise<O> {
  const started = deps.now();
  const uid = request.auth?.uid;
  let code = 'ok';
  try {
    if (!uid) throw new HttpsError('unauthenticated', MESSAGES.unauthenticated);
    const settings = deps.settings();
    if (!request.app) {
      if (settings.enforceAppCheck) throw new HttpsError('failed-precondition', MESSAGES.appCheck);
      logger.warn('App Check 토큰 없음(강제 꺼짐이라 통과)', { fn: name, uid: uid.slice(0, 6) });
    }
    const data = request.data;
    if (typeof data !== 'object' || data === null || Array.isArray(data)) {
      throw new HttpsError('invalid-argument', MESSAGES.badRequest);
    }
    const body = data as Record<string, unknown>;
    const requestId = body.requestId;
    if (typeof requestId !== 'string' || !UUID_PATTERN.test(requestId)) {
      throw new HttpsError('invalid-argument', MESSAGES.badRequest);
    }
    const input = options.validate(body);
    if (await isKilled(deps.now())) throw new HttpsError('unavailable', MESSAGES.killed);
    await consumeRateLimit(uid, name, options.rateLimit, deps.now());
    const dedupe = options.dedupe !== false;
    if (dedupe) {
      const start = await startRequest(uid, requestId, deps.now());
      if (start.cached) {
        code = 'cached';
        return start.cached.result as O;
      }
    }
    let result: O;
    try {
      const authTime = request.auth?.token?.auth_time;
      result = await handler(input, { uid, requestId, authTime: typeof authTime === 'number' ? authTime : null });
    } catch (error) {
      if (dedupe) await abandonRequest(uid, requestId);
      await recordUsage(name, settings.dailyLimit, deps.now());
      throw error;
    }
    if (dedupe) await finishRequest(uid, requestId, result, deps.now());
    await recordUsage(name, settings.dailyLimit, deps.now());
    return result;
  } catch (error) {
    if (error instanceof HttpsError) {
      code = error.code;
      throw error;
    }
    code = 'internal';
    logger.error('처리하지 못한 오류', { fn: name, uid: uid?.slice(0, 6),
      error: error instanceof Error ? error.name : 'unknown' });
    throw new HttpsError('internal', MESSAGES.internal);
  } finally {
    logger.info('call', { fn: name, uid: uid?.slice(0, 6) ?? null, ms: deps.now() - started, code });
  }
}

/**
 * 작성: 2026-11-29 17:05 · 박건준
 * 함수: guardedCall
 * 목적: 안전장치로 감싼 callable 함수를 만든다. 모든 callable 함수는 이것으로
 *       만든다. App Check는 `runGuarded`가 매개변수에 따라 직접 확인하므로
 *       `enforceAppCheck`는 끈다.
 * 인자: name — 함수 이름
 *       options — 안전장치 설정
 *       handler — 실제 처리 함수
 *       callOptions — 함수별 옵션(비밀값, 인스턴스 상한, 시간 제한 등)
 * 반환: 배포할 callable 함수
 */
export function guardedCall<I, O>(name: string, options: GuardedOptions<I>,
    handler: (input: I, ctx: CallContext) => Promise<O>, callOptions: CallableOptions = {}) {
  return onCall({ ...callOptions, enforceAppCheck: false },
    (request) => runGuarded(name, options, handler, request));
}
