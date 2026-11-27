import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gaegul_bookshop/app/app_bottom_bar.dart';
import 'package:gaegul_bookshop/main.dart';

/// 작성: 2026-11-27 15:16 · 박건준
/// 함수: main
/// 목적: 앱 첫 화면 흐름을 확인한다(하단 탭 이동, 로그인 화면).
void main() {
  // 예전 홈(작은 알·설정 탭) 기준이던 테스트를 현재 화면 기준으로 바꿨다.
  // 앱 전체(`BookApp`)는 Firebase 로그인 상태를 읽어야 해서 테스트에서 띄울 수
  // 없으므로, 하단 탭과 로그인 화면을 각각 확인한다.
  testWidgets('홈 하단 탭에서 마이페이지로 이동한다', (tester) async {
    var selected = 0;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(
      builder: (context, setState) => Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: AppBottomBar(selectedIndex: selected,
          onSelected: (index) => setState(() => selected = index)),
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.text('홈'), findsOneWidget);
    expect(find.text('기록 보관소'), findsOneWidget);
    expect(find.text('마이페이지'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('main-tab-2')));
    await tester.pumpAndSettle();

    expect(selected, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('로그인 화면에 Google 시작 버튼과 가입 안내가 보인다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthPage(ready: false)));
    await tester.pumpAndSettle();

    expect(find.text('개굴책방'), findsOneWidget);
    expect(find.text('Google로 시작하기'), findsOneWidget);
    expect(find.text('처음 가입하면 닉네임과 책 취향을 설정할 수 있어요.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
