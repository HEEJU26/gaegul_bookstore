import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'social_auth.dart';

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 현재 앱이 사용하는 books / reviews / readingProfiles를 삭제합니다.
/// Firestore와 Authentication은 하나의 트랜잭션이 아니므로 Auth는 마지막에 삭제합니다.
class AccountDeletion {
  static bool _running = false;

  static Future<void> deleteCurrentAccount() async {
    if (_running) throw const AccountDeletionException('이미 탈퇴를 처리하고 있어요.');
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser;
    if (user == null) throw const AccountDeletionException('로그인한 뒤 다시 시도해 주세요.');
    final uid = user.uid;
    var deletionStarted = false;
    _running = true;
    void checkUser() {
      if (auth.currentUser?.uid != uid) {
        throw const AccountDeletionException('로그인 계정이 변경되어 중단했어요. 원래 계정으로 다시 시도해 주세요.');
      }
    }
    try {
      // 인증 취소/다른 계정 선택 시에는 데이터 삭제를 시작하지 않습니다.
      await SocialAuth.reauthenticateForDeletion(user);
      checkUser();
      await user.getIdToken(true);
      final db = FirebaseFirestore.instance;
      final root = db.collection('readingUsers').doc(uid);
      final profile = db.collection('readingProfiles').doc(uid);
      // 캐시가 아니라 서버에서 읽습니다. 인증/읽기 실패는 삭제 전에 중단합니다.
      await root.get(const GetOptions(source: Source.server));
      await profile.get(const GetOptions(source: Source.server));
      for (final name in ['books', 'reviews', 'bookNotes', 'savedQuotes']) {
        await root.collection(name).limit(1).get(const GetOptions(source: Source.server));
      }
      checkUser();
      deletionStarted = true;
      // 매번 남아 있는 첫 묶음을 읽으므로 일부 삭제 후 재시도해도 안전합니다.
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
      // 다른 기기의 쓰기가 관찰되면 계정을 먼저 지우지 않습니다.
      for (final name in ['books', 'reviews', 'bookNotes', 'savedQuotes']) {
        final left = await root.collection(name).limit(1)
          .get(const GetOptions(source: Source.server));
        if (left.docs.isNotEmpty) {
          throw const AccountDeletionException('다른 기기에서 새 기록이 저장됐어요. 다른 기기를 닫고 탈퇴를 다시 시도해 주세요.');
        }
      }
      checkUser();
      await user.delete();
      // 계정 삭제 성공 뒤 로컬 정리 실패를 탈퇴 실패로 표시하지 않습니다.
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
