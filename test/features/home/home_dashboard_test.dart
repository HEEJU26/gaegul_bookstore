import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/app/app_bottom_bar.dart';
import 'package:gaegulbook/app/app_tab.dart';
import 'package:gaegulbook/core/design/design_scale.dart';
import 'package:gaegulbook/features/archive/archive_records.dart';
import 'package:gaegulbook/features/home/first_book_home.dart';
import 'package:gaegulbook/features/home/home_dashboard.dart';
import 'package:gaegulbook/features/home/home_recommendation_cards.dart';

/// 작성: 2026-12-02 01:16 · 박건준
/// 수정: 2026-12-15 03:10 · 박건준
/// 함수: main
/// 목적: 홈(로고·인사말·지금 읽는 책과 이야기 수·내 책장 표지 3권·도서 추천
///       시트), 책이 없을 때의 홈, "최근 읽은 책" 기준을 확인한다. 기준 화면은
///       360×740(상태 표시줄 24·하단 탭 포함), 글자 배율 1.0이다.
void main() {
  late FakeFirebaseFirestore db;
  setUp(() => db = FakeFirebaseFirestore());

  /// 서재 책 n권(긴 제목 포함)을 넣고 문서를 돌려준다
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> books(int n) async {
    for (var i = 0; i < n; i++) {
      await db.doc('users/u1/books/b$i').set({'title': i == 0 ? '아주 긴 제목을 가진 책이 두 줄로 넘어가는 경우' : '책 $i',
        'author': '저자 $i', 'status': 'reading', 'registeredAt': Timestamp.fromDate(DateTime(2026, 11, 1 + i))});
    }
    return (await db.collection('users/u1/books').get()).docs;
  }

  /// 홈을 하단 탭과 함께 360×740에 띄운다
  Future<List<String>> open(WidgetTester tester, List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
      {double textScale = 1, Map<String, DateTime> talks = const {}, int? stories}) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 72); // 상태 표시줄 24dp
    addTearDown(tester.view.reset);
    final opened = <String>[];
    // 앱과 같이 반응형 틀(15g)로 감싼다. 폭 360이면 안쪽은 402 × 826
    await tester.pumpWidget(MaterialApp(builder: (context, child) => DesignScaleFrame(child: child),
      routes: {'/taste': (_) => const Scaffold(body: Text('취향 저격 화면'))},
      home: MediaQuery.withClampedTextScaling(minScaleFactor: textScale, maxScaleFactor: textScale,
        child: Scaffold(
          bottomNavigationBar: AppBottomBar(selected: AppTab.home, onSelected: (_) {}),
          body: SafeArea(bottom: false, child: Builder(builder: (context) => HomeDashboard(
            name: '개굴친구', current: docs.first, books: docs, talks: talks, stories: stories,
            onTalk: () => opened.add('talk'),
            onRegister: () => opened.add('register'), onBook: (id) => opened.add('book:$id'),
            onArchive: () => opened.add('archive'),
            onRecommend: () => showHomeRecommendationSheet(context,
              onTaste: () => Navigator.pushNamed(context, '/taste'), onRecipe: () => opened.add('recipe')))))))));
    await tester.pumpAndSettle();
    return opened;
  }

  /// 홈 바깥 스크롤이 움직일 수 있는 거리
  double scrollRoom(WidgetTester tester) => tester.state<ScrollableState>(find.descendant(
    of: find.byKey(const ValueKey('home-scroll')), matching: find.byType(Scrollable)).first).position.maxScrollExtent;

  testWidgets('360×740에서 홈은 스크롤할 거리가 없고 네 덩어리가 다 보인다', (tester) async {
    await open(tester, await books(5));
    expect(scrollRoom(tester), 0);
    for (final key in ['home-talk', 'home-shelf-all', 'home-recommend-button']) {
      expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget, reason: key);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('홈 위는 로고와 인사말뿐이고, 카드 칩은 "읽는 중 · 이야기 N"이며 쪽수 진행 바가 없다', (tester) async {
    final opened = await open(tester, await books(2), stories: 3);
    expect(find.text('개굴책방'), findsOneWidget);
    expect(find.text('개굴친구님,\n오늘도 함께 독서해요', findRichText: true), findsOneWidget);
    expect(find.textContaining('12월 2일'), findsNothing); // 날짜 없음
    expect(find.text('읽는 중 · 이야기 3'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('쪽'), findsNothing);
    expect(find.text('전체 보기 ›'), findsNothing); // 화살표만
    await tester.tap(find.byKey(const ValueKey('home-talk')));
    await tester.tap(find.byKey(const ValueKey('home-shelf-all')));
    expect(opened, ['talk', 'archive']);
  });

  test('카드 칩: 이야기 수를 모르면 상태만, 다 읽은 책은 "다 읽음 · 이야기 N"', () {
    expect(HomeCurrentBook.status({'status': 'reading'}, null), '읽는 중');
    expect(HomeCurrentBook.status({'status': 'reading'}, 0), '읽는 중 · 이야기 0');
    expect(HomeCurrentBook.status({'status': 'completed'}, 5), '다 읽음 · 이야기 5');
  });

  testWidgets('책이 없으면 빈 책장 홈: 360×740에서 스크롤 없이 등록 버튼·추천 링크가 보이고 링크는 도서 추천 시트를 연다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 72);
    addTearDown(tester.view.reset);
    final opened = <String>[];
    // 앱과 같이 반응형 틀(15g)로 감싼다
    await tester.pumpWidget(MaterialApp(builder: (context, child) => DesignScaleFrame(child: child),
      home: Scaffold(
      bottomNavigationBar: AppBottomBar(selected: AppTab.home, onSelected: (_) {}),
      body: SafeArea(bottom: false, child: Builder(builder: (context) => FirstBookHome(name: '테스터',
        onRegister: () => opened.add('register'),
        onRecommend: () => showHomeRecommendationSheet(context,
          onTaste: () => opened.add('taste'), onRecipe: () => opened.add('recipe'))))))));
    await tester.pumpAndSettle();
    expect(find.text('테스터님,\n첫 책을 등록해 주세요!'), findsOneWidget);
    expect(find.text('첫 칸에 꽂을 책은 뭔가요?'), findsOneWidget);
    expect(find.image(const AssetImage('assets/images/frog_peek.png')), findsOneWidget);
    expect(tester.state<ScrollableState>(find.descendant(of: find.byKey(const ValueKey('first-book-scroll')),
      matching: find.byType(Scrollable))).position.maxScrollExtent, 0);
    for (final key in ['first-book-register', 'first-book-recommend']) {
      expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget, reason: key);
    }
    await tester.tap(find.byKey(const ValueKey('first-book-register')));
    await tester.tap(find.text('읽고 있는 책이 없나요? 추천해드릴게요 ›'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeRecommendationCards), findsOneWidget);
    await tester.tap(find.text('오늘의 메뉴'));
    await tester.pumpAndSettle();
    expect(opened, ['register', 'recipe']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('내 책장은 최근 읽은 책 3권 표지를 보이고 누르면 책 상세로 간다', (tester) async {
    final docs = await books(5);
    // b1은 어제 이야기했고, b4는 가장 늦게 등록했다 → b1, b4, b3 순
    final opened = await open(tester, docs, talks: {'b1': DateTime(2026, 12, 1)});
    final shown = [for (final id in ['b0', 'b1', 'b2', 'b3', 'b4'])
      if (find.byKey(ValueKey('home-shelf-book-$id')).evaluate().isNotEmpty) id];
    expect(shown.toSet(), {'b1', 'b4', 'b3'});
    final x = [for (final id in ['b1', 'b4', 'b3']) tester.getCenter(find.byKey(ValueKey('home-shelf-book-$id'))).dx];
    expect(x, orderedEquals([...x]..sort())); // 왼쪽부터 최근 순
    expect(find.byKey(const ValueKey('home-shelf-add-0')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home-shelf-book-b4')));
    expect(opened, ['book:b4']);
  });

  testWidgets('책이 1권이면 나머지 두 칸은 "+ 책 꽂기"이고 누르면 책 등록으로 간다', (tester) async {
    final opened = await open(tester, await books(1));
    expect(find.byKey(const ValueKey('home-shelf-book-b0')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-shelf-add-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-shelf-add-2')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-shelf-add-2')));
    expect(opened, ['register']);
  });

  testWidgets('도서 추천 버튼 → 큰 시트(두 카드) → 취향 저격을 누르면 시트를 닫고 취향 저격 화면으로 간다', (tester) async {
    await open(tester, await books(3));
    await tester.tap(find.byKey(const ValueKey('home-recommend-button')));
    await tester.pumpAndSettle();
    expect(find.text('취향 저격'), findsOneWidget);
    expect(find.text('오늘의 메뉴'), findsOneWidget);
    await tester.tap(find.text('취향 저격'));
    await tester.pumpAndSettle();
    expect(find.text('취향 저격 화면'), findsOneWidget);
    expect(find.byType(HomeRecommendationCards), findsNothing);
  });

  testWidgets('글자 배율 1.6이면 넘치지 않고 홈 전체가 바깥 스크롤 하나로 움직인다', (tester) async {
    await open(tester, await books(3), textScale: 1.6);
    expect(tester.takeException(), isNull);
    expect(scrollRoom(tester), greaterThan(0));
    expect(find.descendant(of: find.byKey(const ValueKey('home-scroll')), matching: find.byType(Scrollable)),
      findsOneWidget);
  });

  test('최근 읽은 책 기준: 마지막 대화 → 다 읽은 날 → 등록일, 같으면 문서 id 순', () {
    final talks = archiveLastTalks([
      ArchiveDocument('e1', {'bookId': 'a', 'updatedAt': DateTime(2026, 11, 3)}),
      ArchiveDocument('e2', {'bookId': 'a', 'updatedAt': DateTime(2026, 11, 9)}),
      ArchiveDocument('e3', {'bookId': 'b', 'createdAt': DateTime(2026, 11, 5)}),
    ]);
    expect(talks, {'a': DateTime(2026, 11, 9).toLocal(), 'b': DateTime(2026, 11, 5).toLocal()});
    final books = <String, Map<String, dynamic>>{
      'a': {'registeredAt': DateTime(2026, 10, 1)},
      'b': {'registeredAt': DateTime(2026, 10, 2)},
      'c': {'completedAt': DateTime(2026, 11, 7), 'registeredAt': DateTime(2026, 9, 1)},
      'd': {'registeredAt': DateTime(2026, 11, 8)},
      'e': {'registeredAt': DateTime(2026, 11, 8)},
      'f': <String, dynamic>{},
    };
    final order = archiveSortRecentRead(books.keys, id: (k) => k, data: (k) => books[k]!, talks: talks);
    expect(order, ['a', 'd', 'e', 'c', 'b', 'f']);
  });
}
