import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/data/book_notes_repository.dart';
import 'package:gaegulbook/core/data/firestore_paths.dart';
import 'package:gaegulbook/core/data/session_repository.dart';
import 'package:gaegulbook/core/data/user_repository.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/library/shelf_repository.dart';
import 'package:gaegulbook/features/story/book_card_repository.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';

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
/// 수정: 2026-12-09 12:02 · 박건준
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
    // 09단계부터 책에 이야기 id를 두지 않는다
    expect(docs.docs.single.data().containsKey('reviewId'), isFalse);
  });

  test('다른 사용자로는 책을 등록하지 못한다', () async {
    final shelf = ShelfRepository(firestore: db, auth: auth);
    const book = ShelfBook(id: 'x', title: '책', author: '저자', cover: '', publisher: '');
    expect(() => shelf.register('someone-else', book), throwsStateError);
  });

  test('하루 카드는 편집 필드만 저장하고, 책 카드 키는 ISBN(없으면 book:{id})이다', () async {
    final entries = DailyEntryRepository(firestore: db, auth: auth);
    expect(entries.entry('u1', '20261102_b1').path, 'users/u1/dailyEntries/20261102_b1');
    await entries.entry('u1', '20261102_b1').set({'status': 'ready', 'oneLine': '한 줄', 'body': '본문', 'revision': 1});
    await entries.saveEdits('u1', '20261102_b1', highlights: [{'start': 0, 'end': 1, 'color': 0}],
        style: {'background': 'cream'}, oneLine: '고친 한 줄', body: '고친 본문');
    final saved = (await entries.entry('u1', '20261102_b1').get()).data()!;
    expect(saved, containsPair('oneLine', '고친 한 줄'));
    expect(saved, containsPair('revision', 1));
    expect(() => entries.saveEdits('someone-else', '20261102_b1', highlights: const [], style: const {},
        oneLine: 'x', body: 'y'), throwsStateError);
    final cards = BookCardRepository(firestore: db, auth: auth);
    expect(cards.card('u1', '9788936433598').path, 'users/u1/bookCards/9788936433598');
    expect(bookKeyOf('b1', '9788936433598'), '9788936433598');
    expect(bookKeyOf('b1', 'kakao:123'), 'book:b1');
  });

  test('프로필 사진은 users/{uid} 문서의 가입 정보를 지우지 않고 합쳐 쓴다', () async {
    await db.doc('users/u1').set({'nickname': '개굴', 'completed': true});
    await UserRepository(firestore: db).saveAvatar('u1', 'AAAA');
    final data = (await db.doc('users/u1').get()).data()!;
    expect(data['nickname'], '개굴');
    expect(data['completed'], isTrue);
    expect(data['avatarBase64'], 'AAAA');
  });

  test('이야기 수는 그 책 daily 세션의 서로 다른 날짜 수다(같은 날 2번은 1, 마무리·다른 책은 빼고)', () async {
    final sessions = db.collection('users').doc('u1').collection('sessions');
    await sessions.doc('s1').set({'bookId': 'b1', 'mode': 'daily', 'date': '2026-12-01'});
    await sessions.doc('s2').set({'bookId': 'b1', 'mode': 'daily', 'date': '2026-12-01'});
    await sessions.doc('s3').set({'bookId': 'b1', 'mode': 'daily', 'date': '2026-12-03'});
    await sessions.doc('s4').set({'bookId': 'b1', 'mode': 'completion', 'date': '2026-12-05'});
    await sessions.doc('s5').set({'bookId': 'b2', 'mode': 'daily', 'date': '2026-12-04'});
    final repo = SessionRepository(firestore: db);
    expect(await repo.storyCount('u1', 'b1'), 2);
    expect(await repo.storyCount('u1', 'b2'), 1);
    expect(await repo.storyCount('u1', 'none'), 0);
    // 대화 화면의 "N번째 이야기": 그 세션 날짜까지만 센다
    expect(await repo.storyCount('u1', 'b1', upTo: '2026-12-01'), 1);
    expect(await repo.storyCount('u1', 'b1', upTo: '2026-12-03'), 2);
  });

  test('이야기 수 구독은 대화를 새로 시작하면(세션이 생기면) 바로 새 값을 보낸다', () async {
    final sessions = db.collection('users').doc('u1').collection('sessions');
    await sessions.doc('s1').set({'bookId': 'b1', 'mode': 'daily', 'date': '2026-12-01'});
    final counts = <int>[];
    final sub = SessionRepository(firestore: db).watchStoryCount('u1', 'b1').listen(counts.add);
    await pumpEventQueue();
    await sessions.doc('s2').set({'bookId': 'b1', 'mode': 'daily', 'date': '2026-12-02'});
    await pumpEventQueue();
    await sub.cancel();
    expect(counts.first, 1);
    expect(counts.last, 2);
  });
}
