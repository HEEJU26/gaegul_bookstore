import 'dart:async';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/library/shelf_repository.dart';
import 'package:gaegulbook/features/recipe/recipe_page.dart';
import 'package:gaegulbook/features/recommendation/book_recommendation_page.dart';
import 'package:gaegulbook/features/recommendation/recommendation_api.dart';
import 'package:gaegulbook/features/recommendation/reference_recommendation_data.dart';

/// 작성: 2026-12-01 15:45 · 박건준
/// 클래스: _FakeUser
/// 목적: 테스트용 로그인 사용자. `uid`만 쓴다.
class _FakeUser implements User {
  /// 작성: 2026-12-01 15:45 · 박건준
  /// 함수: _FakeUser
  /// 목적: 사용자 id로 가짜 사용자를 만든다.
  /// 인자: uid — 사용자 id
  _FakeUser(this.uid);
  @override
  final String uid;

  /// 작성: 2026-12-01 15:45 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-01 15:45 · 박건준
/// 클래스: _FakeAuth
/// 목적: 테스트용 Firebase 로그인. `currentUser`만 쓴다.
class _FakeAuth implements FirebaseAuth {
  /// 작성: 2026-12-01 15:45 · 박건준
  /// 함수: _FakeAuth
  /// 목적: 로그인한 사용자를 정해 가짜 로그인을 만든다.
  /// 인자: currentUser — 로그인한 사용자
  _FakeAuth(this.currentUser);
  @override
  final User? currentUser;

  /// 작성: 2026-12-01 15:45 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-01 15:45 · 박건준
/// 수정: 2026-12-09 19:39 · 박건준
/// 함수: main
/// 목적: 추천 이유 시트의 버튼 3개(서재에 담기·이미 읽었어요·이 책 말고),
///       이미 읽었어요의 등록 선택, 레시피 칩 → 단계 표시 → 결과, 서버 요청
///       모양과 응답 읽기, 특별판 표시(13단계)를 확인한다. 책 정보는
///       테스트용이다.
void main() {
  const isbn = '9788936456788';
  RecommendedBook item({bool seen = false, String? edition}) => RecommendedBook(bookKey: isbn,
    reason: '마음을 들여다보는 이야기라서', seenBefore: seen, editionLabel: edition, book: const ShelfBook(id: isbn, title: '아몬드', author: '손원평', cover: '', publisher: '창비',
      contents: '카카오 책 소개(화면 표시용)'));

  group('추천 이유 시트', () {
    late FakeFirebaseFirestore db;
    late _FakeAuth auth;
    RecommendationReaction? picked;

    setUp(() async {
      db = FakeFirebaseFirestore();
      auth = _FakeAuth(_FakeUser('u1'));
      picked = null;
      await db.doc('users/u1/recommendations/rec1').set({'mode': 'taste', 'reactions': <String, dynamic>{}});
    });

    Future<void> open(WidgetTester tester, {bool seen = false, String? edition}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () async {
          picked = await showRecommendationBookSheet(context, uid: 'u1', recommendationId: 'rec1', item: item(seen: seen, edition: edition),
            referenceTitle: '채식주의자', repository: RecommendationRepository(firestore: db, auth: auth),
            shelf: ShelfRepository(firestore: db, auth: auth));
        }, child: const Text('열기'))))));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    testWidgets('서재에 담기는 책장에 등록하고 반응 saved를 남긴다', (tester) async {
      await open(tester, seen: true);
      expect(find.text('개굴이가 추천한 이유'), findsOneWidget);
      expect(find.text('전에 추천했던 책'), findsOneWidget);
      expect(find.text('카카오 책 소개(화면 표시용)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sheet-save')));
      await tester.pumpAndSettle();
      expect(picked, RecommendationReaction.saved);
      expect((await db.doc('users/u1/books/${item().book.documentId}').get()).data()?['status'], 'reading');
      expect((await db.doc('users/u1/recommendations/rec1').get()).data()?['reactions'], {isbn: 'saved'});
    });

    testWidgets('특별판으로 고른 책은 시트에 판 이름을 작게 보인다', (tester) async {
      await open(tester, edition: '리커버판');
      expect(find.byKey(const ValueKey('reason-edition')), findsOneWidget);
      expect(find.text('리커버판'), findsOneWidget);
    });

    testWidgets('이 책 말고는 반응 notThis와 "이 책 말고" 문서를 남긴다', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('sheet-not-this')));
      await tester.pumpAndSettle();
      expect(picked, RecommendationReaction.notThis);
      expect((await db.doc('users/u1/recommendationBlocks/$isbn').get()).data(), containsPair('title', '아몬드'));
      expect((await db.doc('users/u1/recommendations/rec1').get()).data()?['reactions'], {isbn: 'notThis'});
    });

    testWidgets('이미 읽었어요는 등록할지 묻고, 등록하면 다 읽은 책으로 넣는다', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('sheet-already-read')));
      await tester.pumpAndSettle();
      expect(find.text('다 읽은 책으로 등록할까?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('already-read-register')));
      await tester.pumpAndSettle();
      expect(picked, RecommendationReaction.alreadyRead);
      expect((await db.doc('users/u1/books/${item().book.documentId}').get()).data()?['status'], 'completed');
      expect((await db.doc('users/u1/recommendations/rec1').get()).data()?['reactions'], {isbn: 'alreadyRead'});
    });

    testWidgets('이미 읽었어요에서 기록만 고르면 책장에 넣지 않는다', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('sheet-already-read')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('기록만 할게'));
      await tester.pumpAndSettle();
      expect(picked, RecommendationReaction.alreadyRead);
      expect((await db.doc('users/u1/books/${item().book.documentId}').get()).exists, isFalse);
    });
  });

  testWidgets('레시피: 칩을 고르면 다음이 켜지고, 만드는 중 단계를 보여 준 뒤 결과를 그린다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final reply = Completer<Map<String, dynamic>>();
    Map<String, dynamic>? sent;
    final api = RecommendationApi(call: (data, requestId) { sent = data; return reply.future; });
    await tester.pumpWidget(MaterialApp(home: RecipePage(uid: 'u1', api: api,
      loadRecent: (_) async => const [RecipeRecentBook('b_veg', '채식주의자')])));
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('recipe-next'));
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('recipe-chip-채식주의자')));
    await tester.tap(find.byKey(const ValueKey('recipe-chip-소설')));
    await tester.tap(find.byKey(const ValueKey('recipe-chip-감성')));
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tester.tap(next);
    await tester.pump();
    expect(find.text('레시피 만드는 중이야'), findsOneWidget);
    expect(find.bySemanticsLabel('후보 책 찾는 중, 진행 중'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.bySemanticsLabel('재료와 맞춰 보는 중, 진행 중'), findsOneWidget);
    expect(sent, {'mode': 'recipe', 'excludeKeys': <String>[], 'chips': {'recentBookIds': ['b_veg'], 'kinds': ['소설'],
      'moods': ['감성'], 'reasons': <String>[], 'length': '보통'}});
    reply.complete({'id': 'rec9', 'books': [{'bookKey': isbn, 'isbn': isbn, 'title': '아몬드', 'authors': ['손원평'],
      'reason': '감성 재료랑 잘 맞아', 'source': 'ai', 'seenBefore': true, 'thumbnail': '', 'contents': '',
      'edition': 'special', 'editionLabel': '큰글자판'}]});
    await tester.pumpAndSettle();
    expect(find.text('개굴이 레시피 완성!'), findsOneWidget);
    expect(find.text('아몬드'), findsWidgets); // 제목과 표지 대체 그림
    expect(find.text('감성 재료랑 잘 맞아'), findsOneWidget);
    expect(find.text('전에 추천했던 책'), findsOneWidget);
    expect(find.text('큰글자판'), findsOneWidget);
  });

  test('특별판 표시는 edition이 special일 때만 읽는다', () {
    expect(RecommendedBook.fromJson({'bookKey': isbn, 'title': '아몬드', 'edition': 'special',
      'editionLabel': '기념판'}).editionLabel, '기념판');
    expect(RecommendedBook.fromJson({'bookKey': isbn, 'title': '아몬드', 'editionLabel': '기념판'}).editionLabel, isNull);
    expect(RecommendedBook.fromJson({'bookKey': isbn, 'title': '아몬드'}).editionLabel, isNull);
  });

  test('취향 저격 요청: 서재 책은 문서 id만, 검색으로 고른 책은 제목·저자·ISBN을 보낸다', () async {
    final sent = <Map<String, dynamic>>[];
    final api = RecommendationApi(call: (data, requestId) async { sent.add(data); return {'id': 'r', 'books': []}; });
    const base = ShelfBook(id: '9788936433598', title: '채식주의자', author: '한강', cover: '', publisher: '');
    await api.taste(base: base, baseBookId: 'b_veg', sameAuthor: false, requestId: 'x');
    await api.taste(base: base, sameAuthor: true, excludeKeys: [isbn], requestId: 'y');
    expect(sent[0], {'mode': 'taste', 'tab': 'similar', 'excludeKeys': <String>[], 'baseBookId': 'b_veg'});
    expect(sent[1], {'mode': 'taste', 'tab': 'sameAuthor', 'excludeKeys': [isbn],
      'base': {'title': '채식주의자', 'author': '한강', 'isbn': '9788936433598'}});
  });

  test('기준 책 후보는 다 읽은 책(완독 최근순) 다음에 읽는 중인 책, 최대 3권', () {
    ReferenceShelfEntry e(String id, {bool done = false, int day = 1}) => ReferenceShelfEntry(documentId: id,
      book: ShelfBook(id: id, title: id, author: '저자', cover: '', publisher: ''), completed: done,
      completedAt: done ? DateTime(2026, 11, day) : null, registeredAt: DateTime(2026, 10, day));
    final picked = recentRecommendationEntries([e('읽는중1', day: 5), e('완독옛', done: true, day: 2),
      e('완독새', done: true, day: 20), e('읽는중2', day: 9)]);
    expect(picked.map((p) => p.documentId), ['완독새', '완독옛', '읽는중2']);
  });
}
