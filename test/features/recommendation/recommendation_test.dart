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
/// 수정: 2026-12-14 09:30 · 박건준
/// 함수: main
/// 목적: 추천 이유 시트의 버튼 3개(서재에 담기·이미 읽었어요·이 책 말고),
///       이미 읽었어요의 등록 선택, 오늘의 메뉴 고르기 → 막대 로딩 → 결과(15e),
///       레시피 결과의 취향 저격 구성(15d), 서버 요청 모양과 응답 읽기, 특별판
///       표시(13단계)를 확인한다. 책 정보는 테스트용이다.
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
      expect(find.text('다 읽은 책으로 등록할까요?'), findsOneWidget);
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
      await tester.tap(find.text('기록만 할게요'));
      await tester.pumpAndSettle();
      expect(picked, RecommendationReaction.alreadyRead);
      expect((await db.doc('users/u1/books/${item().book.documentId}').get()).exists, isFalse);
    });
  });

  testWidgets('레시피: 칩을 고르면 [책 추천받기]가 켜지고, 막대 로딩·단계 안내 뒤 결과를 그린다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final reply = Completer<Map<String, dynamic>>();
    Map<String, dynamic>? sent;
    final api = RecommendationApi(call: (data, requestId) { sent = data; return reply.future; });
    await tester.pumpWidget(MaterialApp(home: RecipePage(uid: 'u1', api: api,
      loadRecent: (_) async => const [RecipeRecentBook('b_veg', '채식주의자')], loadName: (_) async => '개굴')));
    await tester.pumpAndSettle();
    // 고르기 화면: 취향 저격과 같은 머리, 회색 안내, [책 추천받기]
    expect(find.text('개굴님의 오늘 기분에 맞는\n책을 골라 드려요', findRichText: true), findsOneWidget);
    expect(find.text('책 종류 하나와 분위기·읽고 싶은 이유 중 하나 이상을 골라 주세요.'), findsOneWidget);
    expect(find.text('AI 도서 레시피 🍳'), findsNothing);
    expect(find.text('책 추천받기'), findsOneWidget);
    final next = find.byKey(const ValueKey('recipe-next'));
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('recipe-chip-채식주의자')));
    await tester.tap(find.byKey(const ValueKey('recipe-chip-소설')));
    await tester.tap(find.byKey(const ValueKey('recipe-chip-감성')));
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tester.tap(next);
    await tester.pump();
    // 만드는 중: 개굴이 그림 없는 막대 로딩, 안내가 시간에 따라 바뀐다
    expect(find.text('개굴이가 책을\n고르고 있어요'), findsOneWidget);
    expect(find.byKey(const ValueKey('loading-progress-bar')), findsOneWidget);
    expect(find.text('후보 책 찾는 중 · · ·'), findsOneWidget);
    expect(find.text('레시피 만드는 중이야'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text('재료와 맞춰 보는 중 · · ·'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text('추천 이유 쓰는 중 · · ·'), findsOneWidget);
    expect(sent, {'mode': 'recipe', 'excludeKeys': <String>[], 'chips': {'recentBookIds': ['b_veg'], 'kinds': ['소설'],
      'moods': ['감성'], 'reasons': <String>[], 'length': '보통'}});
    reply.complete({'id': 'rec9', 'books': [{'bookKey': isbn, 'isbn': isbn, 'title': '아몬드', 'authors': ['손원평'],
      'reason': '감성 재료랑 잘 맞아', 'source': 'ai', 'seenBefore': true, 'thumbnail': '', 'contents': '',
      'edition': 'special', 'editionLabel': '큰글자판'}]});
    // 결과가 와도 막대를 끝까지 채운 뒤에 넘긴다
    await tester.pump();
    expect(find.byKey(const ValueKey('recipe-waiting')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recipe-waiting')), findsNothing);
    expect(find.text('개굴님의 오늘 메뉴로\n고른 책이에요', findRichText: true), findsOneWidget);
    expect(find.text('개굴이 레시피 완성!'), findsNothing);
    // 고른 재료는 읽기 전용 칩(최근 읽은 책 제목 포함)
    final ingredients = find.byKey(const ValueKey('recipe-ingredients'));
    for (final c in ['채식주의자', '소설', '감성', '보통']) {
      expect(find.descendant(of: ingredients, matching: find.text(c)), findsOneWidget);
    }
    expect(find.text('아몬드'), findsWidgets); // 제목과 표지 대체 그림
    expect(find.text('감성 재료랑 잘 맞아'), findsOneWidget);
    expect(find.text('전에 추천했던 책'), findsOneWidget);
    expect(find.text('큰글자판'), findsOneWidget);
  });

  group('레시피 결과: 취향 저격과 같은 구성(15d)', () {
    late FakeFirebaseFirestore db;
    late _FakeAuth auth;

    setUp(() async {
      db = FakeFirebaseFirestore();
      auth = _FakeAuth(_FakeUser('u1'));
      await db.doc('users/u1/recommendations/rec9').set({'mode': 'recipe', 'reactions': <String, dynamic>{}});
    });

    Map<String, dynamic> book(String isbn13, String title, {List<String> tags = const [], bool seen = false,
        String? edition}) => {'bookKey': isbn13, 'isbn': isbn13, 'title': title, 'authors': ['$title 작가'],
      'reason': '$title 추천 이유', 'source': 'ai', 'seenBefore': seen, 'thumbnail': '', 'contents': '',
      'tags': tags, if (edition != null) 'edition': 'special', 'editionLabel': ?edition};

    Future<void> cook(WidgetTester tester, List<Map<String, dynamic>> books) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final api = RecommendationApi(call: (data, requestId) async => {'id': 'rec9', 'books': books});
      await tester.pumpWidget(MaterialApp(home: RecipePage(uid: 'u1', api: api, loadRecent: (_) async => const [],
        loadName: (_) async => '개굴', shelf: ShelfRepository(firestore: db, auth: auth),
        reactions: RecommendationRepository(firestore: db, auth: auth))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recipe-chip-소설')));
      await tester.tap(find.byKey(const ValueKey('recipe-chip-감성')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('recipe-next')));
      await tester.pumpAndSettle();
    }

    testWidgets('첫 책은 대표 카드(이유·#주제·특별판·전에 추천), 나머지는 "○○님을 위한 도서 추천 리스트" 3열', (tester) async {
      await cook(tester, [
        book('9788936456788', '아몬드', tags: ['성장', '공감'], seen: true, edition: '리커버판'),
        book('9788937460449', '데미안'), book('9788954651134', '파친코'), book('9788932917245', '변신'),
      ]);
      expect(find.text('개굴님의 오늘 메뉴로\n고른 책이에요', findRichText: true), findsOneWidget);
      expect(find.text('감성'), findsWidgets); // 고른 재료 칩
      final featured = find.byKey(const ValueKey('recipe-featured'));
      expect(featured, findsOneWidget);
      expect(find.descendant(of: featured, matching: find.text('아몬드 추천 이유')), findsOneWidget);
      final tags = find.byKey(const ValueKey('recommend-featured-tags'));
      for (final t in ['#성장', '#공감', '리커버판', '전에 추천했던 책']) {
        expect(find.descendant(of: tags, matching: find.text(t)), findsOneWidget);
      }
      expect(find.text('개굴님을 위한 도서 추천 리스트'), findsOneWidget);
      for (final key in ['9788937460449', '9788954651134', '9788932917245']) {
        expect(find.byKey(ValueKey('recommend-book-$key')), findsOneWidget);
      }
      // 대표 책은 리스트에 다시 나오지 않고, 리스트는 한 줄 3열이다
      expect(find.byKey(const ValueKey('recommend-book-9788936456788')), findsNothing);
      final y = {for (final key in ['9788937460449', '9788954651134', '9788932917245'])
        tester.getTopLeft(find.byKey(ValueKey('recommend-book-$key'))).dy};
      expect(y.length, 1);
      expect(find.text('데미안 추천 이유'), findsNothing); // 리스트는 표지·제목·저자만
      expect(find.byKey(const ValueKey('recipe-more')), findsOneWidget);
      expect(find.byKey(const ValueKey('recipe-again')), findsOneWidget);
      // 리스트 책을 누르면 추천 이유 시트
      await tester.tap(find.byKey(const ValueKey('recommend-book-9788954651134')));
      await tester.pumpAndSettle();
      expect(find.text('개굴이가 추천한 이유'), findsOneWidget);
      expect(find.text('파친코 추천 이유'), findsOneWidget);
    });

    testWidgets('대표 카드 [책 등록하기]는 책장에 등록하고 반응 saved를 남긴다', (tester) async {
      await cook(tester, [book('9788936456788', '아몬드')]);
      await tester.tap(find.byKey(const ValueKey('recommend-featured-register')));
      await tester.pumpAndSettle();
      expect(find.text('✓ 책장에 있어요'), findsOneWidget);
      expect((await db.collection('users/u1/books').get()).docs.single.data()['title'], '아몬드');
      expect((await db.doc('users/u1/recommendations/rec9').get()).data()?['reactions'], {'9788936456788': 'saved'});
    });

    testWidgets('1권이면 대표 카드만 있고 리스트 제목이 없다. 태그가 없으면 태그 줄도 없다', (tester) async {
      await cook(tester, [book('9788936456788', '아몬드')]);
      expect(find.byKey(const ValueKey('recipe-featured')), findsOneWidget);
      expect(find.byKey(const ValueKey('recipe-list-title')), findsNothing);
      expect(find.byKey(const ValueKey('recommend-featured-tags')), findsNothing);
      expect(find.byKey(const ValueKey('recipe-more')), findsOneWidget);
    });

    testWidgets('0권이면 대표 카드 없이 빈 안내를 보여 준다', (tester) async {
      await cook(tester, const []);
      expect(find.byKey(const ValueKey('recipe-featured')), findsNothing);
      expect(find.byKey(const ValueKey('recipe-list-title')), findsNothing);
      expect(find.text('이번 재료로는 딱 맞는 책을 찾지 못했어요. 다른 책을 추천받아 볼까요?'), findsOneWidget);
      expect(find.byKey(const ValueKey('recipe-more')), findsOneWidget);
    });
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
