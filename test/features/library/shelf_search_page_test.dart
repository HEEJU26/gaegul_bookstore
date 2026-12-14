import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/library/library_flow.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 2026-12-09 12:01 · 박건준
/// 수정: 2026-12-10 15:02 · 박건준
/// 함수: main
/// 목적: 책 등록 화면의 "직접 등록하기" 링크가 검색 결과가 없을 때만 보이고,
///       누르면 직접 등록 화면으로 가는지, 고른 결과 칸이 공통 선택 모양인지
///       확인한다.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// 작성: 2026-12-09 12:01 · 박건준
  /// 함수: search
  /// 목적: 가짜 검색 결과로 책 등록 화면을 띄우고 검색어를 넣어 검색한다.
  /// 인자: tester — 위젯 테스트 도구
  ///       documents — 카카오 검색 결과로 돌려줄 책
  Future<void> search(WidgetTester tester, List<Map<String, dynamic>> documents) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = KakaoBookApi(call: (_) async =>
        {'documents': documents, 'meta': {'is_end': true, 'total_count': documents.length}});
    await tester.pumpWidget(MaterialApp(home: ShelfSearchPage(uid: 'u1', api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '없는 책');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  testWidgets('검색 결과가 없으면 안내 아래에 직접 등록 링크가 있고, 누르면 직접 등록 화면으로 간다', (tester) async {
    await search(tester, []);
    expect(find.text('검색 결과가 없어요. 제목이나 저자 이름을 바꿔서 찾아보세요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-manual')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shelf-manual')));
    await tester.pumpAndSettle();
    expect(find.text('책 직접 등록'), findsOneWidget);
  });

  testWidgets('검색 결과가 있으면 직접 등록 링크가 없다', (tester) async {
    await search(tester, [
      {'title': '어린 왕자', 'authors': ['생텍쥐페리'], 'publisher': '민음사', 'isbn': '9788937460449'},
    ]);
    expect(find.text('어린 왕자'), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-manual')), findsNothing);
  });

  testWidgets('결과를 고르면 공통 선택 모양(연두 7% 바탕, 주색 1px 테두리, 그림자 없음)이다', (tester) async {
    await search(tester, [
      {'title': '어린 왕자', 'authors': ['생텍쥐페리'], 'publisher': '민음사', 'isbn': '9788937460449'},
    ]);
    /// 결과 칸(제목을 감싼 가장 가까운 Material)
    Material tile() => tester.widget<Material>(
        find.ancestor(of: find.text('어린 왕자'), matching: find.byType(Material)).first);
    expect((tile().shape! as RoundedRectangleBorder).side.color, Colors.transparent);
    await tester.tap(find.text('어린 왕자'));
    await tester.pumpAndSettle();
    expect(tile().color, AppColors.selectedFill);
    expect(AppColors.selectedFill, const Color(0x1246AF52));
    expect(tile().elevation, 0);
    final side = (tile().shape! as RoundedRectangleBorder).side;
    expect(side.color, AppColors.primary);
    expect(side.width, 1);
  });

  testWidgets('검색하기 전에는 직접 등록 링크가 없다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ShelfSearchPage(uid: 'u1',
        api: KakaoBookApi(call: (_) async => fail('검색하지 않았다')))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-manual')), findsNothing);
  });
}
