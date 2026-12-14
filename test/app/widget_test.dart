import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gaegulbook/app/app_bottom_bar.dart';
import 'package:gaegulbook/app/app_tab.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/core/design/app_text.dart';
import 'package:gaegulbook/core/widgets/app_artwork.dart';
import 'package:gaegulbook/features/auth/login_brand.dart';
import 'package:gaegulbook/features/calendar/calendar_page.dart';
import 'package:gaegulbook/main.dart';

/// 작성: 2026-11-27 15:16 · 박건준
/// 수정: 2026-12-09 11:56 · 박건준
/// 함수: main
/// 목적: 앱 첫 화면 흐름을 확인한다(하단 탭 4개와 이동, 달력 빈 화면,
///       로그인 화면, 시작 화면, 글꼴 라이선스).
void main() {
  // 앱 전체(`BookApp`)는 Firebase 로그인 상태를 읽어야 해서 테스트에서 띄울 수
  // 없으므로, 하단 탭과 각 화면을 따로 확인한다.
  testWidgets('하단 탭은 홈·독서일지·기록 보관소·마이페이지 4개이고 누르면 그 탭으로 바뀐다', (tester) async {
    var selected = AppTab.home;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(
      builder: (context, setState) => Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: AppBottomBar(selected: selected,
          onSelected: (tab) => setState(() => selected = tab)),
      ),
    )));
    await tester.pumpAndSettle();

    expect(AppTab.values.map((tab) => tab.label),
      ['홈', '독서일지', '기록 보관소', '마이페이지']);
    for (final tab in AppTab.values) {
      expect(find.text(tab.label), findsOneWidget);
    }

    await tester.tap(find.byKey(ValueKey('main-tab-${AppTab.calendar.name}')));
    await tester.pumpAndSettle();
    expect(selected, AppTab.calendar);

    await tester.tap(find.byKey(ValueKey('main-tab-${AppTab.myPage.name}')));
    await tester.pumpAndSettle();
    expect(selected, AppTab.myPage);
    expect(tester.takeException(), isNull);
  });

  testWidgets('하단 탭 네 아이콘 칸은 같은 크기(28×28)이고 독서일지는 새 달력 그림을 쓴다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: const SizedBox.expand(),
      bottomNavigationBar: AppBottomBar(selected: AppTab.home, onSelected: (_) {}))));
    await tester.pumpAndSettle();
    final sizes = [for (final tab in AppTab.values) tester.getSize(find.descendant(
      of: find.byKey(ValueKey('main-tab-${tab.name}')), matching: find.byType(OptionalArtwork)))];
    expect(sizes.toSet(), {const Size(28, 28)});
    expect(AppTab.calendar.artwork, 'assets/images/figma_2026-12/tab_calendar@4x.png');
    expect(AppTab.values.every((tab) => tab.artwork != null), isTrue);
  });

  testWidgets('독서일지 탭은 로그인 전이면 빈 달력과 기록이 쌓일 자리를 알린다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CalendarPage()));
    await tester.pumpAndSettle();

    expect(find.text('독서 일지'), findsOneWidget);
    expect(find.text('아직 쌓인 기록이 없어요'), findsOneWidget);
    expect(find.text('오늘 읽은 책을 개굴이와 이야기하면 여기에 기록이 쌓여.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('로그인 화면에 카카오·구글 시작 버튼 두 개와 가입 안내가 보이고 Apple 버튼은 없다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthPage()));
    await tester.pumpAndSettle();

    expect(find.text('개굴책방'), findsOneWidget);
    expect(find.text('카카오 계정으로 시작하기'), findsOneWidget);
    expect(find.text('구글 계정으로 시작하기'), findsOneWidget);
    expect(find.textContaining('Apple'), findsNothing);
    expect(find.text('처음 시작하면 약관 동의와\n닉네임·책 취향 설정을 거쳐요.'), findsOneWidget);
    expect(find.text('간편로그인 후\n이용이\n가능합니다.'), findsOneWidget);
    // 버튼 안 공식 로고(카카오 심볼, 구글 G)와, 개구리 그림 없음
    expect(find.byType(KakaoSymbol), findsOneWidget);
    expect(find.image(const AssetImage('assets/images/login_google_g.png')), findsOneWidget);
    expect(find.image(const AssetImage('assets/images/frog_reading.png')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('시작 화면은 개굴책방 글씨를 Gaegu·주색으로 쓰고 그림은 흐리지 않게 그린다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    final logo = tester.widget<Text>(find.text('개굴책방'));
    expect(logo.style?.fontFamily, AppText.logoFontFamily);
    expect(logo.style?.color, AppColors.primary);
    expect(find.text('혹시 이 사진 어떤거 말씀하셨죠??'), findsNothing); // 디자이너 질문은 넣지 않는다
    for (final image in tester.widgetList<Image>(find.byType(Image))) {
      expect(image.filterQuality.index, greaterThanOrEqualTo(FilterQuality.medium.index));
    }
    expect(find.image(const AssetImage('assets/images/splash_reference.png')), findsNothing);
    // 화면을 먼저 내리고 3초 타이머를 흘려보낸다(내린 뒤라 홈으로 넘어가지 않는다)
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  test('글꼴 라이선스(Pretendard·Gaegu)를 앱 라이선스 목록에 등록한다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFontLicenses();
    final packages = <String>{};
    await for (final entry in LicenseRegistry.licenses) {
      packages.addAll(entry.packages);
    }
    expect(packages, containsAll(['Pretendard', 'Gaegu']));
  });
}
