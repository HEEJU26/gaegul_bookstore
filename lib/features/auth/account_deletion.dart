import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/draft_store.dart';
import '../../core/server/server_api.dart';
import 'social_auth.dart';

/// 작성: 기존 개발팀
/// 클래스: AccountDeletionException
/// 목적: 탈퇴 실패를 사용자에게 보여 줄 문구와 함께 알리는 예외.
class AccountDeletionException implements Exception {
  /// 작성: 기존 개발팀
  /// 함수: AccountDeletionException
  /// 목적: 예외를 만든다.
  /// 인자: message — 화면에 그대로 보여 줄 안내 문구
  const AccountDeletionException(this.message);
  final String message;

  /// 작성: 기존 개발팀
  /// 함수: toString
  /// 목적: 예외를 문자열로 바꾸면 안내 문구가 나오게 한다.
  @override
  String toString() => message;
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 20:01 · 박건준
/// 클래스: AccountDeletion
/// 목적: 회원탈퇴. 서버 `deleteAccount`가 개인 데이터 전체·카카오 연결·로그인
///       계정을 지운다(앱은 Firestore를 직접 지우지 않는다). 서버가 "최근
///       로그인이 아니다"(`failed-precondition`)라고 하면 로그인 방식별로
///       본인을 다시 확인하고 한 번 더 부른다.
/// 근거: 기획 — 최종기획서 7장 "탈퇴 시 모든 개인 데이터 삭제", 12단계 결정
///       "회원탈퇴(서버)"
class AccountDeletion {
  /// 탈퇴 처리 중이면 true. 버튼을 두 번 눌러도 한 번만 진행한다
  static bool _running = false;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: deleteCurrentAccount
  /// 목적: 지금 로그인한 사용자의 계정과 기록을 지운다(실제 서버·로그인).
  ///       기기에 남은 검색 기록·임시 글도 지운다.
  /// 반환: 없음. 실패하면 `AccountDeletionException`
  static Future<void> deleteCurrentAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const AccountDeletionException('로그인한 뒤에 다시 해 주세요.');
    final uid = user.uid;
    await run(
      // → 외부 API: 서버 deleteAccount(5분 이내 로그인만 받는다)
      call: () => ServerApi.call('deleteAccount', const {}, timeout: const Duration(seconds: 120)),
      reauthenticate: () async {
        // → 로직 이동: SocialAuth.reauthenticateForDeletion()
        await SocialAuth.reauthenticateForDeletion(user);
        if (FirebaseAuth.instance.currentUser?.uid != uid) {
          throw const AccountDeletionException('로그인 계정이 바뀌어서 멈췄어요. 원래 계정으로 다시 해 주세요.');
        }
        // 새 로그인 시각(auth_time)이 담긴 토큰으로 서버를 부른다
        await FirebaseAuth.instance.currentUser?.getIdToken(true);
      },
      cleanUp: () async {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove('kakao_book_search_history_$uid');
          await prefs.remove('archive_story_search_history_$uid');
          // → 로직 이동: DraftStore.purgeUser()
          await DraftStore(prefs: prefs).purgeUser(uid);
        } catch (_) {}
        // 서버가 로그인 계정을 지웠으므로 기기에 남은 로그인 정보만 지운다
        try { await SocialAuth.signOut(); } catch (_) {}
      },
    );
  }

  /// 작성: 2026-12-01 20:01 · 박건준
  /// 수정: 2026-12-14 20:25 · 박건준
  /// 함수: run
  /// 목적: 탈퇴 순서.
  ///       1. 서버 `deleteAccount`를 부른다
  ///       2. 최근 로그인이 아니라고 거절하면 본인을 다시 확인하고 한 번 더
  ///          부른다(확인을 취소하면 아무것도 지우지 않는다)
  ///       3. 성공하면 기기 정리(검색 기록·로그아웃)를 한다
  /// 인자: call — 서버 탈퇴 호출
  ///       reauthenticate — 본인 다시 확인
  ///       cleanUp — 성공 뒤 기기 정리
  /// 반환: 없음. 실패하면 `AccountDeletionException`
  static Future<void> run({required Future<Object?> Function() call, required Future<void> Function() reauthenticate,
      required Future<void> Function() cleanUp}) async {
    if (_running) throw const AccountDeletionException('이미 탈퇴를 처리하고 있어요.');
    _running = true;
    try {
      try {
        await call();
      } on ServerException catch (e) {
        if (e.code != 'failed-precondition') rethrow;
        await reauthenticate();
        await call();
      }
      await cleanUp();
    } on AccountDeletionException {
      rethrow;
    } on ServerException catch (e) {
      throw AccountDeletionException('${e.message}\n탈퇴를 마치지 못했어요. 잠시 뒤에 다시 해 주세요.');
    } on FirebaseAuthException catch (e) {
      throw AccountDeletionException(switch (e.code) {
        'user-mismatch' => '지금 로그인한 계정과 같은 계정으로 확인해 주세요. 계정과 기록은 지우지 않았어요.',
        'popup-closed-by-user' || 'cancelled-popup-request' => '본인 확인을 취소했어요. 계정과 기록은 지우지 않았어요.',
        _ => '본인 확인을 마치지 못했어요. 다시 해 주세요.',
      });
    } catch (e) {
      throw AccountDeletionException(SocialAuth.isCanceled(e)
          ? '본인 확인을 취소했어요. 계정과 기록은 지우지 않았어요.'
          : '탈퇴를 마치지 못했어요. 연결을 확인하고 다시 해 주세요.');
    } finally {
      _running = false;
    }
  }
}
