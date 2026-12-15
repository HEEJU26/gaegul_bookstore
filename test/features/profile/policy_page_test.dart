import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/config/policy_links.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/features/profile/policy_page.dart';

/// 작성: 2026-12-15 09:47 · 박건준
/// 함수: main
/// 목적: "약관 및 정책" 화면을 확인한다(15i). 네 줄 순서, 개인정보처리방침·
///       이용약관·자료 출처는 정책 사이트, 오픈소스 라이선스는 앱 이름·버전·
///       westone, 문서를 열지 못하면 주소 안내, 맨 아래 버전·저작권 글.
///       하단 탭이 보이는지는 `test/app/app_shell_test.dart`가 본다.
void main() {
  late List<Uri> opened;

  setUp(() => opened = []);

  /// 화면을 뒤로 갈 수 있게 빈 화면 위에 밀어 넣는다. ok가 false면 문서를
  /// 열지 못한 것으로 한다
  Future<void> pump(WidgetTester tester, {bool ok = true}) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body: Center(
      child: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PolicyPage(
        openUrl: (uri) async { opened.add(uri); return ok; }, version: () async => '1.0.0 (13)'))),
        child: const Text('열기')))))));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  testWidgets('제목과 네 줄이 순서대로 있고 줄 사이 선은 #E0E0E0이다', (tester) async {
    await pump(tester);
    expect(find.text('약관 및 정책'), findsOneWidget);
    expect(find.byTooltip('뒤로'), findsOneWidget);
    final rows = tester.widgetList<ListTile>(find.byType(ListTile)).map((t) => (t.key! as ValueKey<String>).value);
    expect(rows, ['policy-privacy', 'policy-terms', 'policy-licenses', 'policy-sources']);
    expect(['개인정보처리방침', '이용약관', '오픈소스 라이선스', '자료 출처'].map(find.text).every((f) => f.evaluate().length == 1),
      isTrue);
    expect(tester.widgetList<Divider>(find.byType(Divider)).map((d) => d.color).toSet(), {AppColors.settingLine});
    final first = tester.getRect(find.byKey(const ValueKey('policy-privacy')));
    final second = tester.getRect(find.byKey(const ValueKey('policy-terms')));
    expect(second.top - first.top, 58, reason: '줄 간격(피그마 마이페이지-1)');
  });

  testWidgets('개인정보처리방침·이용약관·자료 출처는 정책 사이트를 연다', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('policy-privacy')));
    await tester.tap(find.byKey(const ValueKey('policy-terms')));
    await tester.tap(find.byKey(const ValueKey('policy-sources')));
    await tester.pumpAndSettle();
    expect(opened, [PolicyLinks.privacy, PolicyLinks.terms, PolicyLinks.licenses]);
  });

  testWidgets('문서를 열지 못하면 주소를 안내한다', (tester) async {
    await pump(tester, ok: false);
    await tester.tap(find.byKey(const ValueKey('policy-terms')));
    await tester.pumpAndSettle();
    expect(find.text('문서를 열지 못했어요. ${PolicyLinks.terms} 에서 볼 수 있어요.'), findsOneWidget);
  });

  testWidgets('오픈소스 라이선스는 앱 이름·버전·westone을 보인다', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('policy-licenses')));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('개굴책방'), findsWidgets);
    expect(find.text('1.0.0 (13)'), findsOneWidget);
    expect(find.textContaining('westone(웨스톤)'), findsOneWidget);
  });

  testWidgets('맨 아래 가운데에 버전과 저작권 글이 있다', (tester) async {
    await pump(tester);
    expect(find.text('버전 1.0.0 (13)'), findsOneWidget);
    expect(find.text('© 2026 westone'), findsOneWidget);
    final version = tester.getRect(find.byKey(const ValueKey('policy-version')));
    final copyright = tester.getRect(find.text('© 2026 westone'));
    expect(copyright.top, greaterThan(version.bottom));
    expect(version.center.dx, closeTo(tester.view.physicalSize.width / tester.view.devicePixelRatio / 2, 1));
    final style = tester.widget<Text>(find.text('버전 1.0.0 (13)')).style!;
    expect(style.fontSize, 11);
    expect(style.color, const Color(0xFF898989));
  });

  testWidgets('뒤로 가기를 누르면 앞 화면으로 돌아간다', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.byType(PolicyPage), findsNothing);
    expect(find.text('열기'), findsOneWidget);
  });
}
