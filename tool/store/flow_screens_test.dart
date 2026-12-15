// 작성: 2026-12-10 13:57 · 박건준
// 수정: 2026-12-15 15:36 · 박건준
// 목적: 1.0.0+14 사용 흐름 화면 모음을 그린다(대표 확인·발표용). 연결된 기기가
//       없고 로그인을 대신할 수 없어, 앱 위젯을 예시 데이터로 띄워 PNG로
//       그린다. 앱 테스트(`flutter test`)에는 들어가지 않고 따로 돌린다.
//       - 크기: 360×840 논리 × 3배 = 1080×2520(예전 폰 캡처와 같은 크기),
//         위 상태 표시줄·아래 제스처 막대는 그림으로 얹는다
//       - 폴더: 시작·책_선택·이야기·독서일지·기록보관소·마이페이지·책_추천
//       - 책은 저작권이 끝난 한국·세계 고전(표지는 앱 대체 그림), 대화·카드
//         글은 예시로 지어 쓴 것. 실제 사용자 데이터는 쓰지 않는다
//       - Firestore를 직접 부르는 화면(대화 화면 틀·마이페이지)은 같은
//         조각(대화 띠·대화, 마이페이지는 가짜 로그인)으로 띄운다
//       - 앱에서 다른 화면 위로 밀려 들어오는 화면(책 검색·책 화면·개굴이
//         고르기·하루 카드)은 빈 앞 화면 위에 푸시해 그린다. 그래야 뒤로
//         가기(<)가 실제처럼 보인다(15b)
//       - 15d: 취향 분석 중·하루 카드 아래쪽·독서일지 여러 권 시트를 더하고
//         번호를 흐름 순서대로 다시 매겼다
//       - 15e: 대화 준비 중·취향 저격 불러오는 중·오늘의 메뉴 결과 아래쪽을
//         더하고 번호를 다시 매겼다
//       - 15g: 화면 크기·글자 배율·결과 폴더를 `FlowConfig`로 받는다.
//         반응형 테스트(`test/design/responsive_test.dart`)가 같은 화면을
//         여러 크기로 띄워 넘침을 확인하고, `FLOW_WIDTH`·`FLOW_HEIGHT`·
//         `FLOW_OUT` 실행 값으로 다른 폭의 화면 모음을 그린다
//       - 15h: `FLOW_SET=figma`면 피그마 프레임과 같은 논리 402×874(배율 1,
//         1206×2622)로 `build/flow_screens_402/`에 그린다(피그마 비교 세트).
//         상태 표시줄 54·아래 34는 피그마 프레임(iPhone 402×874) 값이다
//       - 15i: 마이페이지에 "약관 및 정책" 화면(4)을 더했다
//       - 15j: 이야기에 키보드가 올라온 대화(13)를 더했다. 키보드 자리는
//         회색 판 그림으로 얹는다
// 실행: flutter test tool/store/flow_screens_test.dart
//       (다른 폭: --dart-define=FLOW_WIDTH=430 --dart-define=FLOW_OUT=build/w430)
//       (피그마 비교: --dart-define=FLOW_SET=figma)
// 결과: build/flow_screens/{폴더}/{번호}.png
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_test/flutter_test.dart' as flutter_test show testWidgets;
import 'package:gaegulbook/app/app_bottom_bar.dart';
import 'package:gaegulbook/app/app_tab.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/core/design/app_theme.dart';
import 'package:gaegulbook/core/design/design_scale.dart';
import 'package:gaegulbook/core/widgets/app_artwork.dart';
import 'package:gaegulbook/core/widgets/loading_progress_scene.dart';
import 'package:gaegulbook/features/archive/archive_dashboard.dart';
import 'package:gaegulbook/features/calendar/calendar_page.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/conversation_turn.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/gaegul_tone.dart';
import 'package:gaegulbook/features/conversation/previous_conversation.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';
import 'package:gaegulbook/features/conversation/tone_picker_sheet.dart';
import 'package:gaegulbook/features/home/home_recommendation_cards.dart';
import 'package:gaegulbook/features/home/story_start_sheet.dart';
import 'package:gaegulbook/features/library/shelf_repository.dart';
import 'package:gaegulbook/features/profile/my_page.dart';
import 'package:gaegulbook/features/profile/policy_page.dart';
import 'package:gaegulbook/features/profile/profile_edit_page.dart';
import 'package:gaegulbook/features/recipe/recipe_page.dart';
import 'package:gaegulbook/features/recommendation/book_recommendation_page.dart';
import 'package:gaegulbook/features/recommendation/reference_recommendation_data.dart';
import 'package:gaegulbook/features/story/book_card_page.dart';
import 'package:gaegulbook/features/story/daily_card_page.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';
import 'package:gaegulbook/features/auth/signup_flow.dart';
import 'package:gaegulbook/features/auth/signup_store.dart';
import 'package:gaegulbook/features/home/first_book_home.dart';
import 'package:gaegulbook/features/home/home_dashboard.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/library/library_flow.dart';
import 'package:gaegulbook/features/recommendation/recommendation_api.dart';
import 'package:gaegulbook/main.dart';
import 'package:gaegulbook/core/data/user_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ── 가짜 로그인(FirebaseAuth.instance를 쓰는 화면용) ──────────────────────

/// 가짜 로그인 사용자
class _FakeUser extends UserPlatform {
  _FakeUser(FirebaseAuthPlatform auth) : super(auth, _FakeMultiFactor(auth), InternalUserDetails(
    userInfo: InternalUserInfo(uid: 'u1', displayName: '개굴친구', isAnonymous: false, isEmailVerified: true,
      providerId: 'firebase', creationTimestamp: DateTime(2026, 11, 20).millisecondsSinceEpoch),
    providerData: const []));
}

/// 가짜 다단계 인증(쓰지 않는다)
class _FakeMultiFactor extends MultiFactorPlatform {
  _FakeMultiFactor(super.auth);
}

/// 가짜 로그인 플랫폼. 늘 u1로 로그인한 상태다
class _FakeAuthPlatform extends FirebaseAuthPlatform {
  _FakeAuthPlatform() : super();
  late final UserPlatform _user = _FakeUser(this);
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues({InternalUserDetails? currentUser, String? languageCode}) => this;
  @override
  UserPlatform? get currentUser => _user;
  @override
  set currentUser(UserPlatform? userPlatform) {}
  @override
  Stream<UserPlatform?> authStateChanges() => Stream.value(_user);
  @override
  Stream<UserPlatform?> idTokenChanges() => Stream.value(_user);
  @override
  Stream<UserPlatform?> userChanges() => Stream.value(_user);
}

/// 저장소에 넘기는 가짜 로그인(currentUser만 쓴다)
class _User implements User {
  @override
  String get uid => 'u1';
  @override
  String? get displayName => '개굴친구';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 저장소에 넘기는 가짜 로그인
class _Auth implements FirebaseAuth {
  @override
  User? get currentUser => _User();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ── 그리기 도구 ────────────────────────────────────────────────────────────

const _shotKey = ValueKey('flow-shot');

/// 그림으로 얹을 키보드 높이(논리 값, 0이면 없음). 장면마다 `_phone`이
/// 0으로 되돌린다(15j)
var _keyboard = 0.0;

/// 화면 모음 설정(15g). size는 논리 크기, textScale은 시스템 글자 배율,
/// outRoot가 null이면 그림을 쓰지 않고 넘침만 확인한다. only가 있으면 그
/// 이름의 장면만 돈다. topInset·bottomInset은 상태 표시줄·제스처 막대
/// 높이(논리)다(15h: 피그마 비교 세트는 54·34). check는 장면을 찍기 직전에
/// 부르는 확인(15h: 피그마 값 테스트가 크기를 잰다)
class FlowConfig {
  const FlowConfig({this.size = const Size(360, 840), this.textScale = 1,
      this.outRoot = 'build/flow_screens', this.only, this.topInset = 24, this.bottomInset = 20, this.check});
  final Size size;
  final double textScale;
  final String? outRoot;
  final Set<String>? only;
  final double topInset;
  final double bottomInset;
  final Future<void> Function(WidgetTester tester, String folder, int n)? check;
}

/// 지금 도는 장면의 설정(장면마다 처음에 정한다)
var _config = const FlowConfig();

/// 앱 글꼴(Pretendard·Gaegu)과 Material 아이콘 글꼴을 읽는다
Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> assets) async {
    final loader = FontLoader(name);
    for (final a in assets) {
      loader.addFont(rootBundle.load(a));
    }
    await loader.load();
  }

  await family('Pretendard', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/pretendard/Pretendard-$w.ttf',
  ]);
  await family('Gaegu', ['assets/fonts/gaegu/Gaegu-Regular.ttf', 'assets/fonts/gaegu/Gaegu-Bold.ttf']);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter';
  final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
  await loader.load();
}

/// 화면 크기(기본 논리 360×840, 3배)·글자 배율과 상태 표시줄·제스처 막대
/// 자리를 정한다
void _phone(WidgetTester tester) {
  tester.view.physicalSize = _config.size * 3;
  tester.view.devicePixelRatio = 3;
  final inset = FakeViewPadding(top: _config.topInset * 3, bottom: _config.bottomInset * 3);
  tester.view.padding = inset;
  tester.view.viewPadding = inset;
  tester.platformDispatcher.textScaleFactorTestValue = _config.textScale;
  _keyboard = 0;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// 상태 표시줄 그림(시각·신호·배터리)
Widget _statusBar() => const Padding(padding: EdgeInsets.symmetric(horizontal: 18),
  child: Row(children: [
    Text('9:41', style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, fontWeight: FontWeight.w600,
        color: AppColors.black)),
    Spacer(),
    Icon(Icons.signal_cellular_alt, size: 15, color: AppColors.black),
    SizedBox(width: 4),
    Icon(Icons.wifi, size: 15, color: AppColors.black),
    SizedBox(width: 4),
    Icon(Icons.battery_full, size: 15, color: AppColors.black),
  ]));

/// 앱 테마로 감싸고 상태 표시줄·제스처 막대를 얹어 그릴 영역을 표시한다
Widget _app(Widget home, {List<NavigatorObserver> observers = const []}) => RepaintBoundary(key: _shotKey,
  child: Directionality(textDirection: TextDirection.ltr, child: Stack(children: [
    // 앱과 같은 반응형 틀(15g): 논리 폭 360을 피그마 폭 402로 그린다
    Positioned.fill(child: MaterialApp(debugShowCheckedModeBanner: false, theme: AppTheme.light(), home: home,
        builder: (context, child) => DesignScaleFrame(child: child), navigatorObservers: observers)),
    // 상태 표시줄 그림: 피그마 비교 세트(위 54)는 피그마처럼 가운데가 23
    Positioned(top: 0, left: 0, right: 0, height: math.min(_config.topInset, 46),
        child: IgnorePointer(child: _statusBar())),
    // 키보드 자리(15j): 실제 키보드 대신 회색 판
    if (_keyboard > 0) Positioned(bottom: 0, left: 0, right: 0, height: _keyboard, child: IgnorePointer(
        child: ColoredBox(color: const Color(0xFFD1D3D9), child: Center(child: Text('키보드',
            style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: AppColors.black.withValues(alpha: .4),
                decoration: TextDecoration.none)))))),
    Positioned(bottom: 7, left: 0, right: 0, child: IgnorePointer(child: Center(child: Container(width: 108,
        height: 4, decoration: BoxDecoration(color: AppColors.black.withValues(alpha: .55),
            borderRadius: BorderRadius.circular(2)))))),
  ])));

/// 앞 화면(빈 바탕)을 띄우고 그 위에 page를 푸시한다. tab이 있으면 앱
/// 셸처럼 하단 탭 위 안쪽 Navigator에 푸시한다(15h, D20). settle이 false면
/// 끝없는 움직임이 있는 화면이라 넘어가는 시간만 흘린다
Future<void> _pushed(WidgetTester tester, Widget page, {bool settle = true, AppTab? tab = AppTab.home}) async {
  const blank = Scaffold(backgroundColor: AppColors.background);
  await tester.pumpWidget(_app(tab == null ? blank : _shell(tab, blank)));
  final navigator = tab == null ? tester.state<NavigatorState>(find.byType(Navigator).first) : _inner.currentState!;
  navigator.push(MaterialPageRoute<void>(builder: (_) => page));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// 앱 셸의 안쪽 Navigator 열쇠(장면마다 새로 띄운다)
final _inner = GlobalKey<NavigatorState>();

/// 하단 탭이 있는 앱 셸 모양(홈·독서일지·기록 보관소·마이페이지). 앱
/// 셸처럼 body를 안쪽 Navigator에 두어, 푸시한 화면·시트가 탭 위에 열린다
/// (15h). 키보드가 올라오면 탭을 숨긴다
Widget _shell(AppTab tab, Widget body) => Builder(builder: (context) => Scaffold(
    backgroundColor: AppColors.background,
    bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null
        : AppBottomBar(selected: tab, onSelected: (_) {}),
    body: Navigator(key: _inner, onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => body))));

/// 화면의 그림을 모두 읽고 다시 그린다. settle이 false면 끝없는 움직임이
/// 있는 화면이라 정해진 시간만 흘린다
Future<void> _settleImages(WidgetTester tester, {bool settle = true}) async {
  for (var round = 0; round < 3; round++) {
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    await tester.runAsync(() async {
      for (final image in images) {
        final found = find.byWidget(image);
        if (found.evaluate().isEmpty) continue;
        await precacheImage(image.image, tester.element(found.first));
      }
    });
    await tester.pump(const Duration(milliseconds: 50));
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// 그린 영역을 PNG로 쓴다(`folder/n.png`). 넓은 화면(폭 600 이상)이면
/// 앱 내용 폭이 480 이하인지 확인한다(15g)
Future<void> _shot(WidgetTester tester, String folder, int n, {bool settle = true}) async {
  await _settleImages(tester, settle: settle);
  if (_config.size.width >= DesignScale.wideWidth) {
    final inner = MediaQuery.sizeOf(tester.element(find.byType(Navigator).first));
    expect(inner.width, lessThanOrEqualTo(DesignScale.contentMaxWidth), reason: '$folder $n 넓은 화면 내용 폭');
  }
  await _config.check?.call(tester, folder, n);
  final out = _config.outRoot;
  if (out == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  // 테스트는 그림자를 흐림 없는 선으로 그린다(`debugDisableShadows`). 찍는
  // 동안만 켜서 기기처럼 흐린 그림자로 그린다(15h)
  await _withShadows(tester, boundary, () => tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$folder/$n.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  }));
}

// ── 예시 데이터 ────────────────────────────────────────────────────────────

/// 한국 시각 낮 12시의 날짜
Timestamp _kst(int m, int d) => Timestamp.fromDate(DateTime.utc(2026, m, d, 3));

/// 서재 예시(저작권이 끝난 고전)
const _books = {
  'b1': {'title': '데미안', 'author': '헤르만 헤세', 'publisher': '예시출판', 'bookId': '9788900000101',
    'status': 'reading', 'm': 11, 'd': 20},
  'b2': {'title': '어린 왕자', 'author': '앙투안 드 생텍쥐페리', 'publisher': '예시출판', 'bookId': '9788900000102',
    'status': 'completed', 'm': 11, 'd': 10, 'cm': 12, 'cd': 4},
  'b3': {'title': '메밀꽃 필 무렵', 'author': '이효석', 'publisher': '예시출판', 'bookId': '9788900000103',
    'status': 'reading', 'm': 11, 'd': 5},
  'b4': {'title': '운수 좋은 날', 'author': '현진건', 'publisher': '예시출판', 'bookId': '9788900000104',
    'status': 'completed', 'm': 10, 'd': 28, 'cm': 11, 'cd': 18},
  'b5': {'title': '변신', 'author': '프란츠 카프카', 'publisher': '예시출판', 'bookId': '9788900000105',
    'status': 'reading', 'm': 10, 'd': 20},
};

/// 가짜 Firestore에 서재·하루 카드·책 카드 예시를 넣는다
Future<FakeFirebaseFirestore> _seed() async {
  final db = FakeFirebaseFirestore();
  final user = db.collection('users').doc('u1');
  await user.set({'nickname': '개굴친구', 'consents': {'research': {'agreed': false}}});
  for (final e in _books.entries) {
    final b = e.value;
    await user.collection('books').doc(e.key).set({
      'title': b['title'], 'author': b['author'], 'publisher': b['publisher'], 'bookId': b['bookId'],
      'cover': '', 'status': b['status'], 'registeredAt': _kst(b['m'] as int, b['d'] as int),
      if (b['cm'] != null) 'completedAt': _kst(b['cm'] as int, b['cd'] as int),
    });
  }
  Map<String, dynamic> entry(String date, String bookId, String oneLine, String body,
      {String comment = '', int frog = 0, List<Map<String, dynamic>> highlights = const []}) {
    final b = _books[bookId]!;
    return {'status': 'ready', 'revision': 1, 'date': date, 'bookId': bookId, 'bookTitle': b['title'],
      'author': b['author'], 'oneLine': oneLine, 'body': body, 'comment': comment, 'frogIndex': frog,
      'highlights': highlights, 'style': {}, 'createdAt': Timestamp.fromDate(DateTime.parse('${date}T12:00:00+09:00')),
      'updatedAt': Timestamp.fromDate(DateTime.parse('${date}T12:00:00+09:00'))};
  }
  final entries = {
    '20261208_b1': entry('2026-12-08', 'b1', '알을 깨고 나오는 일은 생각보다 조용했다',
      '싱클레어가 두 세계 사이에서 흔들리는 장면을 읽으면서, 나도 밝은 쪽에만 서 있으려고 애썼던 때가 떠올랐다.\n'
        '불편한 마음을 모른 척하지 않고 들여다보는 것도 자라는 일이라는 생각이 들었다. 오늘은 그 마음을 조금 더 오래 붙잡아 보고 싶다.',
      comment: '흔들리는 마음을 그대로 적어 준 게 좋았어. 다음 장에서 데미안이 뭐라고 할지 같이 보자.', frog: 1),
    '20261208_b3': entry('2026-12-08', 'b3', '나귀와 함께 걷는 밤길이 쓸쓸하고도 따뜻했다',
      '허생원이 나귀를 데리고 밤길을 걷는 장면이 쓸쓸한데도 이상하게 따뜻했다. 오래 함께한 것들이 주는 위로 같았다.'),
    '20261208_b5': entry('2026-12-08', 'b5', '방문 너머 가족의 목소리가 멀게만 느껴졌다',
      '그레고르가 방 안에서 가족의 대화를 엿듣는 장면이 슬펐다. 같은 집에 있어도 멀어질 수 있다는 게 무서웠다.'),
    '20261205_b1': entry('2026-12-05', 'b1', '크로머에게 끌려가던 날의 무거움',
      '작은 거짓말 하나가 점점 커져서 싱클레어를 옭아매는 게 답답했다. 나도 어릴 때 말 못 한 일이 있어서 더 그랬다.',
      comment: '말 못 한 마음이 얼마나 무거운지 알아서 더 답답했구나.'),
    '20261203_b2': entry('2026-12-03', 'b2', '길들인다는 건 시간을 쓰는 일',
      '여우가 길들인다는 건 관계를 맺는 거라고 할 때, 내가 시간을 쓴 사람들이 떠올랐다. 그래서 그 사람들이 특별한 거였다.',
      comment: '네가 시간을 쓴 사람들 이야기가 따뜻했어.', frog: 2),
    '20261201_b3': entry('2026-12-01', 'b3', '달밤의 메밀밭이 눈앞에 그려졌다',
      '소금을 뿌린 듯한 메밀밭이라는 표현이 오래 남았다. 문장만으로 장면이 이렇게 선명할 수 있다는 게 신기했다.'),
    '20261127_b5': entry('2026-11-27', 'b5', '벌레가 된 아침보다 가족의 얼굴이 더 무서웠다',
      '그레고르가 변한 것보다 가족이 그를 대하는 태도가 더 마음에 걸렸다. 쓸모로 사람을 보는 시선이 무서웠다.'),
  };
  for (final e in entries.entries) {
    await user.collection('dailyEntries').doc(e.key).set(e.value);
  }
  return db;
}

/// 추천 책 하나(표지는 대체 그림)
RecommendedBook _rec(String isbn, String title, String author, String reason) => RecommendedBook(bookKey: isbn,
    reason: reason, book: ShelfBook(id: isbn, title: title, author: author, cover: '', publisher: '예시출판'));

/// 실행 값(`FLOW_WIDTH`·`FLOW_HEIGHT`·`FLOW_OUT`)이 있으면 그 크기로 그린다.
/// `FLOW_SET=figma`면 피그마 비교 세트(402×874, `build/flow_screens_402`)다
void main() {
  const figma = String.fromEnvironment('FLOW_SET') == 'figma'; // 피그마 비교 세트(15h)
  const width = int.fromEnvironment('FLOW_WIDTH', defaultValue: figma ? 402 : 360);
  const height = int.fromEnvironment('FLOW_HEIGHT', defaultValue: figma ? 874 : 840);
  const out = String.fromEnvironment('FLOW_OUT', defaultValue: figma ? 'build/flow_screens_402' : 'build/flow_screens');
  registerFlowScreens(FlowConfig(size: Size(width.toDouble(), height.toDouble()), outRoot: out,
      topInset: figma ? 54 : 24, bottomInset: figma ? 34 : 20));
}

/// 설정대로 화면 모음 장면을 등록한다(15g, 반응형 테스트가 같이 쓴다)
void registerFlowScreens(FlowConfig config) {
  // 장면 하나: 설정을 정하고 돈다. only에 없으면 등록하지 않는다
  void testWidgets(String name, WidgetTesterCallback body) {
    if (config.only != null && !config.only!.contains(name)) return;
    flutter_test.testWidgets(name, (tester) async {
      _config = config;
      await body(tester);
    });
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _FakeAuthPlatform();
    // ignore: invalid_use_of_visible_for_testing_member
    UserRepository.testFirestore = FakeFirebaseFirestore();
    await _loadFonts();
  });

  // ignore: invalid_use_of_visible_for_testing_member
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // ── 시작: 스플래시 → 로그인 → 가입 8단계 → 책 없는 홈 ─────────────────────

  group('시작', () {
    testWidgets('1 스플래시', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app(const SplashScreen()));
      await tester.pump(const Duration(milliseconds: 900));
      await _shot(tester, '시작', 1, settle: false);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('2 로그인', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app(const AuthPage()));
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 2);
    });

    /// 가입 화면을 띄운다
    Future<void> signup(WidgetTester tester, SignupState state, {Future<RecommendationResult> Function()? result,
        bool settle = true}) async {
      _phone(tester);
      final db = FakeFirebaseFirestore();
      await tester.pumpWidget(_app(SignupFlow(uid: 'u1', initial: state, onDone: () {}, deps: SignupDeps(
        store: SignupStore(firestore: db), openUrl: (_) async => true,
        recommend: (_, _) => result?.call() ?? Future.error(StateError('예시')),
        onComplete: (_) async {}, openBook: (_, _, _, _) async {}))));
      if (settle) await tester.pumpAndSettle();
    }

    Map<String, dynamic> agreed(int step, {List<String> emotions = const [], List<String> interests = const [],
        String nickname = '개굴친구'}) => {
      'consents': {
        for (final key in requiredConsents) key: {'version': consentVersions[key], 'agreedAt': Timestamp.now()},
        'research': {'agreed': false, 'version': consentVersions['research'], 'at': Timestamp.now()},
      },
      'nickname': nickname, 'signupStep': step, 'signupStepVersion': SignupStep.format,
      'taste': {'emotions': emotions, 'interests': interests},
    };

    testWidgets('3 약관 동의', (tester) async {
      await signup(tester, const SignupState(savedStep: SignupStep.terms));
      for (final t in ['[필수] 서비스 이용약관 동의', '[필수] 개인정보 수집·이용 동의', '[필수] 만 14세 이상입니다']) {
        await tester.tap(find.text(t));
      }
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 3);
    });

    testWidgets('4 연구 보관 동의', (tester) async {
      final data = agreed(SignupStep.research)..['consents'].remove('research');
      await signup(tester, SignupState.fromMap(data));
      await _shot(tester, '시작', 4);
    });

    testWidgets('5 닉네임', (tester) async {
      final data = agreed(SignupStep.nickname, nickname: '')..remove('nickname');
      await signup(tester, SignupState.fromMap(data));
      await tester.enterText(find.byType(TextField).first, '개굴친구');
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 5);
    });

    testWidgets('6 환영', (tester) async {
      await signup(tester, SignupState.fromMap(agreed(SignupStep.welcome)));
      await _shot(tester, '시작', 6);
    });

    testWidgets('7 요즘 감정', (tester) async {
      await signup(tester, SignupState.fromMap(agreed(SignupStep.emotions)));
      for (final t in ['생각이 많아요', '새로운 게 궁금해요']) {
        await tester.tap(find.text(t));
      }
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 7);
    });

    testWidgets('8 관심 분야', (tester) async {
      await signup(tester, SignupState.fromMap(agreed(SignupStep.interests, emotions: ['생각이 많아요'])));
      for (final t in ['소설', '철학', '심리학']) {
        await tester.tap(find.text(t));
      }
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 8);
    });

    testWidgets('9 성별·연령대', (tester) async {
      await signup(tester, SignupState.fromMap(agreed(SignupStep.profile, emotions: ['생각이 많아요'],
          interests: ['소설'])));
      await tester.tap(find.text('선택 안 함').first);
      await tester.tap(find.text('20대'));
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 9);
    });

    testWidgets('10 취향 분석 중', (tester) async {
      await signup(tester, SignupState.fromMap(agreed(SignupStep.result, emotions: ['생각이 많아요'],
          interests: ['소설'])), result: () => Completer<RecommendationResult>().future, settle: false);
      // 60초에 90%까지 차는 막대를 20초쯤에서 그린다
      await tester.pump(const Duration(seconds: 20));
      await _shot(tester, '시작', 10, settle: false);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('11 취향 결과', (tester) async {
      await signup(tester, SignupState.fromMap(agreed(SignupStep.result, emotions: ['생각이 많아요', '새로운 게 궁금해요'],
          interests: ['소설', '철학'])), result: () async => RecommendationResult(id: 'r1',
        summary: "당신은 '생각을 차분히 정리하고 싶은 마음'을 가지고 있어요.", books: [
          _rec('9788900000201', '수레바퀴 아래서', '헤르만 헤세', '생각이 많은 요즘, 성장의 무게를 천천히 따라가 보기 좋은 소설이에요.'),
          _rec('9788900000202', '이방인', '알베르 카뮈', '낯선 시선으로 일상을 다시 보게 해 주는 짧은 철학 소설이에요.'),
          _rec('9788900000203', '노인과 바다', '어니스트 헤밍웨이', '짧지만 오래 생각하게 되는 이야기예요.'),
          _rec('9788900000204', '동물농장', '조지 오웰', '새로운 시각이 궁금할 때 읽기 좋은 우화예요.'),
        ]));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 11);
    });

    testWidgets('12 책 없는 홈', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app(_shell(AppTab.home, SafeArea(bottom: false,
          child: FirstBookHome(name: '개굴친구', onRegister: () {}, onRecommend: () {})))));
      await tester.pumpAndSettle();
      await _shot(tester, '시작', 12);
    });
  });

  // ── 책_선택: 검색 → 등록 확인 → 홈 ─────────────────────────────────────

  group('책_선택', () {
    final documents = [
      {'title': '데미안', 'authors': ['헤르만 헤세'], 'publisher': '예시출판', 'isbn': '8900000101 9788900000101'},
      {'title': '데미안 (큰글자판)', 'authors': ['헤르만 헤세'], 'publisher': '예시출판', 'isbn': '8900000111 9788900000111'},
      {'title': '수레바퀴 아래서', 'authors': ['헤르만 헤세'], 'publisher': '예시출판', 'isbn': '8900000201 9788900000201'},
      {'title': '싯다르타', 'authors': ['헤르만 헤세'], 'publisher': '예시출판', 'isbn': '8900000205 9788900000205'},
    ];

    testWidgets('1 책 검색', (tester) async {
      _phone(tester);
      final api = KakaoBookApi(call: (_) async =>
          {'documents': documents, 'meta': {'is_end': true, 'total_count': documents.length}});
      await _pushed(tester, ShelfSearchPage(uid: 'u1', api: api));
      await tester.enterText(find.byType(TextField), '데미안');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _shot(tester, '책_선택', 1);
    });

    testWidgets('2 책 고르기', (tester) async {
      _phone(tester);
      final api = KakaoBookApi(call: (_) async =>
          {'documents': documents, 'meta': {'is_end': true, 'total_count': documents.length}});
      await _pushed(tester, ShelfSearchPage(uid: 'u1', api: api));
      await tester.enterText(find.byType(TextField), '데미안');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('데미안').last);
      await tester.pumpAndSettle();
      await _shot(tester, '책_선택', 2);
    });

    testWidgets('3 책을 꽂은 홈', (tester) async {
      _phone(tester);
      final db = await _seed();
      final docs = (await db.collection('users/u1/books').orderBy('registeredAt', descending: true).get()).docs;
      await tester.pumpWidget(_app(_shell(AppTab.home, SafeArea(bottom: false, child: HomeDashboard(
        name: '개굴친구', current: docs.first, books: docs, talks: const {}, stories: 2, onTalk: () {},
        onRegister: () {}, onBook: (_) {}, onArchive: () {}, onRecommend: () {})))));
      await tester.pumpAndSettle();
      await _shot(tester, '책_선택', 3);
    });
  });

  // ── 이야기: 시작 시트 → 책 화면 → 개굴이 고르기 → 대화 → 신고 → 카드 ──────

  /// 홈(책이 있는 상태)
  Future<FakeFirebaseFirestore> home(WidgetTester tester) async {
    _phone(tester);
    final db = await _seed();
    final docs = (await db.collection('users/u1/books').orderBy('registeredAt', descending: true).get()).docs;
    await tester.pumpWidget(_app(_shell(AppTab.home, SafeArea(bottom: false, child: HomeDashboard(
      name: '개굴친구', current: docs.first, books: docs, talks: const {}, stories: 2, onTalk: () {},
      onRegister: () {}, onBook: (_) {}, onArchive: () {}, onRecommend: () {})))));
    await tester.pumpAndSettle();
    return db;
  }

  /// 메시지 예시
  const opening = {'role': 'assistant', 'kind': 'opening', 'order': 0, 'greeting': '다시 왔구나!',
    'content': '지난번에 싱클레어가 크로머에게 끌려다니던 장면까지 이야기했지. 오늘 읽은 부분은 어땠어?'};
  final talk = <Map>[
    opening,
    {'role': 'user', 'kind': 'answer', 'order': 1, 'content': '데미안이 나타나서 싱클레어를 도와주는 게 신기했어. 어떻게 알았을까?'},
    {'role': 'assistant', 'kind': 'reply', 'order': 2,
      'content': '맞아, 데미안은 싱클레어가 말하지 않은 걸 먼저 알아채는 인물로 그려져. 그래서 더 신비롭게 느껴지지.\n\n'
        '너는 누군가 네 마음을 먼저 알아봐 준 적이 있었어? 그때 어떤 기분이었는지 궁금해.',
      'choices': [const ConversationChoice('고마웠어').toMap(), const ConversationChoice('조금 무서웠어').toMap()]},
  ];

  /// 대화 화면(앱 막대 "이야기" + 성격 띠 + 대화). 앱의 대화 화면 틀은
  /// 세션을 Firestore에서 읽어 같은 조각으로 짜 맞춘다. keyboard가 0보다
  /// 크면 그 높이의 키보드가 올라온 상태로 띄우고 입력칸에 typed를 쓴다
  /// (15j)
  Future<void> chat(WidgetTester tester, List<Map> messages, {Widget? earlier, String story = '세 번째 이야기',
      GaegulTone tone = GaegulTone.soft, double keyboard = 0, String typed = ''}) async {
    _phone(tester);
    if (keyboard > 0) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
      _keyboard = keyboard;
    }
    final input = TextEditingController(text: typed);
    final reveal = ReplyRevealController();
    addTearDown(() { input.dispose(); reveal.dispose(); });
    reveal.show(id: 'last', text: messages.last['content'] as String, animate: false);
    await tester.pumpWidget(_app(_shell(AppTab.home, Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, elevation: 0,
        scrolledUnderElevation: 0, centerTitle: true, foregroundColor: AppColors.inkBrown, toolbarHeight: 54,
        leading: IconButton(onPressed: () {}, icon: const Icon(Icons.chevron_left)),
        title: const Text('이야기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.black))),
      body: SafeArea(top: false, child: Column(children: [
        Material(color: tone.bg, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(children: [
            Image.asset(tone.image, width: 22, height: 22, fit: BoxFit.contain),
            const SizedBox(width: 6),
            Expanded(child: Text('${tone.withWa} 이야기 중',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tone.fg))),
            Text('바꾸기 ›', style: TextStyle(fontSize: 12, color: tone.fg)),
          ]))),
        Expanded(child: ConversationChat(messages: messages, controller: input, reveal: reveal,
          poses: FrogPoseController(), blocked: false, thinking: false, bookTitle: '데미안', author: '헤르만 헤세',
          publisher: '예시출판', storyLabel: story, todayLabel: '오늘 · 12월 9일의 이야기', onHistory: () {},
          earlier: earlier, onSend: () {}, onTopic: () {}, onDraft: () {}, onChoice: (_) {},
          onReport: (_, _, _) async {})),
      ]))))));
    await tester.pumpAndSettle();
  }

  group('이야기', () {
    testWidgets('1 오늘은 어떤 이야기를 할까요', (tester) async {
      await home(tester);
      final context = tester.element(find.byType(HomeDashboard));
      showModalBottomSheet<StoryStartPick>(context: context, isScrollControlled: true,
          backgroundColor: Colors.transparent, useSafeArea: true,
          builder: (_) => StoryStartSheet(book: const {'title': '데미안', 'author': '헤르만 헤세', 'status': 'reading'},
              load: () async => const StoryStartOptions(previousId: 'p1', previousDate: '2026-12-08',
                  previousWords: '데미안이 나타나서 신기했어', stories: 2)));
      await tester.pumpAndSettle();
      await _shot(tester, '이야기', 1);
    });

    testWidgets('2 책 화면', (tester) async {
      _phone(tester);
      await _pushed(tester, StoryBookPage(
        book: const {'title': '데미안', 'author': '헤르만 헤세', 'status': 'reading'}, stories: 2,
        pickTone: (_) async => true, start: () async => 's1', errorText: (_) => '', onReady: (_, _) {}));
      await _shot(tester, '이야기', 2);
    });

    testWidgets('3 개굴이 고르기', (tester) async {
      _phone(tester);
      await _pushed(tester, const TonePickerPage());
      await tester.tap(find.text('F 개굴이').first);
      await tester.pumpAndSettle();
      await _shot(tester, '이야기', 3);
    });

    // 대화 화면 틀은 세션을 Firestore에서 읽어, 같은 앱 막대와 막대형 로딩으로
    // 짜 맞춘다(15e)
    testWidgets('4 대화 준비 중', (tester) async {
      _phone(tester);
      await _pushed(tester, Scaffold(backgroundColor: AppColors.background,
        appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, elevation: 0,
          scrolledUnderElevation: 0, centerTitle: true, foregroundColor: AppColors.inkBrown, toolbarHeight: 54,
          leading: IconButton(onPressed: () {}, icon: const Icon(Icons.chevron_left)),
          title: const Text('이야기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.black))),
        body: const Center(child: Padding(padding: EdgeInsets.only(bottom: 80),
          child: LoadingProgressScene.waiting(title: '개굴이와 이야기를\n준비하고 있어요',
            message: '책 정보를 살펴보는 중 · · ·', done: false)))), settle: false);
      await tester.pump(const Duration(seconds: 6));
      await _shot(tester, '이야기', 4, settle: false);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('5 어제 이야기 이어서(첫 인사)', (tester) async {
      await chat(tester, [opening], earlier: PreviousConversation(previousDate: '2026-12-08',
        todayDate: '2026-12-09', load: () async => [
          {'role': 'assistant', 'content': '오늘 읽은 부분 어땠어?'},
          {'role': 'user', 'content': '크로머한테 끌려다니는 게 너무 답답했어'},
        ]));
      // 첫 인사와 첫 질문은 글자씩 나타난다. 그림 목록을 읽은 뒤 끝까지 흘린다
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(seconds: 3));
      }
      await tester.pumpAndSettle();
      await _shot(tester, '이야기', 5);
    });

    testWidgets('6 대화', (tester) async {
      await chat(tester, talk);
      await _shot(tester, '이야기', 6);
    });

    testWidgets('7 개굴이 말 길게 누르기', (tester) async {
      await chat(tester, talk);
      await tester.longPress(find.textContaining('데미안은 싱클레어가 말하지 않은').first);
      await tester.pumpAndSettle();
      await _shot(tester, '이야기', 7);
    });

    testWidgets('8 신고하기', (tester) async {
      await chat(tester, talk);
      await tester.longPress(find.textContaining('데미안은 싱클레어가 말하지 않은').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('신고하기').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('사실과 다름'));
      await tester.pumpAndSettle();
      await _shot(tester, '이야기', 8);
    });

    testWidgets('9 이야기 쓰는 중', (tester) async {
      _phone(tester);
      final db = await _seed();
      await db.doc('users/u1/dailyEntries/20261209_b1').set({'status': 'building', 'buildStage': 'write',
        'buildStartedAt': Timestamp.now(), 'date': '2026-12-09', 'bookId': 'b1', 'bookTitle': '데미안',
        'author': '헤르만 헤세'});
      await _pushed(tester, DailyCardPage(uid: 'u1', entryId: '20261209_b1',
        repository: DailyEntryRepository(firestore: db, auth: _Auth()), storyCount: (_, _) async => 3),
        settle: false);
      await tester.pump(const Duration(seconds: 2));
      await _shot(tester, '이야기', 9, settle: false);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('10 하루 카드', (tester) async {
      _phone(tester);
      final db = await _seed();
      await _pushed(tester, DailyCardPage(uid: 'u1', entryId: '20261208_b1',
        repository: DailyEntryRepository(firestore: db, auth: _Auth()), storyCount: (_, _) async => 2));
      await _shot(tester, '이야기', 10);
    });

    testWidgets('11 하루 카드 아래쪽([이야기 수정하기] [이야기 저장하기])', (tester) async {
      _phone(tester);
      final db = await _seed();
      await _pushed(tester, DailyCardPage(uid: 'u1', entryId: '20261208_b1',
        repository: DailyEntryRepository(firestore: db, auth: _Auth()), storyCount: (_, _) async => 2));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      await _shot(tester, '이야기', 11);
    });

    testWidgets('12 책 카드', (tester) async {
      _phone(tester);
      const data = {'status': 'ready', 'version': 1, 'materialCount': 9, 'bookTitle': '어린 왕자',
        'author': '앙투안 드 생텍쥐페리', 'title': '길들인다는 건 시간을 쓰는 일이었다',
        'summary': '여우와 장미 이야기를 따라가며, 내가 시간을 쓴 관계들을 다시 보게 됐다.',
        'body': '처음에는 어린 왕자가 장미를 두고 떠난 게 이해되지 않았다. 그런데 여우가 길들인다는 건 관계를 맺는 거라고 '
          '말하는 장면에서, 내가 시간을 쓴 사람들이 떠올랐다.\n\n다 읽고 나니 장미가 특별한 이유는 장미가 아니라 '
          '어린 왕자가 쓴 시간에 있었다는 걸 알게 됐다.',
        'timeline': [
          {'entryId': '20261128_b2', 'date': '2026-11-28', 'line': '장미가 왜 그렇게 까다로운지 모르겠다'},
          {'entryId': '20261203_b2', 'date': '2026-12-03', 'line': '길들인다는 건 시간을 쓰는 일'},
          {'entryId': '', 'date': '2026-12-04', 'line': '내가 쓴 시간이 나를 특별하게 만든다'},
        ],
        'firstSelf': {'text': '장미가 왜 그렇게 까다로운지 모르겠다'},
        'nowSelf': {'text': '내가 시간을 쓴 사람들이 떠올랐다'},
        'sections': {'scene': '여우가 길들인다는 말을 설명해 주던 장면', 'comment': '시간을 쓴 관계 이야기를 오래 붙잡아 줘서 좋았어.'}};
      await tester.pumpWidget(_app(_shell(AppTab.home, Scaffold(backgroundColor: AppColors.background,
        appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
          centerTitle: true, elevation: 0,
          leading: IconButton(onPressed: () {}, tooltip: '뒤로', icon: const Icon(Icons.chevron_left)),
          title: const Text('다 읽은 이야기', style: TextStyle(fontSize: 15, color: Color(0xFF87925F))),
          actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert))]),
        body: SafeArea(top: false, child: Column(children: [
          const Expanded(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(18, 8, 18, 16),
            child: BookCardView(data: data, visibility: {}))),
          Padding(padding: const EdgeInsets.fromLTRB(18, 4, 18, 16), child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: () {},
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder(),
                foregroundColor: AppColors.primary, side: const BorderSide(color: AppColors.line)),
              child: const Text('다시 쓰기'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: () {},
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder(),
                backgroundColor: AppColors.primary),
              child: const Text('책장에 저장'))),
          ])),
        ]))))));
      await tester.pumpAndSettle();
      await _shot(tester, '이야기', 12);
    });

    testWidgets('13 키보드 올라옴', (tester) async {
      await chat(tester, talk, keyboard: 300, typed: '나도 그런 친구가 있었으면');
      // 키보드 바로 위에 입력칸이 있고, 마지막 개굴이 말과 선택지가 보인다(15j)
      final screen = _config.size.height;
      final field = tester.getRect(find.byKey(const ValueKey('conversation-input')));
      expect(field.bottom, lessThanOrEqualTo(screen - 300 + 0.5), reason: '입력칸이 키보드에 가리지 않는다');
      final top = tester.getRect(find.byType(AppBar)).bottom;
      final choice = tester.getRect(find.text('조금 무서웠어'));
      expect(choice.top, greaterThanOrEqualTo(top), reason: '선택지가 보인다');
      expect(choice.bottom, lessThanOrEqualTo(field.top), reason: '선택지가 입력칸 위에 있다');
      // 낮은 화면(640)에 큰 글자(1.3)면 키보드를 빼고 대화 칸이 170쯤이라
      // 선택지까지만 보인다. 그 밖에는 마지막 개굴이 말 끝도 보인다
      if (_config.textScale == 1 || screen >= 800) {
        final last = tester.getRect(find.textContaining('어떤 기분이었는지', findRichText: true).last);
        expect(last.bottom, greaterThan(top), reason: '마지막 개굴이 말 끝이 보인다');
      }
      expect(find.byType(AppBottomBar), findsNothing, reason: '키보드가 올라오면 하단 탭을 숨긴다');
      await _shot(tester, '이야기', 13);
    });
  });

  // ── 독서일지: 월 보기 → 날짜 누르기 ───────────────────────────────────────

  group('독서일지', () {
    testWidgets('1·2·3 달력, 여러 권 읽은 날 시트, 그날 이야기', (tester) async {
      _phone(tester);
      final db = await _seed();
      await tester.pumpWidget(_app(_shell(AppTab.calendar, SafeArea(bottom: false, child: CalendarPage(uid: 'u1',
        today: DateTime(2026, 12, 9), entries: DailyEntryRepository(firestore: db, auth: _Auth()),
        shelf: ShelfRepository(firestore: db, auth: _Auth()), storyCount: (_, _) async => 2)))));
      await tester.pumpAndSettle();
      await _shot(tester, '독서일지', 1);
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-08')));
      await tester.pumpAndSettle();
      await _shot(tester, '독서일지', 2);
      await tester.tap(find.byKey(const ValueKey('calendar-sheet-row-20261208_b1')));
      await tester.pumpAndSettle();
      await _shot(tester, '독서일지', 3);
    });
  });

  // ── 기록보관소: 책장 → 이야기 ─────────────────────────────────────────────

  group('기록보관소', () {
    for (final stories in [false, true]) {
      testWidgets(stories ? '2 이야기' : '1 책장', (tester) async {
        _phone(tester);
        final db = await _seed();
        final books = (await db.collection('users/u1/books').get()).docs;
        final reviews = (await db.collection('users/u1/dailyEntries').get()).docs;
        await tester.pumpWidget(_app(_shell(AppTab.records, SafeArea(bottom: false, child: ArchiveDashboard(
          uid: 'u1', books: books, reviews: reviews, onOpenBook: (_) {}, initialStories: stories, auth: _Auth(),
          bookCards: db.collection('users/u1/bookCards').snapshots())))));
        await tester.pumpAndSettle();
        await _shot(tester, '기록보관소', stories ? 2 : 1);
      });
    }
  });

  // ── 마이페이지(가짜 로그인) ───────────────────────────────────────────────

  group('마이페이지', () {
    testWidgets('1·2 마이페이지', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app(_shell(AppTab.myPage, MyPage(onLogin: () async {}, onLogout: () async {},
        onAllStories: () {}, completedBooks: 2, reviewCount: 5))));
      await tester.pump(const Duration(seconds: 1));
      await _shot(tester, '마이페이지', 1, settle: false);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pump(const Duration(seconds: 1));
      await _shot(tester, '마이페이지', 2, settle: false);
    });

    testWidgets('3 내 정보 수정', (tester) async {
      _phone(tester);
      await _pushed(tester, ProfileEditPage(user: FirebaseAuth.instance.currentUser!,
          avatarAsset: AppArtwork.profileFrog), tab: AppTab.myPage, settle: false);
      await tester.pump(const Duration(seconds: 1));
      await _shot(tester, '마이페이지', 3, settle: false);
    });

    testWidgets('4 약관 및 정책', (tester) async {
      _phone(tester);
      await _pushed(tester, PolicyPage(openUrl: (_) async => true, version: () async => '1.0.0 (13)'),
          tab: AppTab.myPage);
      await _shot(tester, '마이페이지', 4);
    });
  });

  // ── 책_추천: 도서 추천 시트 → 취향 저격 → 이유 시트 → 레시피 ─────────────

  final recBooks = [
    {'bookKey': '9788900000201', 'isbn': '9788900000201', 'title': '수레바퀴 아래서', 'authors': ['헤르만 헤세'],
      'reason': '「데미안」처럼 자라는 마음의 무게를 따라가는 소설이야. 싱클레어가 마음에 남았다면 한스도 오래 생각날 거야.',
      'source': 'ai', 'thumbnail': '', 'contents': '한 소년이 기대와 규칙 사이에서 흔들리는 성장 소설.',
      'tags': ['성장', '자아', '방황']},
    {'bookKey': '9788900000205', 'isbn': '9788900000205', 'title': '싯다르타', 'authors': ['헤르만 헤세'],
      'reason': '스스로 길을 찾아가는 이야기라 「데미안」 다음에 읽기 좋아.', 'source': 'ai', 'thumbnail': '',
      'tags': ['구도', '깨달음'],
      'contents': '젊은 싯다르타가 익숙한 가르침을 떠나 스스로 깨달음을 찾아가는 여정을 그린 소설.'},
    {'bookKey': '9788900000202', 'isbn': '9788900000202', 'title': '이방인', 'authors': ['알베르 카뮈'],
      'reason': '낯선 시선으로 나를 다시 보게 하는 짧은 소설이야.', 'source': 'ai', 'thumbnail': '', 'contents': '',
      'tags': ['부조리', '실존']},
    {'bookKey': '9788900000206', 'isbn': '9788900000206', 'title': '젊은 베르테르의 슬픔', 'authors': ['요한 볼프강 폰 괴테'],
      'reason': '흔들리는 마음을 솔직하게 들여다보는 고전이야.', 'source': 'ai', 'thumbnail': '', 'contents': ''},
  ];
  RecommendationApi recApi({Duration wait = Duration.zero}) => RecommendationApi(call: (data, requestId) async {
    await Future<void>.delayed(wait);
    return {'id': 'rec1', 'books': recBooks};
  });
  Future<ReferenceRecommendationShelf> shelf(String uid) async => ReferenceRecommendationShelf(nickname: '개굴친구',
    entries: [
      for (final e in _books.entries) ReferenceShelfEntry(documentId: e.key, completed: e.value['status'] == 'completed',
        registeredAt: DateTime(2026, e.value['m'] as int, e.value['d'] as int),
        completedAt: e.value['cm'] == null ? null : DateTime(2026, e.value['cm'] as int, e.value['cd'] as int),
        book: ShelfBook(id: e.value['bookId'] as String, title: e.value['title'] as String,
          author: e.value['author'] as String, cover: '', publisher: '예시출판')),
    ]);

  group('책_추천', () {
    testWidgets('1 도서 추천 시트', (tester) async {
      await home(tester);
      showHomeRecommendationSheet(tester.element(find.byType(HomeDashboard)), onTaste: () {}, onRecipe: () {});
      await tester.pumpAndSettle();
      await _shot(tester, '책_추천', 1);
    });

    testWidgets('2·3·4·5 취향 저격 불러오는 중, 취향 저격과 추천 이유', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app(_shell(AppTab.home, BookRecommendationPage(uid: 'u1',
        api: recApi(wait: const Duration(seconds: 6)), loadShelf: shelf))));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await _shot(tester, '책_추천', 2, settle: false);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await _shot(tester, '책_추천', 3);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await tester.pumpAndSettle();
      await _shot(tester, '책_추천', 4);
      await tester.tap(find.text('싯다르타').first);
      await tester.pumpAndSettle();
      await _shot(tester, '책_추천', 5);
    });

    testWidgets('6·7·8·9 오늘의 메뉴 고르기·로딩·결과·결과 아래쪽', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app(_shell(AppTab.home, RecipePage(uid: 'u1',
        api: recApi(wait: const Duration(seconds: 4)),
        loadRecent: (_) async => const [RecipeRecentBook('b1', '데미안'), RecipeRecentBook('b3', '메밀꽃 필 무렵')],
        loadName: (_) async => '개굴친구'))));
      await tester.pumpAndSettle();
      for (final chip in ['데미안', '소설', '감성']) {
        await tester.ensureVisible(find.byKey(ValueKey('recipe-chip-$chip')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('recipe-chip-$chip')));
      }
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await _shot(tester, '책_추천', 6);
      await tester.tap(find.byKey(const ValueKey('recipe-next')));
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump(const Duration(milliseconds: 1500));
      await _shot(tester, '책_추천', 7, settle: false);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      await _shot(tester, '책_추천', 8);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      await _shot(tester, '책_추천', 9);
    });
  });
}

/// 찍는 동안만 흐린 그림자를 켜고(`debugDisableShadows = false`) 다시 그린 뒤
/// `capture`를 부르고, 끝나면 테스트 기본값으로 되돌린다(15h)
Future<void> _withShadows(WidgetTester tester, RenderObject root, Future<void> Function() capture) async {
  void repaint(RenderObject node) { node.markNeedsPaint(); node.visitChildren(repaint); }
  debugDisableShadows = false;
  try {
    repaint(root);
    await tester.pump();
    await capture();
  } finally {
    debugDisableShadows = true;
    repaint(root);
    await tester.pump();
  }
}
