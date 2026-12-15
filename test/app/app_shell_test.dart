import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gaegulbook/app/app_bottom_bar.dart';
import 'package:gaegulbook/app/app_shell.dart';
import 'package:gaegulbook/app/app_tab.dart';
import 'package:gaegulbook/core/design/design_scale.dart';
import 'package:gaegulbook/features/profile/policy_menu.dart';
import 'package:gaegulbook/features/profile/policy_page.dart';

// 플랫폼 인터페이스는 firebase_auth·firebase_core가 함께 가져온다(가짜 로그인용)
// ignore_for_file: depend_on_referenced_packages

/// 작성: 2026-12-15 08:00 · 박건준
/// 클래스: _FakeUser
/// 목적: 가짜 로그인 사용자(u1). 앱 셸이 `FirebaseAuth.instance`로 로그인
///       상태를 읽을 때 쓴다.
class _FakeUser extends UserPlatform {
  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: _FakeUser
  /// 목적: u1 사용자 값을 만든다.
  /// 인자: auth — 가짜 로그인 플랫폼
  _FakeUser(FirebaseAuthPlatform auth) : super(auth, _FakeMultiFactor(auth), InternalUserDetails(
    userInfo: InternalUserInfo(uid: 'u1', isAnonymous: false, isEmailVerified: true),
    providerData: const []));
}

/// 작성: 2026-12-15 08:00 · 박건준
/// 클래스: _FakeMultiFactor
/// 목적: 가짜 다단계 인증(쓰지 않는다).
class _FakeMultiFactor extends MultiFactorPlatform {
  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: _FakeMultiFactor
  /// 목적: 가짜 다단계 인증을 만든다.
  /// 인자: auth — 가짜 로그인 플랫폼
  _FakeMultiFactor(super.auth);
}

/// 작성: 2026-12-15 08:00 · 박건준
/// 클래스: _FakeAuthPlatform
/// 목적: 가짜 로그인 플랫폼. 늘 u1로 로그인한 상태다.
class _FakeAuthPlatform extends FirebaseAuthPlatform {
  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: _FakeAuthPlatform
  /// 목적: 가짜 로그인 플랫폼을 만든다.
  _FakeAuthPlatform() : super();

  /// 로그인한 사용자(u1)
  late final UserPlatform _user = _FakeUser(this);

  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: delegateFor
  /// 목적: 앱마다 같은 가짜 플랫폼을 준다.
  /// 인자: app — Firebase 앱
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: setInitialValues
  /// 목적: 처음 값은 받지 않는다.
  /// 인자: currentUser — 쓰지 않는다
  ///       languageCode — 쓰지 않는다
  @override
  FirebaseAuthPlatform setInitialValues({InternalUserDetails? currentUser, String? languageCode}) => this;

  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: currentUser
  /// 목적: 지금 사용자(u1).
  @override
  UserPlatform? get currentUser => _user;

  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: currentUser
  /// 목적: 사용자는 바꾸지 않는다.
  /// 인자: userPlatform — 쓰지 않는다
  @override
  set currentUser(UserPlatform? userPlatform) {}

  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: authStateChanges
  /// 목적: 로그인 상태(늘 u1). 같은 사용자라 앱 셸은 화면을 비우지 않는다.
  @override
  Stream<UserPlatform?> authStateChanges() => Stream.value(_user);
}

/// 작성: 2026-12-15 08:00 · 박건준
/// 클래스: _FakeConversation
/// 목적: 대화 화면 대신 쓰는 가짜 화면. 앱 대화 화면처럼 닫힐 때(dispose)
///       세션을 마친다(가짜 서비스 `onEnd`).
class _FakeConversation extends StatefulWidget {
  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: _FakeConversation
  /// 목적: 가짜 대화 화면을 만든다.
  /// 인자: onEnd — 화면이 닫힐 때 부르는 가짜 세션 종료
  const _FakeConversation({required this.onEnd});
  final VoidCallback onEnd;

  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: createState
  /// 목적: 닫힐 때 세션 종료를 부르는 상태를 만든다.
  @override
  State<_FakeConversation> createState() => _FakeConversationState();
}

/// 작성: 2026-12-15 08:00 · 박건준
/// 클래스: _FakeConversationState
/// 목적: 닫힐 때 가짜 세션 종료를 한 번 부른다.
class _FakeConversationState extends State<_FakeConversation> {
  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: dispose
  /// 목적: 화면이 닫히면 세션 종료를 부른다(앱 `ConversationWorkspace`와 같다).
  @override
  void dispose() {
    widget.onEnd();
    super.dispose();
  }

  /// 작성: 2026-12-15 08:00 · 박건준
  /// 함수: build
  /// 목적: 글과 입력칸 하나를 그린다.
  @override
  Widget build(BuildContext context) => const Scaffold(body: Column(children: [
    Text('가짜 대화'),
    TextField(key: ValueKey('fake-input')),
  ]));
}

/// 작성: 2026-12-15 08:00 · 박건준
/// 수정: 2026-12-15 09:47 · 박건준
/// 함수: main
/// 목적: 앱 셸 하단 탭 동작을 확인한다(15h, D20). 탭 첫 화면은
///       `rootBuilder`로 가짜 화면을 넣어 Firestore 없이 띄운다.
///       - 밀려 들어온 화면(대화)에서도 탭이 보이고 키보드가 올라오면 숨는다
///       - 시트가 열려도 탭이 보이고 누를 수 있다
///       - 대화 중 다른 탭을 누르면 대화가 닫히며 세션 종료가 한 번 불린다
///       - 같은 탭을 다시 누르면 첫 화면으로 돌아간다
///       - Android 뒤로 가기는 안쪽 화면부터 닫는다
///       - 마이페이지 "약관 및 정책"을 누르면 탭이 보인 채 그 화면이 열린다(15i)
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _FakeAuthPlatform();
  });

  // 셸을 띄우고 홈 첫 화면에서 가짜 대화를 여는 버튼을 둔다
  Future<void> pumpShell(WidgetTester tester, {VoidCallback? onEnd}) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => DesignScaleFrame(child: child),
      home: AppShell(onLogin: () async {}, onLogout: () async {},
        rootBuilder: (context, tab) => Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('첫 화면 ${tab.name}'),
          TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => _FakeConversation(onEnd: onEnd ?? () {}))), child: const Text('대화 열기')),
          TextButton(onPressed: () => showModalBottomSheet<void>(context: context,
              builder: (_) => const SizedBox(height: 300, child: Center(child: Text('시트')))),
              child: const Text('시트 열기')),
        ]))))));
    await tester.pumpAndSettle();
  }

  testWidgets('대화 화면에도 하단 탭이 보이고 키보드가 올라오면 숨는다', (tester) async {
    expect(FirebaseAuth.instance.currentUser?.uid, 'u1');
    await pumpShell(tester);
    await tester.tap(find.text('대화 열기'));
    await tester.pumpAndSettle();
    expect(find.text('가짜 대화'), findsOneWidget);
    expect(find.byType(AppBottomBar), findsOneWidget);
    expect(tester.widget<AppBottomBar>(find.byType(AppBottomBar)).selected, AppTab.home);

    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.byType(AppBottomBar), findsNothing);

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(AppBottomBar), findsOneWidget);
  });

  testWidgets('시트가 열려도 하단 탭이 보이고 누를 수 있다', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byKey(ValueKey('main-tab-${AppTab.calendar.name}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시트 열기'));
    await tester.pumpAndSettle();
    expect(find.text('시트'), findsOneWidget);
    final bar = tester.getRect(find.byType(AppBottomBar));
    final sheet = tester.getRect(find.byType(BottomSheet));
    expect(sheet.bottom, lessThanOrEqualTo(bar.top + 0.5), reason: '시트와 막은 탭 위까지만');
    expect(find.byType(AppBottomBar).hitTestable(), findsOneWidget);
  });

  testWidgets('대화 중 다른 탭을 누르면 대화가 닫히고 세션 종료가 한 번 불린다', (tester) async {
    var ended = 0;
    await pumpShell(tester, onEnd: () => ended++);
    await tester.tap(find.text('대화 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('main-tab-${AppTab.records.name}')));
    await tester.pumpAndSettle();
    expect(ended, 1);
    expect(find.text('가짜 대화'), findsNothing);
    expect(find.text('첫 화면 records'), findsOneWidget);
    expect(tester.widget<AppBottomBar>(find.byType(AppBottomBar)).selected, AppTab.records);
  });

  testWidgets('같은 탭을 다시 누르면 그 탭 첫 화면으로 돌아간다', (tester) async {
    var ended = 0;
    await pumpShell(tester, onEnd: () => ended++);
    await tester.tap(find.text('대화 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('main-tab-${AppTab.home.name}')));
    await tester.pumpAndSettle();
    expect(find.text('가짜 대화'), findsNothing);
    expect(find.text('첫 화면 home'), findsOneWidget);
    expect(ended, 1);
  });

  testWidgets('Android 뒤로 가기는 안쪽 화면부터 닫는다', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text('대화 열기'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('가짜 대화'), findsNothing);
    expect(find.text('첫 화면 home'), findsOneWidget);
    expect(find.byType(AppBottomBar), findsOneWidget);
  });

  testWidgets('마이페이지 "약관 및 정책"은 탭 안에서 열려 하단 탭이 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => DesignScaleFrame(child: child),
      home: AppShell(onLogin: () async {}, onLogout: () async {},
        rootBuilder: (context, tab) => Scaffold(body: tab == AppTab.myPage
          ? PolicyMenu(uid: null, version: () async => '1.0.0 (13)')
          : Text('첫 화면 ${tab.name}')))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('main-tab-${AppTab.myPage.name}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('policy-page')));
    await tester.pumpAndSettle();
    expect(find.byType(PolicyPage), findsOneWidget);
    expect(find.text('약관 및 정책'), findsWidgets);
    expect(tester.widget<AppBottomBar>(find.byType(AppBottomBar)).selected, AppTab.myPage);
    expect(find.byType(AppBottomBar).hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.byType(PolicyPage), findsNothing);
    expect(find.byKey(const ValueKey('policy-page')), findsOneWidget);
  });
}
