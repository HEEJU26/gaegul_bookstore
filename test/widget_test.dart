import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gaegul_bookshop/main.dart';

void main() {
  testWidgets('홈에서 설정과 로그인 화면으로 이동한다', (tester) async {
    await tester.pumpWidget(
      const BookApp(ready: false),
    );
    await tester.pumpAndSettle();

    expect(find.text('작은 알'), findsOneWidget);

    final navigationBar = find.byType(NavigationBar);

    expect(
      find.descendant(
        of: navigationBar,
        matching: find.byType(NavigationDestination),
      ),
      findsNWidgets(4),
    );

    await tester.tap(
      find.descendant(
        of: navigationBar,
        matching: find.text('설정'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('로그인 / 회원가입'), findsOneWidget);

    await tester.tap(find.text('로그인 / 회원가입'));
    await tester.pumpAndSettle();

    expect(find.text('다시 만나서 반가워요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}