import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/home/home_recommendation_cards.dart';

/// 작성: 2026-12-09 11:57 · 박건준
/// 함수: main
/// 목적: 도서 추천 시트가 두 카드(취향 저격·오늘의 메뉴)만 두고 베스트셀러가
///       없는지, 카드를 누르면 시트를 닫고 그 화면을 여는지 확인한다.
void main() {
  /// 작성: 2026-12-09 11:57 · 박건준
  /// 함수: open
  /// 목적: 버튼 하나로 시트를 여는 화면을 띄우고 시트를 연다.
  /// 인자: tester — 위젯 테스트 도구
  ///       opened — 연 화면 이름을 담을 목록
  Future<void> open(WidgetTester tester, List<String> opened) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () => showHomeRecommendationSheet(context,
          onTaste: () => opened.add('taste'), onRecipe: () => opened.add('recipe')),
      child: const Text('도서 추천 열기'))))));
    await tester.tap(find.text('도서 추천 열기'));
    await tester.pumpAndSettle();
  }

  testWidgets('도서 추천 시트는 제목·설명과 두 카드만 있고 베스트셀러는 없다', (tester) async {
    await open(tester, []);
    expect(find.text('도서 추천'), findsOneWidget);
    expect(find.text('읽은 책을 기반으로 추천받거나\n오늘 기분에 맞는 책을 골라 보세요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('recommend-card-taste')), findsOneWidget);
    expect(find.byKey(const ValueKey('recommend-card-recipe')), findsOneWidget);
    expect(find.text('취향 저격'), findsOneWidget);
    expect(find.text('오늘의 메뉴'), findsOneWidget);
    expect(find.textContaining('베스트셀러'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('카드를 누르면 시트를 닫고 그 화면을 연다', (tester) async {
    final opened = <String>[];
    await open(tester, opened);
    await tester.tap(find.byKey(const ValueKey('recommend-card-taste')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeRecommendationCards), findsNothing);
    await tester.tap(find.text('도서 추천 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recommend-card-recipe')));
    await tester.pumpAndSettle();
    expect(opened, ['taste', 'recipe']);
  });
}
