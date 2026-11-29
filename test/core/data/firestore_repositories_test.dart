import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/data/book_notes_repository.dart';
import 'package:gaegulbook/core/data/firestore_paths.dart';
import 'package:gaegulbook/core/data/user_repository.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/library/shelf_repository.dart';
import 'package:gaegulbook/features/story/review_repository.dart';
import 'package:gaegulbook/features/story/review_version.dart';

/// 작성: 2026-11-29 16:20 · 박건준
/// 클래스: _FakeUser
/// 목적: 테스트용 로그인 사용자. `uid`만 쓴다.
class _FakeUser implements User {
  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: _FakeUser
  /// 목적: 사용자 id로 가짜 사용자를 만든다.
  /// 인자: uid — 사용자 id
  _FakeUser(this.uid);
  @override
  final String uid;

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-11-29 16:20 · 박건준
/// 클래스: _FakeAuth
/// 목적: 테스트용 Firebase 로그인. `currentUser`만 쓴다.
class _FakeAuth implements FirebaseAuth {
  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: _FakeAuth
  /// 목적: 로그인한 사용자를 정해 가짜 로그인을 만든다.
  /// 인자: currentUser — 로그인한 사용자. 로그아웃이면 null
  _FakeAuth(this.currentUser);
  @override
  final User? currentUser;

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-11-29 16:20 · 박건준
/// 함수: main
/// 목적: Firestore 경로와 저장소가 `users/{uid}` 아래를 쓰는지 확인한다.
void main() {
  late FakeFirebaseFirestore db;
  final auth = _FakeAuth(_FakeUser('u1'));
  setUp(() => db = FakeFirebaseFirestore());

  test('경로는 모두 users/{uid} 아래이고 책 배경 자료만 최상위에 있다', () {
    expect(FirestorePaths.user('u1', db).path, 'users/u1');
    expect(FirestorePaths.userCollection('u1', FirestorePaths.books, db).path, 'users/u1/books');
    expect(BookNotesRepository(firestore: db).sessions('u1', 'b1').path,
        'users/u1/bookNotes/b1/sessions');
    expect(BookNotesRepository(firestore: db).predictions('u1', 'b1').path,
        'users/u1/bookNotes/b1/predictions');
    expect(FirestorePaths.bookDossier('b1', db).path, 'bookDossiers/b1');
    expect(FirestorePaths.newId('u1', db), hasLength(20));
  });

  test('책을 등록하면 users/{uid}/books에 쓰고 같은 책은 다시 쓰지 않는다', () async {
    final shelf = ShelfRepository(firestore: db, auth: auth);
    const book = ShelfBook(id: '9788937460449', title: '어린 왕자', author: '생텍쥐페리',
        cover: '', publisher: '민음사');
    expect(await shelf.register('u1', book), isTrue);
    expect(await shelf.register('u1', book), isFalse);
    final docs = await db.collection('users').doc('u1').collection('books').get();
    expect(docs.docs.single.data()['title'], '어린 왕자');
    expect(docs.docs.single.data()['status'], 'reading');
    expect(docs.docs.single.data()['reviewId'], isA<String>());
  });

  test('다른 사용자로는 책을 등록하지 못한다', () async {
    final shelf = ShelfRepository(firestore: db, auth: auth);
    const book = ShelfBook(id: 'x', title: '책', author: '저자', cover: '', publisher: '');
    expect(() => shelf.register('someone-else', book), throwsStateError);
  });

  test('이야기는 화면이 읽은 버전일 때만 users/{uid}/reviews에서 지운다', () async {
    final reviews = ReviewRepository(firestore: db, auth: auth);
    final created = Timestamp.fromMillisecondsSinceEpoch(1000);
    await reviews.reviews('u1').doc('r1').set({'revision': 2, 'createdAt': created});
    await expectLater(reviews.delete(uid: 'u1', reviewId: 'r1',
        expected: ReviewVersion(revision: 1, createdAt: created)), throwsStateError);
    await reviews.delete(uid: 'u1', reviewId: 'r1',
        expected: ReviewVersion(revision: 2, createdAt: created));
    expect((await db.doc('users/u1/reviews/r1').get()).exists, isFalse);
  });

  test('프로필 사진은 users/{uid} 문서의 가입 정보를 지우지 않고 합쳐 쓴다', () async {
    await db.doc('users/u1').set({'nickname': '개굴', 'completed': true});
    await UserRepository(firestore: db).saveAvatar('u1', 'AAAA');
    final data = (await db.doc('users/u1').get()).data()!;
    expect(data['nickname'], '개굴');
    expect(data['completed'], isTrue);
    expect(data['avatarBase64'], 'AAAA');
  });
}
