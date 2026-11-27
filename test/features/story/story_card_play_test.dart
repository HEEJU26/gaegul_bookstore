import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/app/library_navigation.dart';
import 'package:gaegul_bookshop/features/story/review_story_view.dart';
import 'package:gaegul_bookshop/features/story/story_card.dart';
import 'package:gaegul_bookshop/core/design/story_card_style.dart';
import 'package:gaegul_bookshop/features/story/story_details.dart';

const details = StoryDetails(summary: '참는 것도 하나의 선택이라고 느꼈다.',
  comment: '네 생각을 오래 간직해 보자.', frogIndex: 0,
  thoughtBefore: '답답했어', thoughtAfter: '여러 이유가 있었겠네');

Widget frame(Widget child, {double scale = 1}) => MaterialApp(
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context)
    .copyWith(textScaler: TextScaler.linear(scale)), child: child!),
  home: Scaffold(body: child));

void main() {
  testWidgets('style and optional sections change the card; saved banner opens stories', (tester) async {
    tester.view.physicalSize = const Size(380, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var style = const StoryCardStyle();
    var dirty = false, saved = false;
    final destinations = <String>[];
    await tester.pumpWidget(frame(LibraryNavigationScope(
      onHome: () => destinations.add('home'), onRecords: () => destinations.add('books'),
      onStories: () => destinations.add('stories'), child: StatefulBuilder(builder: (context, update) =>
        ReviewStoryView(bookTitle: '신데렐라', author: '저자', title: '참는 것도 선택',
          body: '나는 등장인물의 선택을 다시 생각했다.', storyId: 'story-1', storyDetails: details,
          completed: saved, blocked: false, highlights: const [],
          onHighlightsChanged: (_) {}, onEdit: () {}, style: style, hasUnsavedHighlights: dirty,
          onStyleChanged: (next) => update(() { style = next; dirty = true; }),
          onSave: () => update(() { saved = true; dirty = false; }),
          onRecords: () => LibraryNavigationScope.maybeOf(context)!.open(LibraryDestination.stories))))));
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
    await tester.ensureVisible(find.text('📌 책갈피로 저장'));
    await tester.tap(find.text('📌 책갈피로 저장')); await tester.pump();
    expect(find.text('✓ 책갈피로 저장됨'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('story-saved-banner')));
    await tester.tap(find.byKey(const ValueKey('story-saved-banner'))); await tester.pump();
    expect(destinations, ['stories']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long story and large text on a short screen do not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(frame(ReviewStoryView(bookTitle: '매우 긴 책 제목으로 줄바꿈 확인',
      author: '저자', title: '나의 생각', body: List.filled(20, '여러 시선으로 생각해 봤다.').join('\n\n'),
      storyDetails: details, completed: false, blocked: false, highlights: const [],
      onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}, onRecords: () {}), scale: 2));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('📌 책갈피로 저장')); await tester.pumpAndSettle();
    expect(find.text('📌 책갈피로 저장').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing my words preserves Korean composition across rebuilds', (tester) async {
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

  testWidgets('export boundary includes the full card beyond the viewport', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(frame(Stack(children: [
      Positioned.fill(child: OverflowBox(alignment: Alignment.topCenter,
        minWidth: 320, maxWidth: 320, minHeight: 0, maxHeight: double.infinity,
        child: RepaintBoundary(key: key, child: Material(child: StoryCard(
          bookTitle: '모순', author: '양귀자', title: '나의 이야기', storyId: 'image-test',
          body: List.filled(30, '한 줄씩 오래 남길 이야기').join('\n'), details: details))))),
      const Positioned.fill(child: ColoredBox(color: storyBackground)),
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
