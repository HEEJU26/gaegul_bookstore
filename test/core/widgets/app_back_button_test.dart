import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/design/app_theme.dart';
import 'package:gaegulbook/core/widgets/app_back_button.dart';

/// 작성: 2026-12-10 15:02 · 박건준
/// 함수: main
/// 목적: 뒤로 가기 버튼이 <(chevron_left)이고 닫을 수 없는 첫 화면에는 없는지,
///       누르면 화면의 나가기 확인(`PopScope`)을 거치는지, `leading`을 정하지
///       않은 화면도 테마로 <를 쓰는지 확인한다(15b).
void main() {
  /// 앱 바에 appBackButton을 둔 화면. canPop이 false면 나가기 확인을 부른다
  Widget page({bool canPop = true, VoidCallback? onBlocked}) => PopScope(canPop: canPop,
    onPopInvokedWithResult: (didPop, _) { if (!didPop) onBlocked?.call(); },
    child: Builder(builder: (context) => Scaffold(
      appBar: AppBar(leading: appBackButton(context), title: const Text('이야기')),
      body: const Text('본문'))));

  testWidgets('첫 화면에는 뒤로 가기가 없고, 밀려 들어온 화면에는 < 버튼이 있다', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: page()));
    expect(find.byTooltip('뒤로'), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);

    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => page()));
    await tester.pumpAndSettle();
    expect(find.byTooltip('뒤로'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('뒤로'), findsNothing); // 첫 화면으로 돌아왔다
  });

  testWidgets('나가기 확인이 있는 화면은 < 를 눌러도 바로 닫지 않고 확인을 부른다', (tester) async {
    var blocked = 0;
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const Text('홈')));
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(
        builder: (_) => page(canPop: false, onBlocked: () => blocked++)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(blocked, 1);
    expect(find.text('본문'), findsOneWidget);
  });

  testWidgets('leading을 정하지 않은 앱 바도 테마로 < 를 쓴다', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const Text('홈')));
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(appBar: AppBar(title: const Text('라이선스')))));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
  });
}
