// 작성: 2026-12-09 19:59 · 박건준
// 수정: 2026-12-14 04:50 · 박건준
// 목적: Play 스토어 등록 그림을 만든다(15단계). 연결된 기기가 없어 위젯을
//       예시 데이터로 띄우고 PNG로 그린다. 앱 테스트(`flutter test`)에는 들어가지
//       않고 따로 돌린다.
//       - 휴대전화 스크린샷 6장: 360×640 논리 크기 × 3배 = 1080×1920
//       - 그래픽 이미지 1장: 512×250 × 2배 = 1024×500(글자는 "개굴책방"만)
//       - 책은 저작권이 끝난 한국 고전(표지는 앱 대체 그림), 대화·카드 글은
//         예시로 지어 쓴 것. 실제 사용자 데이터는 쓰지 않는다
// 실행: flutter test tool/store/store_images_test.dart
// 결과: docs/store/screenshots/*.png, docs/store/feature_graphic_1024x500.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/app/app_bottom_bar.dart';
import 'package:gaegulbook/app/app_tab.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/core/design/app_theme.dart';
import 'package:gaegulbook/core/widgets/app_artwork.dart';
import 'package:gaegulbook/features/calendar/calendar_page.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/conversation_turn.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';
import 'package:gaegulbook/features/home/home_dashboard.dart';
import 'package:gaegulbook/features/home/story_start_sheet.dart';
import 'package:gaegulbook/features/library/shelf_repository.dart';
import 'package:gaegulbook/features/recipe/recipe_page.dart';
import 'package:gaegulbook/features/recommendation/recommendation_api.dart';
import 'package:gaegulbook/features/story/daily_card_page.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';

/// 테스트용 로그인 사용자(uid만 쓴다)
class _User implements User {
  @override
  String get uid => 'u1';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 테스트용 로그인(currentUser만 쓴다)
class _Auth implements FirebaseAuth {
  @override
  User? get currentUser => _User();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _shotKey = ValueKey('store-shot');
final _out = Directory('docs/store/screenshots');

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

/// 화면 크기(논리 360×640, 3배)와 상태 표시줄 자리를 정한다
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 72);
  tester.view.viewPadding = const FakeViewPadding(top: 72);
}

/// 앱 테마로 감싸고 그릴 영역을 표시한다
Widget _app(Widget home) => RepaintBoundary(key: _shotKey, child: MaterialApp(
  debugShowCheckedModeBanner: false, theme: AppTheme.light(), home: home));

/// 화면의 그림을 모두 읽고 다시 그린다
Future<void> _settleImages(WidgetTester tester) async {
  for (var round = 0; round < 3; round++) {
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    await tester.runAsync(() async {
      for (final image in images) {
        final element = tester.element(find.byWidget(image).first);
        await precacheImage(image.image, element);
      }
    });
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// 그린 영역을 PNG로 쓴다
Future<void> _capture(WidgetTester tester, String path, {double ratio = 3}) async {
  await _settleImages(tester);
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  // 테스트는 그림자를 흐림 없는 선으로 그린다(`debugDisableShadows`). 찍는
  // 동안만 켜서 기기처럼 흐린 그림자로 그린다(15h)
  await _withShadows(tester, boundary, () => tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  }));
}

void main() {
  setUpAll(_loadFonts);

  late FakeFirebaseFirestore db;
  Timestamp kst(int m, int d) => Timestamp.fromDate(DateTime.utc(2026, m, d, 3));

  setUp(() async {
    db = FakeFirebaseFirestore();
    final user = db.collection('users').doc('u1');
    final books = {
      'b1': {'title': '데미안', 'author': '헤르만 헤세', 'status': 'reading', 'registeredAt': kst(11, 20)},
      'b2': {'title': '어린 왕자', 'author': '앙투안 드 생텍쥐페리', 'status': 'completed', 'registeredAt': kst(11, 10),
        'completedAt': kst(12, 4)},
      'b3': {'title': '메밀꽃 필 무렵', 'author': '이효석', 'status': 'reading', 'registeredAt': kst(11, 5)},
      'b4': {'title': '운수 좋은 날', 'author': '현진건', 'status': 'completed', 'registeredAt': kst(10, 28),
        'completedAt': kst(11, 18)},
    };
    for (final e in books.entries) {
      await user.collection('books').doc(e.key).set(e.value);
    }
    Map<String, dynamic> entry(String date, String bookId, String title, String author, String oneLine, String body,
        {String comment = '', int frog = 0}) => {'status': 'ready', 'revision': 1, 'date': date, 'bookId': bookId,
      'bookTitle': title, 'author': author, 'oneLine': oneLine, 'body': body, 'comment': comment, 'frogIndex': frog,
      'highlights': [], 'style': {}};
    await user.collection('dailyEntries').doc('20261208_b1').set(entry('2026-12-08', 'b1', '데미안', '헤르만 헤세',
      '알을 깨고 나오는 일은 생각보다 조용했다',
      '싱클레어가 두 세계 사이에서 흔들리는 장면을 읽으면서, 나도 밝은 쪽에만 서 있으려고 애썼던 때가 떠올랐다.\n'
        '불편한 마음을 모른 척하지 않고 들여다보는 것도 자라는 일이라는 생각이 들었다. 오늘은 그 마음을 조금 더 오래 붙잡아 보고 싶다.',
      comment: '흔들리는 마음을 그대로 적어 준 게 좋았어. 다음 장에서 데미안이 뭐라고 할지 같이 보자.', frog: 1));
    await user.collection('dailyEntries').doc('20261205_b1').set(entry('2026-12-05', 'b1', '데미안', '헤르만 헤세',
      '크로머에게 끌려가던 날의 무거움', '본문'));
    await user.collection('dailyEntries').doc('20261203_b2').set(entry('2026-12-03', 'b2', '어린 왕자', '앙투안 드 생텍쥐페리',
      '길들인다는 건 시간을 쓰는 일', '본문'));
    await user.collection('dailyEntries').doc('20261201_b3').set(entry('2026-12-01', 'b3', '메밀꽃 필 무렵', '이효석',
      '달밤의 메밀밭이 눈앞에 그려졌다', '본문'));
  });

  testWidgets('01 홈', (tester) async {
    _phone(tester);
    addTearDown(tester.view.reset);
    final docs = (await db.collection('users/u1/books').orderBy('registeredAt', descending: true).get()).docs;
    await tester.pumpWidget(_app(Scaffold(
      bottomNavigationBar: AppBottomBar(selected: AppTab.home, onSelected: (_) {}),
      body: SafeArea(bottom: false, child: HomeDashboard(name: '개굴친구', current: docs.first, books: docs,
        talks: const {}, stories: 2, onTalk: () {}, onRegister: () {}, onBook: (_) {}, onArchive: () {},
        onRecommend: () {})))));
    await tester.pumpAndSettle();
    await _capture(tester, '${_out.path}/01_home.png');
  });

  testWidgets('02 이야기 시작', (tester) async {
    _phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(StoryBookPage(
      book: const {'title': '데미안', 'author': '헤르만 헤세', 'status': 'reading'}, stories: 2,
      pickTone: (_) async => true, start: () async => 's1', errorText: (_) => '', onReady: (_, _) {})));
    await tester.pumpAndSettle();
    await _capture(tester, '${_out.path}/02_story_start.png');
  });

  testWidgets('03 대화', (tester) async {
    _phone(tester);
    addTearDown(tester.view.reset);
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    final messages = <Map>[
      {'role': 'assistant', 'kind': 'opening', 'order': 0,
        'content': '지난번에 싱클레어가 크로머에게 끌려다니던 장면까지 이야기했지. 오늘 읽은 부분은 어땠어?'},
      {'role': 'user', 'kind': 'answer', 'order': 1,
        'content': '데미안이 나타나서 싱클레어를 도와주는 게 신기했어. 어떻게 알았을까?'},
      {'role': 'assistant', 'kind': 'reply', 'order': 2,
        'content': '맞아, 데미안은 싱클레어가 말하지 않은 걸 먼저 알아채는 인물로 그려져. 그래서 더 신비롭게 느껴지지.\n\n'
          '너는 누군가 네 마음을 먼저 알아봐 준 적이 있었어? 그때 어떤 기분이었는지 궁금해.',
        'choices': [const ConversationChoice('고마웠어').toMap(), const ConversationChoice('조금 무서웠어').toMap()]},
    ];
    reveal.show(id: 'last', text: messages.last['content'] as String, animate: false);
    await tester.pumpWidget(_app(Scaffold(body: SafeArea(child: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, bookTitle: '데미안', author: '헤르만 헤세',
      storyLabel: '세 번째 이야기', todayLabel: '오늘 · 12월 9일의 이야기', onHistory: () {},
      onSend: () {}, onTopic: () {}, onDraft: () {}, onChoice: (_) {})))));
    await tester.pumpAndSettle();
    await _capture(tester, '${_out.path}/03_chat.png');
    await tester.pumpWidget(const SizedBox());
    input.dispose();
    reveal.dispose();
  });

  testWidgets('04 나의 이야기(하루 카드)', (tester) async {
    _phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(DailyCardPage(uid: 'u1', entryId: '20261208_b1',
      repository: DailyEntryRepository(firestore: db, auth: _Auth()), storyCount: (_, _) async => 2)));
    await tester.pumpAndSettle();
    await _capture(tester, '${_out.path}/04_story_card.png');
  });

  testWidgets('05 독서일지', (tester) async {
    _phone(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Scaffold(
      bottomNavigationBar: AppBottomBar(selected: AppTab.calendar, onSelected: (_) {}),
      body: SafeArea(bottom: false, child: CalendarPage(uid: 'u1', today: DateTime(2026, 12, 9),
        entries: DailyEntryRepository(firestore: db, auth: _Auth()),
        shelf: ShelfRepository(firestore: db, auth: _Auth()), storyCount: (_, _) async => 1)))));
    await tester.pumpAndSettle();
    // 표지 사진이 없는 예시 책이라 달력 칸의 작은 대체 표지 대신, 날짜를 눌러
    // 그날 이야기를 바로 넘겨 보는 화면을 찍는다
    await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-08')));
    await tester.pumpAndSettle();
    await _capture(tester, '${_out.path}/05_calendar.png');
  });

  testWidgets('06 AI 도서 레시피', (tester) async {
    _phone(tester);
    addTearDown(tester.view.reset);
    final api = RecommendationApi(call: (data, requestId) async => {'id': 'rec1', 'books': [
      {'bookKey': '9788900000001', 'isbn': '9788900000001', 'title': '동백꽃', 'authors': ['김유정'],
        'reason': '「메밀꽃 필 무렵」처럼 시골 마을의 정이 묻어나는 짧은 이야기야. 웃음이 나다가도 마음 한쪽이 따뜻해져.',
        'source': 'ai', 'thumbnail': '', 'contents': '', 'tags': ['시골', '첫사랑']},
      {'bookKey': '9788900000002', 'isbn': '9788900000002', 'title': '봄봄', 'authors': ['김유정'],
        'reason': '감성 재료랑 잘 맞는 짧은 소설이야. 투박한 말투 속에 숨은 마음을 찾아보는 재미가 있어.',
        'source': 'ai', 'thumbnail': '', 'contents': ''},
      {'bookKey': '9788900000003', 'isbn': '9788900000003', 'title': '진달래꽃', 'authors': ['김소월'],
        'reason': '읽는 데 오래 걸리지 않으면서도 한 편 한 편 오래 곱씹게 되는 시집이야.',
        'source': 'ai', 'thumbnail': '', 'contents': ''},
    ]});
    await tester.pumpWidget(_app(RecipePage(uid: 'u1', api: api,
      loadRecent: (_) async => const [RecipeRecentBook('b3', '메밀꽃 필 무렵')],
      loadName: (_) async => '개굴친구')));
    await tester.pumpAndSettle();
    for (final chip in ['메밀꽃 필 무렵', '소설', '감성']) {
      await tester.ensureVisible(find.byKey(ValueKey('recipe-chip-$chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('recipe-chip-$chip')));
    }
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('recipe-next')));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _capture(tester, '${_out.path}/06_recipe.png');
  });

  testWidgets('그래픽 이미지 1024×500', (tester) async {
    tester.view.physicalSize = const Size(1024, 500);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(key: _shotKey, child: Directionality(textDirection: TextDirection.ltr,
      child: Container(color: AppColors.background, child: Stack(children: [
        Positioned(right: -30, bottom: -40, child: Container(width: 260, height: 260,
          decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle))),
        Row(children: [
          const SizedBox(width: 46),
          const Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text('개굴책방', maxLines: 1, style: TextStyle(fontFamily: 'Gaegu', fontSize: 72,
              fontWeight: FontWeight.w700, color: AppColors.primary, height: 1)))),
          Image.asset(AppArtwork.splashIllustration, width: 220, fit: BoxFit.contain),
          const SizedBox(width: 24),
        ]),
      ])))));
    await tester.pumpAndSettle();
    await _capture(tester, 'docs/store/feature_graphic_1024x500.png', ratio: 2);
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
