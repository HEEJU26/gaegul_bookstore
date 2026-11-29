import { defineBoolean, defineInt } from 'firebase-functions/params';
import { DEFAULT_DAILY_CALL_LIMIT } from './limits';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 변수: DAILY_CALL_LIMIT, ENFORCE_APP_CHECK
 * 목적: 배포 때 정하는 매개변수. 값은 `functions/.env`에 두고, 바꾸면 다시
 *       배포한다.
 *       - DAILY_CALL_LIMIT: 하루(한국 시간) 전체 호출 수가 이 값을 넘으면
 *         kill switch를 켠다
 *       - ENFORCE_APP_CHECK: true면 App Check 토큰이 없는 호출을 거절한다.
 *         false면 경고 로그만 남기고 통과시킨다
 * 근거: 기획 — 05단계 결정. App Check는 디버그 토큰·출시 provider 등록 뒤
 *       사람이 켠다(04 보고서 6-2)
 */
export const DAILY_CALL_LIMIT = defineInt('DAILY_CALL_LIMIT', { default: DEFAULT_DAILY_CALL_LIMIT });
export const ENFORCE_APP_CHECK = defineBoolean('ENFORCE_APP_CHECK', { default: false });

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 클래스: GuardSettings
 * 목적: 안전장치가 실행 중에 읽는 설정 값.
 */
export interface GuardSettings {
  dailyLimit: number;
  enforceAppCheck: boolean;
}

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: readSettings
 * 목적: 매개변수 값을 읽는다. 값이 없으면(테스트 등) 기본값을 쓴다.
 * 반환: 안전장치 설정
 */
export function readSettings(): GuardSettings {
  return {
    dailyLimit: process.env.DAILY_CALL_LIMIT ? DAILY_CALL_LIMIT.value() : DEFAULT_DAILY_CALL_LIMIT,
    enforceAppCheck: process.env.ENFORCE_APP_CHECK ? ENFORCE_APP_CHECK.value() : false,
  };
}
