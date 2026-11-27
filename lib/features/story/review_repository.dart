import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'review_version.dart';

class ReviewRepository {
  ReviewRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  void _owner(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
    }
  }

  /// 화면에서 확인한 버전만 삭제합니다. 책/다른 독후감은 쓰거나 삭제하지 않습니다.
  /// 트랜잭션은 오프라인에서 실패하므로 서버 확인 전 삭제 완료를 표시하지 않습니다.
  Future<void> delete({required String uid, required String reviewId,
    required ReviewVersion expected}) async {
    _owner(uid);
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(reviewId)) {
      throw StateError('독후감 연결 정보를 확인해 주세요.');
    }
    final ref = _db.collection('readingUsers').doc(uid).collection('reviews').doc(reviewId);
    await _db.runTransaction<void>((tx) async {
      _owner(uid);
      final snap = await tx.get(ref);
      if (!snap.exists) return; // 같은 삭제 요청을 다시 눌러도 성공으로 처리
      expected.requireUnchanged(snap.data());
      _owner(uid);
      tx.delete(ref);
    });
  }
}
