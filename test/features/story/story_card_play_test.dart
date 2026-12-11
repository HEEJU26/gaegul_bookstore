import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/app/app_navigation.dart';
import 'package:gaegulbook/features/story/review_story_view.dart';
import 'package:gaegulbook/features/story/story_card.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/core/design/story_card_style.dart';
import 'package:gaegulbook/features/story/story_details.dart';

/// 작성: 기존 개발팀
/// 변수: details
/// 목적: 달라진 생각까지 있는 테스트용 카드 정보.
const details = StoryDetails(summary: '참는 것도 하나의 선택이라고 느꼈다.',
  comment: '네 생각을 오래 간직해 보자.', frogIndex: 0,
  thoughtBefore: '답답했어', thoughtAfter: '여러 이유가 있었겠네');

/// 작성: 기존 개발팀
/// 함수: frame
/// 목적: 글자 배율을 정한 앱 틀 안에 위젯을 띄운다.
/// 인자: child — 띄울 위젯
///       scale — 글자 배율
Widget frame(Widget child, {double scale = 1}) => MaterialApp(
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context)
    .copyWith(textScaler: TextScaler.linear(scale)), child: child!),
  home: Scaffold(body: child));

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 19:39 · 박건준
/// 함수: main
/// 목적: 이야기 카드 보기·편집·이미지 내보내기(저장·공유) 동작을 확인한다.
void main() {
  testWidgets('이미지 저장 옆에 공유하기가 있고, 휴대폰 앱이 아니면 안내만 보인다', (tester) async {
    tester.view.physicalSize = const Size(380, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final exporting = <bool>[];
    await tester.pumpWidget(frame(ReviewStoryView(bookTitle: '신데렐라', author: '저자',
      body: '나는 등장인물의 선택을 다시 생각했다.', storyId: 'story-1', storyDetails: details,
      completed: true, blocked: false, highlights: const [], onHighlightsChanged: (_) {}, onEdit: () {},
      style: const StoryCardStyle(), hasUnsavedHighlights: false, onStyleChanged: (_) {}, onSave: () {}, onRecords: () {},
      onExportingChanged: exporting.add)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('story-save-image')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('story-share-image')));
    await tester.tap(find.byKey(const ValueKey('story-share-image')));
    await tester.pumpAndSettle();
    expect(find.text('이미지 공유는 안드로이드·아이폰 앱에서 할 수 있어.'), findsOneWidget);
    expect(exporting, [true, false]);
    debugDefaultTargetPlatformOverride = null;
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('보기 설정과 섹션 표시가 카드를 바꾸고 저장 안내가 이야기 탭을 연다', (tester) async {
    tester.view.physicalSize = const Size(380, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var style = const StoryCardStyle();
    var dirty = false, saved = false;
    final destinations = <String>[];
    await tester.pumpWidget(frame(AppNavigationScope(
      onHome: () => destinations.add('home'), onRecords: () => destinations.add('books'),
      onStories: () => destinations.add('stories'), child: StatefulBuilder(builder: (context, update) =>
        ReviewStoryView(bookTitle: '신데렐라', author: '저자',
          body: '나는 등장인물의 선택을 다시 생각했다.', storyId: 'story-1', storyDetails: details,
          completed: saved, blocked: false, highlights: const [],
          onHighlightsChanged: (_) {}, onEdit: () {}, style: style, hasUnsavedHighlights: dirty,
          onStyleChanged: (next) => update(() { style = next; dirty = true; }),
          onSave: () => update(() { saved = true; dirty = false; }),
          onRecords: () => AppNavigationScope.maybeOf(context)!.open(AppDestination.stories))))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('story-saved-banner')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('story-background-2')));
    await tester.tap(find.byKey(const ValueKey('story-background-2')));
    await tester.pump();
    expect(style.background, 2);
    for (final key in ['toggle-changed-thought', 'toggle-frog-comment']) {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key))); await tester.pump();
    }
    expect(find.byKey(const ValueKey('story-changed-thought')), findsNothing);
    expect(find.byKey(const ValueKey('story-frog-comment')), findsNothing);
    await tester.ensureVisible(find.text('이야기 저장하기'));
    await tester.tap(find.text('이야기 저장하기')); await tester.pump();
    expect(find.text('✓ 이야기 저장됨'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('story-saved-banner')));
    await tester.tap(find.byKey(const ValueKey('story-saved-banner'))); await tester.pump();
    expect(destinations, ['stories']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('짧은 화면에서 긴 이야기와 큰 글자가 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(frame(ReviewStoryView(bookTitle: '매우 긴 책 제목으로 줄바꿈 확인',
      author: '저자', body: List.filled(20, '여러 시선으로 생각해 봤다.').join('\n\n'),
      storyDetails: details, completed: false, blocked: false, highlights: const [],
      onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}, onRecords: () {}), scale: 2));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('이야기 저장하기')); await tester.pumpAndSettle();
    expect(find.text('이야기 저장하기').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('내 말을 고칠 때 다시 그려도 한글 조합 중인 글자가 유지된다', (tester) async {
    final controllers = List.generate(5, (_) => TextEditingController());
    for (final controller in controllers) { addTearDown(controller.dispose); }
    var done = 0;
    Widget editor() => frame(ReviewStoryEditor(bookTitle: '모순', author: '양귀자',
      titleController: controllers[0], bodyController: controllers[1], summaryController: controllers[2],
      beforeController: controllers[3], afterController: controllers[4], blocked: false,
      onChanged: () {}, onBack: () {}, onDone: () => done++));
    await tester.pumpWidget(editor());
    const composing = TextEditingValue(text: '내 생각은', selection: TextSelection.collapsed(offset: 5),
      composing: TextRange(start: 4, end: 5));
    controllers[2].value = composing;
    await tester.pumpWidget(editor());
    expect(controllers[2].value, composing);
    // 편집기 목록은 화면 밖 항목을 늦게 만들므로 버튼이 나올 때까지 스크롤한다.
    await tester.scrollUntilVisible(find.text('수정 완료'), 200,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    await tester.tap(find.text('수정 완료')); await tester.pump();
    expect(done, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('이미지 내보내기 영역에 화면 밖까지 카드 전체가 들어간다', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(frame(Stack(children: [
      Positioned.fill(child: OverflowBox(alignment: Alignment.topCenter,
        minWidth: 320, maxWidth: 320, minHeight: 0, maxHeight: double.infinity,
        child: RepaintBoundary(key: key, child: Material(child: StoryCard(
          bookTitle: '모순', author: '양귀자', storyId: 'image-test',
          body: List.filled(30, '한 줄씩 오래 남길 이야기').join('\n'), details: details))))),
      const Positioned.fill(child: ColoredBox(color: AppColors.background)),
    ])));
    await tester.pumpAndSettle();
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    expect(boundary.size.height, greaterThan(600));
    final image = await boundary.toImage(pixelRatio: 2);
    expect(image.height, (boundary.size.height * 2).ceil());
    image.dispose();
    expect(tester.takeException(), isNull);
  });
}
