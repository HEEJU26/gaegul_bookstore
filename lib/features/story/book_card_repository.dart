import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/data/firestore_paths.dart';

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: BookCardRepository
/// 목적: 책 카드(`users/{uid}/bookCards/{bookKey}`) 저장소. 카드와 고친 글은
///       서버(`buildCard`)가 새 판으로 쓰고, 앱은 읽기·지우기와 표시 필드
///       (형광펜·꾸미기·섹션 표시)만 고친다. 이전 판(`versions`)은 읽기만.
///       - 지우면 서버 트리거가 이전 판과 기억을 지운다. 하루 카드는 남는다
/// 근거: 기획 — 09단계 결정 "데이터", "편집(앱이 쓰는 필드)"
class BookCardRepository {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: BookCardRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  ///       auth — Firebase 로그인. 테스트에서 바꿔 넣을 때만 넘긴다
  BookCardRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: cards
  /// 목적: 사용자의 책 카드 모음 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  CollectionReference<Map<String, dynamic>> cards(String uid) =>
      FirestorePaths.userCollection(uid, FirestorePaths.bookCards, _db);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: card
  /// 목적: 책 카드 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       bookKey — 책 카드 키(ISBN, 없으면 `book:{bookId}`)
  DocumentReference<Map<String, dynamic>> card(String uid, String bookKey) => cards(uid).doc(bookKey);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: versions
  /// 목적: 책 카드 이전 판 목록(최신 판부터).
  /// 인자: uid — 사용자 id
  ///       bookKey — 책 카드 키
  Query<Map<String, dynamic>> versions(String uid, String bookKey) =>
      FirestorePaths.child(card(uid, bookKey), FirestorePaths.versions).orderBy('version', descending: true);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: saveDisplay
  /// 목적: 표시 필드를 저장한다(형광펜·꾸미기·섹션 표시).
  /// 인자: uid — 사용자 id
  ///       bookKey — 책 카드 키
  ///       highlights — 형광펜 표시
  ///       style — 카드 꾸미기
  ///       sectionVisibility — 섹션 이름 → 보이기
  Future<void> saveDisplay(String uid, String bookKey, {required List<Map<String, dynamic>> highlights,
      required Map<String, dynamic> style, required Map<String, bool> sectionVisibility}) async {
    if (_auth.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
    await card(uid, bookKey).update({'highlights': highlights, 'style': style,
      'sectionVisibility': sectionVisibility, 'updatedAt': FieldValue.serverTimestamp()});
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: delete
  /// 목적: 책 카드를 지운다(서버가 이전 판·기억을 함께 지운다).
  /// 인자: uid — 사용자 id
  ///       bookKey — 책 카드 키
  Future<void> delete(String uid, String bookKey) async {
    if (_auth.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
    await card(uid, bookKey).delete();
  }
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 함수: bookKeyOf
/// 목적: 서재 책으로 책 카드 키를 만든다(서버 `bookKeyOf`와 같은 규칙).
/// 인자: bookId — 서재 책 문서 id
///       isbn — 서재 책의 ISBN(`books/{id}.bookId`). 13자리 숫자가 아니면
///       `book:{bookId}`
String bookKeyOf(String bookId, Object? isbn) =>
    isbn is String && RegExp(r'^\d{13}$').hasMatch(isbn) ? isbn : 'book:$bookId';
