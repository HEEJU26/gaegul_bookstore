import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'review_version.dart';
import '../../core/data/firestore_paths.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 16:22 · 박건준
/// 클래스: ReviewRepository
/// 목적: 이야기 문서(`users/{uid}/reviews`) 위치를 돌려주고, 확인한 버전의
///       문서를 지운다.
class ReviewRepository {
  /// 작성: 기존 개발팀
  /// 함수: ReviewRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  ///       auth — Firebase 로그인. 테스트에서 바꿔 넣을 때만 넘긴다
  ReviewRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// 작성: 기존 개발팀
  /// 함수: _owner
  /// 목적: 로그인 계정이 이 사용자인지 확인한다.
  /// 인자: uid — 기대하는 사용자 id
  /// 반환: 없음. 다르면 `StateError`
  void _owner(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
    }
  }

  /// 작성: 2026-11-29 16:21 · 박건준
  /// 함수: reviews
  /// 목적: 사용자의 이야기 모음 위치를 돌려준다. `ReadingApi.reviews`에서
  ///       옮겨 왔다.
  /// 인자: uid — 사용자 id
  /// 반환: `users/{uid}/reviews` 모음
  CollectionReference<Map<String, dynamic>> reviews(String uid) =>
      FirestorePaths.userCollection(uid, FirestorePaths.reviews, _db);

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 16:22 · 박건준
  /// 함수: delete
  /// 목적: 화면에서 확인한 버전의 이야기 문서 하나만 트랜잭션으로 지운다. 책과
  ///       다른 이야기는 쓰거나 지우지 않는다. 트랜잭션은 오프라인에서 실패하므로
  ///       서버 확인 전에는 삭제 완료로 보이지 않는다.
  /// 인자: uid — 사용자 id
  ///       reviewId — 이야기 id(영문·숫자·`_`·`-` 128자 이하)
  ///       expected — 화면이 읽은 버전
  /// 반환: 없음. 이미 지워졌으면 성공으로 본다. 버전이 다르면 `StateError`
  Future<void> delete({required String uid, required String reviewId,
    required ReviewVersion expected}) async {
    _owner(uid);
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(reviewId)) {
      throw StateError('독후감 연결 정보를 확인해 주세요.');
    }
    final ref = reviews(uid).doc(reviewId);
    await _db.runTransaction<void>((tx) async {
      _owner(uid);
      final snap = await tx.get(ref);
      if (!snap.exists) return; // 같은 삭제 요청을 다시 눌러도 성공으로 처리한다
      expected.requireUnchanged(snap.data());
      _owner(uid);
      tx.delete(ref);
    });
  }
}
