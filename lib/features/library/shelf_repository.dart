import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'kakao_book_api.dart';
import '../../core/data/firestore_paths.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 16:22 · 박건준
/// 클래스: ShelfRepository
/// 목적: 서재 책을 `users/{uid}/books`에 저장한다. 카카오 검색 결과
///       전체는 저장하지 않고 고른 책 한 권의 정보만 쓴다.
class ShelfRepository {
  /// 작성: 기존 개발팀
  /// 함수: ShelfRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  ///       auth — Firebase 로그인. 테스트에서 바꿔 넣을 때만 넘긴다
  ShelfRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 16:22 · 박건준
  /// 함수: books
  /// 목적: 사용자의 서재 책 모음 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  /// 반환: `users/{uid}/books` 모음
  CollectionReference<Map<String, dynamic>> books(String uid) =>
      FirestorePaths.userCollection(uid, FirestorePaths.books, _db);

  /// 작성: 기존 개발팀
  /// 함수: _checkOwner
  /// 목적: 로그인 계정이 이 사용자인지 확인한다.
  /// 인자: uid — 기대하는 사용자 id
  /// 반환: 없음. 다르면 `StateError`
  void _checkOwner(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('로그인 계정이 바뀌었어요. 홈으로 돌아가 다시 로그인해 주세요.');
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 16:22 · 박건준
  /// 함수: register
  /// 목적: 책을 서재에 등록한다. 트랜잭션으로 문서가 이미 있는지 보고, 없을
  ///       때만 `users/{uid}/books/{documentId}`에 책 정보·`reading`
  ///       상태·등록 시각·새 `reviewId`를 쓴다. 이미 있으면 완독·대화 정보를
  ///       그대로 둔다.
  /// 인자: uid — 사용자 id
  ///       book — 등록할 책
  /// 반환: 새로 등록했으면 true, 이미 있던 책이면 false. 제목이 비면 `StateError`
  Future<bool> register(String uid, ShelfBook book) async {
    _checkOwner(uid);
    if (book.title.trim().isEmpty) throw StateError('책 제목이 비어 있어요.');
    final ref = books(uid).doc(book.documentId);
    final reviewId = FirestorePaths.userCollection(uid, FirestorePaths.reviews, _db).doc().id;
    return _db.runTransaction<bool>((tx) async {
      _checkOwner(uid);
      final existing = await tx.get(ref);
      if (existing.exists) return false;
      _checkOwner(uid);
      tx.set(ref, {
        ...book.toMap(),
        'status': 'reading',
        'registeredAt': FieldValue.serverTimestamp(),
        'completedAt': null,
        'reviewId': reviewId,
      });
      return true;
    });
  }

  /// 작성: 기존 개발팀
  /// 함수: complete
  /// 목적: 책을 다 읽음으로 바꾼다. 트랜잭션으로 `reading`이면 `completed`와
  ///       완독 시각을 쓰고, 이미 `completed`면 그대로 둔다. 같은 책을 다시
  ///       열어도 처음 만든 `reviewId`를 계속 쓴다.
  /// 인자: uid — 사용자 id
  ///       bookId — `books` 문서 id
  /// 반환: 상태를 `completed`로 바꾼 책 문서 값. 문서·`reviewId`가 없거나
  ///       상태가 이상하면 `StateError`
  Future<Map<String, dynamic>> complete(String uid, String bookId) async {
    _checkOwner(uid);
    final ref = books(uid).doc(bookId);
    return _db.runTransaction<Map<String, dynamic>>((tx) async {
      _checkOwner(uid);
      final snap = await tx.get(ref);
      final book = snap.data();
      if (book == null) throw StateError('등록한 책을 찾지 못했어요.');
      if (book['reviewId'] is! String || (book['reviewId'] as String).isEmpty) {
        throw StateError('이 책에 대화 연결 정보가 없어요. 해당 books 문서의 reviewId를 확인해 주세요.');
      }
      if (book['status'] == 'reading') {
        _checkOwner(uid);
        tx.update(ref, {'status': 'completed', 'completedAt': FieldValue.serverTimestamp()});
      } else if (book['status'] != 'completed') {
        throw StateError('책의 독서 상태를 확인해 주세요.');
      }
      return {...book, 'status': 'completed'};
    });
  }
}
