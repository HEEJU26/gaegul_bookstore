import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_paths.dart';

/// 작성: 2026-11-29 16:20 · 박건준
/// 클래스: BookNotesRepository
/// 목적: 책 노트(`users/{uid}/bookNotes/{bookId}`)와 그 아래 모음(대화 연결
///       `sessions`, 다음 이야기 예상 `predictions`) 위치를 돌려준다.
class BookNotesRepository {
  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: BookNotesRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  BookNotesRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: note
  /// 목적: 책 노트 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  /// 반환: `users/{uid}/bookNotes/{bookId}` 문서
  DocumentReference<Map<String, dynamic>> note(String uid, String bookId) =>
      FirestorePaths.userCollection(uid, FirestorePaths.bookNotes, _db).doc(bookId);

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: sessions
  /// 목적: 그 책의 대화 연결 모음 위치를 돌려준다. 문서 id는 이야기 id다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  /// 반환: `users/{uid}/bookNotes/{bookId}/sessions` 모음
  CollectionReference<Map<String, dynamic>> sessions(String uid, String bookId) =>
      FirestorePaths.child(note(uid, bookId), FirestorePaths.sessions);

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: predictions
  /// 목적: 그 책의 다음 이야기 예상 모음 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  /// 반환: `users/{uid}/bookNotes/{bookId}/predictions` 모음
  CollectionReference<Map<String, dynamic>> predictions(String uid, String bookId) =>
      FirestorePaths.child(note(uid, bookId), FirestorePaths.predictions);
}
