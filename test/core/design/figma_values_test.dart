import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/app/app_bottom_bar.dart';
import 'package:gaegulbook/app/app_tab.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/core/design/app_shapes.dart';
import 'package:gaegulbook/core/design/design_scale.dart';
import 'package:gaegulbook/core/design/app_text.dart';
import 'package:gaegulbook/core/design/app_theme.dart';
import 'package:gaegulbook/core/widgets/app_bar_title.dart';
import 'package:gaegulbook/core/widgets/loading_progress_scene.dart';
import 'package:gaegulbook/core/widgets/pick_chip.dart';
import 'package:gaegulbook/features/calendar/calendar_page.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/previous_conversation.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';
import 'package:gaegulbook/features/home/first_book_home.dart';
import 'package:gaegulbook/features/home/home_dashboard.dart';
import 'package:gaegulbook/features/home/home_recommendation_cards.dart';
import 'package:gaegulbook/features/recommendation/recommendation_cards.dart';
import 'package:gaegulbook/features/profile/policy_menu.dart';
import 'package:gaegulbook/features/story/story_book_header.dart';
import 'package:gaegulbook/features/story/story_card.dart';

import '../../../tool/store/flow_screens_test.dart' as flow;

/// 작성: 2026-12-15 08:51 · 박건준
/// 변수: _checked
/// 목적: 크기를 잰 장면("폴더 번호"). 장면이 바뀌어 재지 못하면 알 수 있게
///       마지막에 확인한다(15h).
final _checked = <String>{};

/// 작성: 2026-12-15 16:19 · 박건준
/// 변수: _titled
/// 목적: 앱 바 제목 높이를 잰 장면(15k).
final _titled = <String>{};

/// 작성: 2026-12-15 16:19 · 박건준
/// 함수: _checkTitle
/// 목적: 장면의 앱 바 제목(`AppBarTitle`, 15 글자)이 피그마 높이인지 잰다.
///       글줄 가운데가 상태 표시줄 아래 23.7(54 + 23.7 = 77.7, ±1)이면 글자
///       윤곽은 y 71.0~83.7이다(402 화면 모음 그림에서 확인, 15k).
/// 인자: tester — 위젯 테스터
///       scene — 장면 이름
void _checkTitle(WidgetTester tester, String scene) {
  final titles = find.byWidgetPredicate((w) => w is AppBarTitle && w.style.fontSize == 15);
  if (titles.evaluate().isEmpty) return;
  final text = find.descendant(of: titles.first, matching: find.byType(Text));
  expect(tester.getRect(text).center.dy, closeTo(54 + AppShapes.appBarTitleCenter, 1), reason: '$scene 제목 높이');
  _titled.add(scene);
}

/// 작성: 2026-12-15 08:51 · 박건준
/// 함수: _button
/// 목적: 글을 가진 버튼(`ButtonStyleButton`)을 찾는다.
/// 인자: label — 버튼 글
Finder _button(String label) => find.ancestor(of: find.text(label), matching: find.byWidgetPredicate(
    (w) => w is ButtonStyleButton)).first;

/// 작성: 2026-12-15 08:51 · 박건준
/// 수정: 2026-12-15 16:38 · 박건준
/// 함수: _checkSizes
/// 목적: 화면 모음 장면(402×874)에서 15h 피그마 크기를 잰다. 하루 카드 버튼
///       158×51(x 34.5·210.5), 대화 "이야기 만들기" 알약 137×40·선택지 칩 높이
///       39·입력칸 348×50, 시작 시트 칸 161×79와 처음 고른 "새 이야기",
///       연령대 칩 84×35 한 줄 4개, 입력칸 338×52(닉네임·내 정보 수정),
///       기록 보관소 이야기 카드 355×176. 15i: 책 화면 칩 120×22 연두
///       `#EBEFDE`·그림자 없음, 마이페이지·약관 및 정책 설정 줄 간격 58과 선
///       `#E0E0E0`. 15k: 마이페이지 프로필 카드 높이 269·통계 카드 102·점 줄
///       가운데가 카드 위에서 132.5, 대화 날짜 선이 "이전 대화" 버튼 아래
///       끝에서 34, 모든 장면의 앱 바 제목 높이(`_checkTitle`), 통계 칸
///       사이 선 x 147.5·259.5, 하루 카드 스위치 23×14·x 159.
/// 인자: tester — 위젯 테스터
///       folder — 장면 폴더
///       n — 장면 번호
Future<void> _checkSizes(WidgetTester tester, String folder, int n) async {
  final scene = '$folder $n';
  _checkTitle(tester, scene);
  switch (scene) {
    case '시작 5' || '마이페이지 3':
      expect(tester.getSize(find.byType(InputDecorator).first), const Size(338, 52), reason: '$scene 입력칸');
    case '시작 9':
      final first = tester.getRect(find.widgetWithText(PickChip, '10대'));
      expect(first.size, const Size(84, 35), reason: '연령대 칩');
      for (final age in ['20대', '30대', '40대']) {
        expect(tester.getRect(find.widgetWithText(PickChip, age)).top, first.top, reason: '$age 같은 줄');
      }
      expect(tester.getRect(find.widgetWithText(PickChip, '50대')).top, greaterThan(first.top), reason: '50대 다음 줄');
    case '이야기 1':
      expect(tester.getSize(find.byKey(const ValueKey('story-start-fresh'))), const Size(161, 79), reason: '시작 칸');
      final fresh = find.ancestor(of: find.byKey(const ValueKey('story-start-fresh')), matching: find.byType(Semantics));
      expect(tester.widget<Semantics>(fresh.first).properties.selected, isTrue, reason: '처음 고른 칸은 새 이야기');
      expect(tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('story-start-button'))).onPressed, isNotNull,
        reason: '시작 버튼 켜짐');
    case '이야기 6':
      final pill = tester.getSize(find.byKey(const ValueKey('conversation-make-story')));
      expect(pill.width, greaterThanOrEqualTo(137), reason: '이야기 만들기 폭');
      expect(pill.height, 40, reason: '이야기 만들기 높이');
      expect(tester.getSize(find.byKey(const ValueKey('conversation-other-question'))).height, 39, reason: '칩 높이');
      final input = find.descendant(of: find.byKey(const ValueKey('conversation-input-slot')),
        matching: find.byType(Container)).first;
      expect(tester.getSize(input), const Size(348, 50), reason: '입력칸');
      // 15k: 보이는 버튼(높이 29.5)은 누르는 자리 48 가운데에 있다
      final history = tester.getRect(find.byKey(const ValueKey('conversation-history')));
      final line = tester.getRect(find.descendant(of: find.byType(ConversationDateDivider),
        matching: find.byType(Divider)).first).center.dy;
      expect(line - (history.center.dy + 29.5 / 2), closeTo(34, .5), reason: '버튼 아래 → 날짜 선 34');
    case '이야기 11':
      final edit = tester.getRect(_button('이야기 수정하기'));
      final save = tester.getRect(_button('이야기 저장하기'));
      expect(edit.size, const Size(158, 51), reason: '수정하기');
      expect(save.size, const Size(158, 51), reason: '저장하기');
      expect(edit.left, closeTo(34.5, .01), reason: '수정하기 x');
      expect(save.left, closeTo(210.5, .01), reason: '저장하기 x');
      // 15k: 카드 섹션 스위치는 23×14 작은 알약이고 두 줄 모두 x 159
      for (final key in ['toggle-changed-thought', 'toggle-frog-comment']) {
        final toggle = tester.getRect(find.byKey(ValueKey(key)));
        expect(toggle.size.width, closeTo(23, .5), reason: '$key 폭');
        expect(toggle.size.height, closeTo(14, .5), reason: '$key 높이');
        expect(toggle.left, closeTo(159, 1), reason: '$key x');
      }
    case '이야기 2':
      final chip = find.byKey(const ValueKey('story-book-count'));
      expect(tester.getSize(chip), const Size(120, 22), reason: '책 화면 칩');
      expect(tester.widget<StoryChip>(chip).fill, AppColors.resultCard, reason: '책 화면 칩 #EBEFDE(15i)');
      expect(tester.widget<StoryChip>(chip).shadow, isEmpty, reason: '책 화면 칩 그림자 없음');
    case '마이페이지 1':
      Rect panel(Finder inside) => tester.getRect(find.ancestor(of: inside, matching: find.byWidgetPredicate((w) =>
        w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).border != null)).first);
      final card = panel(find.byKey(const ValueKey('friendship-label')));
      final stats = panel(find.text('함께한 날'));
      expect(card.height, closeTo(269, .01), reason: '프로필 카드 높이');
      expect(stats.height, closeTo(102, .01), reason: '통계 카드 높이');
      expect(stats.top - card.bottom, closeTo(22, .01), reason: '카드 사이');
      final dot = tester.getRect(find.byType(AnimatedContainer).at(1)).center.dy;
      expect(dot - card.top, closeTo(132.5, .5), reason: '점 줄 가운데');
      final lines = find.byWidgetPredicate((w) => w is Container && w.color == const Color(0xFFD8C8AF));
      expect(lines, findsNWidgets(2), reason: '통계 칸 사이 선');
      expect(tester.getRect(lines.at(0)).left, closeTo(147.5, .5), reason: '첫 선 x');
      expect(tester.getRect(lines.at(1)).left, closeTo(259.5, .5), reason: '둘째 선 x');
      expect(tester.getRect(lines.at(0)).center.dy - stats.top, closeTo(51.5, .5), reason: '선 가운데 높이');
    case '마이페이지 2' || '마이페이지 4':
      final lines = tester.widgetList<Divider>(find.byType(Divider)).toList();
      final ys = [for (var i = 0; i < lines.length; i++) tester.getTopLeft(find.byType(Divider).at(i)).dy]..sort();
      expect(lines.every((d) => d.color == AppColors.settingLine), isTrue, reason: '$scene 선 #E0E0E0');
      expect(ys.length, greaterThanOrEqualTo(scene == '마이페이지 2' ? 4 : 3), reason: '$scene 선 개수');
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i] - ys[i - 1], closeTo(settingRowHeight + 1, .01), reason: '$scene 줄 간격 58');
      }
    case '기록보관소 2':
      final card = tester.getSize(find.byWidgetPredicate((w) => w is Material && w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('archive-story-card-')).first);
      expect(card.width, 355, reason: '이야기 카드 폭');
      expect(card.height, greaterThanOrEqualTo(176), reason: '이야기 카드 높이');
    default:
      return;
  }
  _checked.add(scene);
}

/// 작성: 2026-12-15 00:55 · 박건준
/// 함수: _paragraphStyle
/// 목적: 화면에 그려진 글의 최종 글자 모양(테마·버튼 글자 모양을 합친 값)을
///       읽는다.
/// 인자: tester — 위젯 테스터
///       text — 찾을 글. 여러 번 나오면 마지막 것(표지 안 제목 뒤의 머리말 글)
/// 반환: 그 글 문단의 맨 바깥 글자 모양
TextStyle _paragraphStyle(WidgetTester tester, String text) =>
    (tester.renderObject<RenderParagraph>(find.text(text).last).text as TextSpan).style!;

/// 작성: 2026-12-15 00:55 · 박건준
/// 함수: _spanStyle
/// 목적: `Text.rich` 안 한 조각의 글자 모양을 바깥 모양과 합쳐 읽는다.
/// 인자: tester — 위젯 테스터
///       whole — 문단 전체 글(`find.text`로 찾는다)
///       piece — 찾을 조각 글
/// 반환: 그 조각의 최종 글자 모양
TextStyle _spanStyle(WidgetTester tester, String whole, String piece) {
  final root = tester.renderObject<RenderParagraph>(find.text(whole)).text as TextSpan;
  TextStyle? found;
  // 조각을 찾을 때까지 위에서부터 모양을 합쳐 내려간다
  void walk(InlineSpan span, TextStyle inherited) {
    if (found != null || span is! TextSpan) return;
    final style = inherited.merge(span.style);
    if (span.text == piece) {
      found = style;
      return;
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      walk(child, style);
    }
  }
  walk(root, const TextStyle());
  return found!;
}

/// 작성: 2026-12-15 00:55 · 박건준
/// 함수: _expectValue
/// 목적: 글자 크기·굵기·색이 피그마 글자값 표 값인지 본다.
/// 인자: style — 확인할 글자 모양
///       size — 크기
///       weight — 굵기
///       color — 색
///       reason — 실패할 때 보일 글
void _expectValue(TextStyle style, double size, FontWeight weight, Color color, String reason) {
  expect(style.fontSize, size, reason: '$reason 크기');
  expect(style.fontWeight ?? FontWeight.w400, weight, reason: '$reason 굵기');
  expect(style.color, color, reason: '$reason 색');
}

/// 작성: 2026-12-15 00:55 · 박건준
/// 수정: 2026-12-15 02:07 · 박건준
/// 함수: main
/// 목적: 대표 글(하단 탭·화면 제목·홈·시트·대화·이야기 머리말·로딩·칩·추천
///       머리말)의 크기·굵기·색이 피그마 글자값 표(`docs/design/피그마_글자값_
///       2026-12.md`, 15g) 값인지, 대표 도형(반경·크기·채움)이 피그마 배치값
///       표(`docs/design/피그마_배치값_2026-12.md`) 값인지 확인한다. 화면은
///       피그마 프레임과 같은 폭 402다.
void main() {
  /// 화면을 피그마 프레임 크기(402×874)로 둔다
  void figmaFrame(WidgetTester tester) {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  test('색 이름과 앱 바 제목·카드 글자 배율이 표 값이다', () {
    expect(AppColors.tabText, const Color(0xFF968A78));
    expect(AppColors.tabIcon, const Color(0xFFA38A6B));
    expect(AppColors.grayAuthor, const Color(0xFF787878));
    expect(AppColors.graySegment, const Color(0xFF515151));
    expect(AppColors.surface, const Color(0xFFFEFBF7));
    _expectValue(AppText.appBarTitle, 15, FontWeight.w500, AppColors.primary, '앱 바 제목');
    expect(AppTheme.light().appBarTheme.titleTextStyle, AppText.appBarTitle);
    // 이야기 카드 글자는 화면 폭 402에서 표 값이 된다
    expect(storyFigmaSize(12, storyLayoutScale(402)), closeTo(12, 1e-9));
  });

  testWidgets('하단 탭: 이름 10, 고른 탭 주색 medium, 나머지 #968A78 regular', (tester) async {
    figmaFrame(tester);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(
      bottomNavigationBar: AppBottomBar(selected: AppTab.home, onSelected: (_) {}))));
    _expectValue(_paragraphStyle(tester, '홈'), 10, FontWeight.w500, AppColors.primary, '고른 탭');
    _expectValue(_paragraphStyle(tester, '독서일지'), 10, FontWeight.w400, AppColors.tabText, '나머지 탭');
  });

  testWidgets('홈: 로고·인사말·내 책장·책 꽂기·도서 추천 시트', (tester) async {
    figmaFrame(tester);
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1/books/b1').set({'title': '모순', 'author': '양귀자', 'status': 'reading'});
    final docs = (await db.collection('users/u1/books').get()).docs;
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: Builder(
      builder: (context) => HomeDashboard(name: '테스터', current: docs.first, books: docs, talks: const {},
        onTalk: () {}, onRegister: () {}, onBook: (_) {}, onArchive: () {},
        onRecommend: () => showHomeRecommendationSheet(context, onTaste: () {}, onRecipe: () {}))))));
    await tester.pumpAndSettle();
    _expectValue(_paragraphStyle(tester, '개굴책방'), 20, FontWeight.w600, AppColors.primary, '로고');
    const greeting = '테스터님,\n오늘도 함께 독서해요';
    _expectValue(_spanStyle(tester, greeting, '테스터'), 20, FontWeight.w700, AppColors.black, '닉네임');
    _expectValue(_spanStyle(tester, greeting, '님,\n오늘도 함께 독서해요'), 18, FontWeight.w500, AppColors.black,
      '인사말');
    _expectValue(_paragraphStyle(tester, '내 책장'), 18, FontWeight.w500, AppColors.black, '내 책장');
    expect(find.text('+ 책 꽂기'), findsNWidgets(2));
    final add = (tester.renderObject<RenderParagraph>(find.text('+ 책 꽂기').first).text as TextSpan).style!;
    _expectValue(add, 11, FontWeight.w500, AppColors.primary, '책 꽂기');
    await tester.tap(find.byKey(const ValueKey('home-recommend-button')));
    await tester.pumpAndSettle();
    _expectValue(_paragraphStyle(tester, '도서 추천'), 20, FontWeight.w500, AppColors.black, '시트 제목');
    _expectValue(_paragraphStyle(tester, '취향 저격'), 18, FontWeight.w500, AppColors.black, '시트 카드 제목');
  });

  testWidgets('책 없는 홈: 첫 책 카드 제목 20 semibold 흰색, 등록 15 semibold', (tester) async {
    figmaFrame(tester);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: FirstBookHome(name: '테스터',
      onRegister: () {}, onRecommend: () {}))));
    _expectValue(_paragraphStyle(tester, '첫 칸에 꽂을 책은 뭔가요?'), 20, FontWeight.w600, Colors.white, '카드 제목');
    _expectValue(_paragraphStyle(tester, '+ 책 등록하기'), 15, FontWeight.w600, AppColors.black, '등록 버튼');
  });

  testWidgets('대화: "N번째 이야기" 칩 9 medium #212121, 이전 대화 버튼 11 #766B5A, 날짜 11 #AAA08F',
      (tester) async {
    figmaFrame(tester);
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: ConversationChat(
      messages: const [{'role': 'assistant', 'content': '오늘 읽은 부분 어땠어?'}], controller: input, reveal: reveal,
      poses: FrogPoseController(), blocked: false, thinking: false, bookTitle: '당신 인생의 이야기', author: '테드 창',
      storyLabel: '두 번째 이야기', todayLabel: '오늘 · 12월 9일의 이야기', onHistory: () {},
      onSend: () {}, onTopic: () {}, onDraft: () {}))));
    await tester.pumpAndSettle();
    _expectValue(_paragraphStyle(tester, '두 번째 이야기'), 9, FontWeight.w500, AppColors.chipInk, '칩');
    _expectValue(_paragraphStyle(tester, '당신 인생의 이야기'), 18, FontWeight.w600, AppColors.black, '책 제목');
    _expectValue(_paragraphStyle(tester, '테드 창'), 12, FontWeight.w400, AppColors.grayAuthor, '저자');
    _expectValue(_paragraphStyle(tester, '이전 대화 처음부터 보기'), 11, FontWeight.w400, const Color(0xFF766B5A),
      '이전 대화 버튼');
    _expectValue(_paragraphStyle(tester, '오늘 · 12월 9일의 이야기'), 11, FontWeight.w400, const Color(0xFFAAA08F),
      '날짜 구분선');
    await tester.pumpWidget(const SizedBox());
    input.dispose();
    reveal.dispose();
  });

  testWidgets('이야기 카드 머리말: 제목 20 semibold, 저자 11 #7B7B7B', (tester) async {
    figmaFrame(tester);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: StoryBookHeader(title: '모순', author: '양귀자',
      coverUrl: '', chip: '두 번째 이야기', chipOnTop: true))));
    _expectValue(_paragraphStyle(tester, '모순'), 20, FontWeight.w600, AppColors.black, '카드 책 제목');
    _expectValue(_paragraphStyle(tester, '양귀자'), 11, FontWeight.w400, AppColors.grayCaption, '카드 저자');
  });

  testWidgets('독서일지 머리말·막대형 로딩·고르기 칩·이야기 칩·추천 머리말', (tester) async {
    figmaFrame(tester);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: ListView(children: [
      const CalendarHeading(),
      const LoadingProgressScene(title: '개굴이가 취향을\n살펴보고 있어요', message: '잠시만 기다려 주세요 · · ·', value: .5),
      const PickChip(label: '조금 지쳤어요', selected: true),
      const PickChip(label: '행복해요'),
      const StoryChip('읽는 중 · 이야기 1', icon: null),
      const RecommendationHeading(name: '테스터', text: '을 위한 추천 리스트', art: SizedBox()),
    ]))));
    _expectValue(_paragraphStyle(tester, '독서 일지'), 15, FontWeight.w500, AppColors.primary, '독서 일지');
    _expectValue(_paragraphStyle(tester, '개굴이가 취향을\n살펴보고 있어요'), 24, FontWeight.w500, AppColors.black,
      '로딩 제목');
    _expectValue(_paragraphStyle(tester, '잠시만 기다려 주세요 · · ·'), 14, FontWeight.w500, AppColors.grayLoading,
      '로딩 안내');
    _expectValue(_paragraphStyle(tester, '조금 지쳤어요'), 14, FontWeight.w500, AppColors.primary, '고른 칩');
    _expectValue(_paragraphStyle(tester, '행복해요'), 14, FontWeight.w400, AppColors.black, '고르지 않은 칩');
    _expectValue(_paragraphStyle(tester, '읽는 중 · 이야기 1'), 11, FontWeight.w400, AppColors.black, '이야기 칩');
    const heading = '테스터님을 위한 추천 리스트';
    _expectValue(_spanStyle(tester, heading, '테스터님'), 15, FontWeight.w600, AppColors.primary, '추천 이름');
    _expectValue(_spanStyle(tester, heading, '을 위한 추천 리스트'), 15, FontWeight.w500, AppColors.black,
      '추천 머리말');
  });

  test('도형 이름: 반경·버튼 높이·그림자·반응형 기준이 표 값이다', () {
    expect(AppShapes.mainButtonHeight, 56);
    expect(AppShapes.tileRadius, BorderRadius.circular(14.5));
    expect(AppShapes.panelRadius, BorderRadius.circular(19.5));
    expect(AppShapes.loginRadius, BorderRadius.circular(9.5));
    expect(AppShapes.coverRadius, BorderRadius.circular(3));
    expect(AppShapes.chipShadow.single.offset, const Offset(0, 2));
    expect(AppShapes.liftShadow.single.blurRadius, 5);
    expect(AppColors.tileBorder, const Color(0xFFC7C7C7));
    expect(AppColors.sand, const Color(0xFFE6E0D0));
    expect(AppColors.shelfLine, const Color(0xFFBAB1A2));
    expect(DesignScale.figmaWidth, 402);
    expect(DesignScale.contentMaxWidth, 480);
  });

  testWidgets('도형: 이야기 칩 120×22, 고르기 칩 104×43, 로딩 막대 265×13, 태그 42×17, 날짜 선', (tester) async {
    figmaFrame(tester);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: ListView(children: [
      Center(child: StoryChip('읽는 중', icon: null, shadow: AppShapes.chipShadow, minWidth: 120,
        key: const ValueKey('chip'))),
      const Center(child: PickChip(label: '행복', key: ValueKey('pick'))),
      const LoadingProgressScene(title: '정리 중', message: '모으는 중', value: .3),
      Center(child: KeyedSubtree(key: const ValueKey('tag'), child: recommendationTag('#성장'))),
      const ConversationDateDivider(label: '오늘'),
    ]))));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('chip'))), const Size(120, 22));
    final pick = tester.getSize(find.byKey(const ValueKey('pick')));
    expect(pick.width, greaterThanOrEqualTo(104));
    expect(pick.height, 43);
    expect(tester.getSize(find.byKey(const ValueKey('loading-progress-bar'))), const Size(265, 13));
    final tag = tester.getSize(find.byKey(const ValueKey('tag')));
    expect(tag.width, greaterThanOrEqualTo(42));
    expect(tag.height, greaterThanOrEqualTo(17));
    final line = tester.widget<Divider>(find.byType(Divider).first);
    expect(line.color, const Color(0xFFCABFAF));
  });

  // 15h: 화면 모음 장면을 피그마 프레임(402×874, 상태 표시줄 54·제스처 막대
  // 34)으로 띄워 크기를 잰다
  group('15h 크기', () => flow.registerFlowScreens(flow.FlowConfig(size: const Size(402, 874), outRoot: null,
    topInset: 54, bottomInset: 34, check: _checkSizes, only: const {
      '5 닉네임', '9 성별·연령대', '1 오늘은 어떤 이야기를 할까요', '6 대화',
      '11 하루 카드 아래쪽([이야기 수정하기] [이야기 저장하기])', '2 이야기', '3 내 정보 수정',
      '2 책 화면', '1·2 마이페이지', '4 약관 및 정책',
    })));
  test('15h·15i·15k 크기를 잰 장면이 11개다', () => expect(_checked,
    {'시작 5', '시작 9', '이야기 1', '이야기 6', '이야기 11', '기록보관소 2', '마이페이지 3',
      '이야기 2', '마이페이지 2', '마이페이지 4', '마이페이지 1'}));
  test('15k 앱 바 제목 높이를 잰 장면(탭 첫 화면·밀려 들어오는 화면·대화)', () => expect(_titled,
    containsAll(['이야기 2', '이야기 6', '이야기 11', '마이페이지 1', '마이페이지 2', '마이페이지 3', '마이페이지 4'])));
}
