import { FieldPath, getFirestore } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { rateLimitDoc } from '../core/paths';
import { clearReporter } from '../reports/report';
import { deleteUserResearch } from '../research/archive';
import { KakaoApi } from './kakao_api';

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 목적: 계정 삭제 공통 처리(`deleteAccount` callable과 카카오 연결 해제 웹훅이
 *       같이 쓴다).
 *       - 지우는 것: `users/{uid}`와 그 아래 모든 모음, 서버 전용 경로
 *         (`rateLimits/{uid}`, `requests/{uid}_*`), Firebase Auth 사용자
 *       - 공용 `bookDossiers`는 개인 데이터가 아니라 남긴다
 *       - 카카오 사용자(`kakao:{회원번호}`)면 어드민 키로 카카오 연결을 끊는다
 *         (웹훅은 카카오 쪽에서 이미 끊었으므로 부르지 않는다)
 *       - 연구 보관 자료(`researchArchive`)는 찾기 키(HMAC)로 찾아 지운다
 *       - AI 답변 신고(`reports`)는 메모를 지우고 찾기 키를 비운다(답 사본·
 *         사유는 안전 점검용으로 남긴다)
 * 근거: 기획 — 최종기획서 7장 "탈퇴 시 모든 개인 데이터 삭제", 12단계 결정
 *       "회원탈퇴(서버)·카카오 연결 해제 웹훅"
 */

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 클래스: AuthAdmin
 * 목적: 계정 처리에 쓰는 Firebase Auth 기능(테스트에서 가짜로 바꾼다).
 */
export interface AuthAdmin {
  exists(uid: string): Promise<boolean>;
  create(uid: string): Promise<void>;
  customToken(uid: string): Promise<string>;
  remove(uid: string): Promise<void>;
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 함수: kakaoUserId
 * 목적: 카카오 사용자 uid(`kakao:{회원번호}`)에서 회원번호를 꺼낸다.
 * 인자: uid — Firebase 사용자 id
 * 반환: 회원번호. 카카오 사용자가 아니면 null
 */
export const kakaoUserId = (uid: string): string | null => (/^kakao:\d{1,20}$/u.test(uid) ? uid.slice(6) : null);

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 변수: RECENT_LOGIN_SECONDS
 * 목적: 탈퇴 전 "최근 로그인"으로 보는 시간.
 * 근거: 기획 — 12단계 결정 "auth_time 5분 이내"
 */
export const RECENT_LOGIN_SECONDS = 5 * 60;

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 함수: isRecentLogin
 * 목적: 로그인한 지 5분이 지나지 않았는지 본다.
 * 인자: authTime — 로그인 시각(초, ID 토큰 `auth_time`). 모르면 null
 *       now — 지금 시각(밀리초)
 */
export const isRecentLogin = (authTime: number | null, now: number): boolean =>
  typeof authTime === 'number' && now / 1000 - authTime <= RECENT_LOGIN_SECONDS;

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 수정: 2026-12-09 19:12 · 박건준
 * 클래스: PurgeDeps
 * 목적: 계정 삭제에 쓰는 것. unlink가 true면 카카오 연결을 끊는다.
 *       researchSecret은 연구 보관 찾기 키를 만드는 비밀 키다.
 */
export interface PurgeDeps {
  auth: AuthAdmin;
  kakao: KakaoApi;
  adminKey: string;
  unlink: boolean;
  researchSecret: string;
}

/**
 * 작성: 2026-12-01 19:37 · 박건준
 * 수정: 2026-12-09 19:27 · 박건준
 * 함수: purgeAccount
 * 목적: 계정을 지운다.
 *       1. `users/{uid}`와 그 아래 모든 모음(`recursiveDelete`). 사용자 문서가
 *          지워지면 서버 `purgeMemory` 트리거도 돈다(남은 것이 없어 바로 끝)
 *       2. 서버 전용 경로: `rateLimits/{uid}`, `requests/{uid}_*`,
 *          연구 보관(`researchArchive`, 찾기 키로), 신고 메모·키(`reports`)
 *       3. 카카오 사용자이고 unlink면 카카오 연결 끊기(실패해도 계정 삭제는
 *          이어 간다. 로그에 남긴다)
 *       4. Firebase Auth 사용자 삭제(없으면 넘어간다)
 * 인자: uid — 사용자 id
 *       deps — Auth·카카오·어드민 키
 * 반환: 지운 요청·연구 보관 문서 수, 카카오 연결 끊기 결과
 */
export async function purgeAccount(uid: string, deps: PurgeDeps):
    Promise<{ requests: number; research: number; kakaoUnlinked: boolean | null }> {
  const db = getFirestore();
  await db.recursiveDelete(db.doc(`users/${uid}`));
  await db.doc(rateLimitDoc(uid)).delete();
  const requests = await db.collection('requests')
    .where(FieldPath.documentId(), '>=', `${uid}_`).where(FieldPath.documentId(), '<', `${uid}_`).get();
  await Promise.all(requests.docs.map((d) => d.ref.delete()));
  const research = await deleteUserResearch(uid, deps.researchSecret);
  const reports = await clearReporter(uid, deps.researchSecret);
  let kakaoUnlinked: boolean | null = null;
  const kakaoId = kakaoUserId(uid);
  if (kakaoId && deps.unlink) {
    try {
      // → 외부 API: 카카오 연결 끊기
      await deps.kakao.unlink(deps.adminKey, kakaoId);
      kakaoUnlinked = true;
    } catch (error) {
      kakaoUnlinked = false;
      logger.warn('카카오 연결 끊기 실패', { error: error instanceof Error ? error.name : 'unknown' });
    }
  }
  if (await deps.auth.exists(uid)) await deps.auth.remove(uid);
  logger.info('계정 삭제', { uid: uid.slice(0, 6), requests: requests.size, research, reports,
    kakao: kakaoId ? kakaoUnlinked : null });
  return { requests: requests.size, research, kakaoUnlinked };
}
