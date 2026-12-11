import { HttpsError } from 'firebase-functions/v2/https';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 변수: MESSAGES
 * 목적: 앱에 돌려주는 오류 문구. 앱은 `server_api.dart`에서 코드별로 같은
 *       문구를 보여 준다.
 * 근거: 기획 — 05단계 결정 "앱에 돌려주는 오류" 표
 */
export const MESSAGES = {
  killed: '개굴이가 잠깐 쉬는 중이야. 조금 뒤에 다시 와 줘.',
  rateLimited: '조금 천천히! 잠시 뒤에 다시 해 줘.',
  unauthenticated: '로그인이 필요해. 다시 로그인해 줘.',
  appCheck: '앱 확인에 실패했어. 앱을 최신 버전으로 업데이트해 줘.',
  badRequest: '요청 정보가 이상해. 화면을 닫았다가 다시 해 줘.',
  inProgress: '같은 요청을 처리하고 있어. 잠시 뒤에 다시 해 줘.',
  internal: '개굴이가 잠깐 헤맸어. 잠시 뒤에 다시 해 줘.',
} as const;

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: invalidArgument
 * 목적: 입력 오류를 만든다. 함수마다 문구를 정한다.
 * 인자: message — 앱에 보여 줄 문구
 * 반환: `invalid-argument` 오류
 */
export const invalidArgument = (message: string): HttpsError =>
  new HttpsError('invalid-argument', message);
