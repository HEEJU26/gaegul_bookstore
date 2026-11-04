import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'kakao_book_api.dart';

/// 사용자 UID 아래에 책을 저장합니다. 검색 결과 전체는 저장하지 않습니다.
class ShelfRepository {
  ShelfRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> books(String uid) =>
      _db.collection('readingUsers').doc(uid).collection('books');

  void _checkOwner(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('로그인 계정이 바뀌었어요. 홈으로 돌아가 다시 로그인해 주세요.');
    }
  }

  /// true: 새 책, false: 이미 등록된 책. 기존 완독/대화 정보는 보존합니다.
  Future<bool> register(String uid, ShelfBook book) async {
    _checkOwner(uid);
    if (book.title.trim().isEmpty) throw StateError('책 제목이 비어 있어요.');
    final ref = books(uid).doc(book.documentId);
    final reviewId = _db.collection('readingUsers').doc(uid).collection('reviews').doc().id;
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

  /// 같은 책을 다시 열어도 처음 만든 reviewId를 계속 사용합니다.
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
