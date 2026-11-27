import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
/// 클래스: AccountDeletion
/// 목적: 회원탈퇴. 지금 앱이 쓰는 Firestore 기록을 모두 지우고 마지막에
///       로그인 계정(Authentication)을 지운다.
///       Firestore와 Authentication은 한 트랜잭션으로 묶을 수 없어 계정을
///       마지막에 지운다.
/// 근거: 기획 — 최종기획서 3장 "회원탈퇴: 재인증 후 전체 데이터 삭제"
class AccountDeletion {
  /// 탈퇴 처리 중이면 true. 버튼을 두 번 눌러도 한 번만 진행한다
  static bool _running = false;

  /// 작성: 기존 개발팀
  /// 함수: deleteCurrentAccount
  /// 목적: 지금 로그인한 사용자의 계정과 기록을 지운다.
  ///       1. Google로 본인을 다시 확인한다. 취소하거나 다른 계정을 고르면
  ///          아무것도 지우지 않는다
  ///       2. 서버에서 문서를 한 번씩 읽어 권한·연결을 확인한다
  ///       3. `readingUsers/{uid}`의 `books`, `reviews`, `bookNotes`
  ///          (`predictions`, `sessions` 포함), `savedQuotes`를 묶음으로 지운다
  ///       4. `readingProfiles/{uid}`와 `readingUsers/{uid}`를 지운다
  ///       5. 다른 기기가 새로 쓴 기록이 없을 때만 로그인 계정을 지운다
  ///       6. 기기에 남은 검색 기록·가입 진행 값을 지우고 로그아웃한다
  ///       단계마다 로그인 계정이 바뀌지 않았는지 확인한다.
  /// 반환: 없음. 실패하면 단계와 이미 지운 기록이 있는지를 담은
  ///       `AccountDeletionException`
  /// 근거: 미확인 — 묶음 크기(`savedQuotes` 20개, 그 밖 200개)와 반복 상한
  ///       1000번
  static Future<void> deleteCurrentAccount() async {
    if (_running) throw const AccountDeletionException('이미 탈퇴를 처리하고 있어요.');
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser;
    if (user == null) throw const AccountDeletionException('로그인한 뒤 다시 시도해 주세요.');
    final uid = user.uid;
    // 삭제를 시작한 뒤 실패하면 "일부 기록이 이미 삭제됐을 수 있다"고 알린다
    var deletionStarted = false;
    _running = true;
    // 로그인 계정이 바뀌면 바로 멈춘다
    void checkUser() {
      if (auth.currentUser?.uid != uid) {
        throw const AccountDeletionException('로그인 계정이 변경되어 중단했어요. 원래 계정으로 다시 시도해 주세요.');
      }
    }
    try {
      // 본인 확인을 취소하거나 다른 계정을 고르면 데이터 삭제를 시작하지 않는다
      // → 로직 이동: SocialAuth.reauthenticateForDeletion()
      await SocialAuth.reauthenticateForDeletion(user);
      checkUser();
      await user.getIdToken(true);
      final db = FirebaseFirestore.instance;
      final root = db.collection('readingUsers').doc(uid);
      final profile = db.collection('readingProfiles').doc(uid);
      // 캐시가 아니라 서버에서 읽는다. 인증·읽기 실패는 삭제 전에 멈춘다
      await root.get(const GetOptions(source: Source.server));
      await profile.get(const GetOptions(source: Source.server));
      for (final name in ['books', 'reviews', 'bookNotes', 'savedQuotes']) {
        await root.collection(name).limit(1).get(const GetOptions(source: Source.server));
      }
      checkUser();
      deletionStarted = true;
      // 매번 남아 있는 첫 묶음을 읽으므로 일부만 지운 뒤 다시 시도해도 안전하다
      for (final name in ['books', 'reviews', 'bookNotes', 'savedQuotes']) {
        var batches = 0;
        while (true) {
          checkUser();
          final rows = await root.collection(name).limit(name == 'savedQuotes' ? 20 : 200)
            .get(const GetOptions(source: Source.server));
          if (rows.docs.isEmpty) break;
          if (++batches > 1000) {
            throw const AccountDeletionException('삭제할 기록이 많거나 다른 기기에서 저장 중이에요. 다른 기기를 닫고 다시 시도해 주세요.');
          }
          checkUser();
          final batch = db.batch();
          for (final row in rows.docs) {
            // 책 노트는 아래 모음(예측·대화 세션)을 먼저 지운다
            if (name == 'bookNotes') {
              for (final child in ['predictions', 'sessions']) {
                while (true) {
                  checkUser();
                  final children = await row.reference.collection(child).limit(200).get(const GetOptions(source: Source.server));
                  if (children.docs.isEmpty) break;
                  final childBatch = db.batch();
                  for (final item in children.docs) { childBatch.delete(item.reference); }
                  await childBatch.commit();
                }
              }
            }
            batch.delete(row.reference);
          }
          await batch.commit();
        }
      }
      checkUser();
      final batch = db.batch();
      batch.delete(profile);
      batch.delete(root);
      await batch.commit();
      // 다른 기기의 새 기록이 보이면 계정을 먼저 지우지 않는다
      for (final name in ['books', 'reviews', 'bookNotes', 'savedQuotes']) {
        final left = await root.collection(name).limit(1)
          .get(const GetOptions(source: Source.server));
        if (left.docs.isNotEmpty) {
          throw const AccountDeletionException('다른 기기에서 새 기록이 저장됐어요. 다른 기기를 닫고 탈퇴를 다시 시도해 주세요.');
        }
      }
      checkUser();
      // → 외부 API: Firebase Authentication(계정 삭제)
      await user.delete();
      // 계정 삭제가 끝난 뒤의 기기 정리 실패는 탈퇴 실패로 보이지 않게 한다
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('kakao_book_search_history_$uid');
        await prefs.remove('signup_pending_$uid');
        await prefs.remove('archive_story_search_history_$uid');
      } catch (_) {}
      if (auth.currentUser == null) {
        try { await SocialAuth.signOut(); } catch (_) {}
      }
    } on GoogleSignInException catch (e) {
      throw AccountDeletionException(e.code == GoogleSignInExceptionCode.canceled
        ? '본인 확인을 취소했어요. 계정과 기록은 삭제하지 않았어요.'
        : '구글 본인 확인을 마치지 못했어요. 다시 시도해 주세요.');
    } on FirebaseAuthException catch (e) {
      final message = switch (e.code) {
        'user-mismatch' => '현재 로그인한 것과 같은 구글 계정을 선택해 주세요.',
        'popup-closed-by-user' || 'cancelled-popup-request' => '본인 확인을 취소했어요.',
        'unsupported-provider' => '이 계정의 로그인 방식을 확인해 주세요. 현재 구글 계정 탈퇴를 지원해요.',
        'requires-recent-login' => '본인 확인 유효 시간이 지났어요. 탈퇴를 다시 눌러 인증해 주세요.',
        _ => '계정 삭제를 마치지 못했어요. 연결을 확인한 뒤 탈퇴를 다시 시도해 주세요.',
      };
      throw AccountDeletionException('$message${deletionStarted ? '\n일부 기록이 이미 삭제됐을 수 있어요. 앱 계정은 삭제 완료되지 않았어요.' : ''}');
    } on FirebaseException catch (e) {
      throw AccountDeletionException(
        '${e.code == 'permission-denied' ? 'Firestore 삭제 권한을 확인해 주세요.' : '데이터 삭제를 마치지 못했어요. 인터넷 연결을 확인해 주세요.'}'
        '${deletionStarted ? '\n일부 기록이 이미 삭제됐을 수 있어요.' : ''}\n앱 계정은 삭제하지 않았어요. 해결 후 탈퇴를 다시 시도해 주세요.');
    } on AccountDeletionException {
      rethrow;
    } catch (_) {
      throw AccountDeletionException('탈퇴를 완료하지 못했어요. 다시 시도해 주세요.'
        '${deletionStarted ? '\n일부 기록이 삭제됐을 수 있어요.' : ''}');
    } finally {
      _running = false;
    }
  }
}
