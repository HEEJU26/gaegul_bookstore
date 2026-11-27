import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/app/library_navigation.dart';
import 'package:gaegul_bookshop/features/story/review_story_view.dart';
import 'package:gaegul_bookshop/features/story/story_details.dart';

/// 작성: 기존 개발팀
/// 변수: details
/// 목적: 달라진 생각까지 있는 테스트용 카드 정보.
const details = StoryDetails(summary: '같은 장면도 다르게 볼 수 있다는 생각이 들었다.',
  comment: '네 생각을 오래 간직해 보자.', frogIndex: 0,
  thoughtBefore: '답답했어', thoughtAfter: '여러 이유가 있었겠네');

/// 작성: 기존 개발팀
/// 함수: phone
/// 목적: 테스트 화면 크기를 정하고 끝나면 되돌린다.
/// 인자: tester — 위젯 테스트 도구
///       size — 화면 크기(논리 픽셀)
void phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: 이야기 카드 저장 안내, 전체 화면 모드, 큰 글자·짧은 화면 배치를
///       확인한다.
void main() {
  testWidgets('저장 안내는 저장 확인을 기다리고 그 링크가 이야기 탭을 연다', (tester) async {
    phone(tester, const Size(350, 770));
    var saved = false, dirty = false;
    var sequence = 0, requests = 0;
    final destinations = <String>[];
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LibraryNavigationScope(
      onHome: () => destinations.add('home'), onRecords: () => destinations.add('books'),
      onStories: () => destinations.add('stories'),
      child: StatefulBuilder(builder: (context, change) {
        update = change;
        return ReviewStoryView(bookTitle: '모순', author: '양귀자', title: '다른 시선',
          body: '나는 이야기를 통해 다른 시선도 생각해 봤다.', storyDetails: details,
          completed: saved, hasUnsavedHighlights: dirty, saveSequence: sequence,
          blocked: false, highlights: const [], onHighlightsChanged: (_) {}, onEdit: () {},
          onSave: () => requests++,
          onRecords: () => LibraryNavigationScope.maybeOf(context)!.open(LibraryDestination.stories));
      })))));
    await tester.pumpAndSettle();
    final frame = tester.getSize(find.byKey(const ValueKey('story-card-frame')));
    expect(frame.width, closeTo(260 * 350 / 360, 2));
    await tester.ensureVisible(find.text('📌 책갈피로 저장'));
    await tester.tap(find.text('📌 책갈피로 저장')); await tester.pump();
    expect(requests, 1);
    expect(find.byKey(const ValueKey('story-saved-banner')), findsNothing);
    expect(find.byKey(const ValueKey('story-save-toast')), findsNothing);

    update(() { saved = true; sequence++; });
    await tester.pump(); await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('✓ 책갈피로 저장됨'), findsOneWidget);
    expect(find.byKey(const ValueKey('story-save-toast')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('story-saved-banner')));
    await tester.tap(find.byKey(const ValueKey('story-saved-banner'))); await tester.pump();
    expect(destinations, ['stories']);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('story-save-toast')), findsNothing);
    expect(find.byKey(const ValueKey('story-saved-banner')), findsOneWidget);

    update(() => dirty = true); await tester.pump();
    expect(find.byKey(const ValueKey('story-saved-banner')), findsNothing);
    expect(find.text('📌 책갈피로 저장'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('전체 화면 이야기에서 나오면 하단 탭이 돌아온다', (tester) async {
    final presentation = StoryPresentationController();
    addTearDown(presentation.dispose);
    var active = false, attached = true;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home: LibraryNavigationScope(
      onHome: () {}, onRecords: () {}, storyPresentation: presentation,
      child: StatefulBuilder(builder: (context, change) {
        update = change;
        return Scaffold(body: attached ? StoryPageMode(active: active, child: const Text('story'))
          : const Text('archive'), bottomNavigationBar: ValueListenableBuilder<bool>(
            valueListenable: presentation, builder: (_, fullPage, _) => fullPage
              ? const SizedBox.shrink() : const Text('home / archive / my page')));
      }))));
    await tester.pumpAndSettle();
    expect(find.text('home / archive / my page'), findsOneWidget);
    update(() => active = true); await tester.pumpAndSettle();
    expect(find.text('home / archive / my page'), findsNothing);
    update(() => attached = false); await tester.pumpAndSettle();
    expect(find.text('home / archive / my page'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('큰 글자와 긴 이야기가 짧은 화면에서 넘치지 않고 스크롤된다', (tester) async {
    phone(tester, const Size(320, 420));
    await tester.pumpWidget(MaterialApp(builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)), child: child!),
      home: Scaffold(body: ReviewStoryView(bookTitle: '길게 이어지는 책 제목', author: '저자',
        title: '내 이야기', body: List.filled(25, '서로 다른 시선으로 다시 생각해 보았다.').join('\n\n'),
        storyDetails: details, completed: false, blocked: false,
        highlights: const [], onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}, onRecords: () {}))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('📌 책갈피로 저장')); await tester.pumpAndSettle();
    expect(find.text('📌 책갈피로 저장').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 412.0]) {
    testWidgets('너비 $width에서도 종이와 본문 글자 비율이 같다', (tester) async {
      phone(tester, Size(width, 920));
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReviewStoryView(
        bookTitle: '신데렐라', author: '샤를 페로', title: '다시 생각한 선택',
        body: '그 사람에게는 다른 이유가 있었을지도 모르겠다.', storyDetails: details,
        completed: false, blocked: false, highlights: const [],
        onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}, onRecords: () {}))));
      await tester.pumpAndSettle();
      final scale = width / 360;
      final frame = tester.getRect(find.byKey(const ValueKey('story-card-frame')));
      final paper = tester.getRect(find.byKey(const ValueKey('story-card-paper')));
      final toolbar = tester.getRect(find.byKey(const ValueKey('story-card-toolbar')));
      expect(frame.width, closeTo(260 * scale, 1));
      expect(paper.width, closeTo(230 * scale, 1));
      expect(frame.center.dx, closeTo(width / 2, 1));
      expect(toolbar.width, closeTo(275 * scale, 1));
      expect(toolbar.top - frame.bottom, closeTo(10 * scale, 1));
      final body = tester.widget<SelectableText>(find.byKey(const ValueKey('highlight-body-0')));
      expect(body.style!.fontSize, closeTo(11 * scale, .01));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('짧은 예전 이야기에 키 큰 빈 종이나 화면 높이만 한 버튼 간격이 없다', (tester) async {
    phone(tester, const Size(360, 1100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReviewStoryView(
      bookTitle: '나의 책', author: '저자', title: '나의 이야기', body: '마지막 장면이 기억에 남았다.',
      completed: false, blocked: false, highlights: const [],
      onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}, onRecords: () {}))));
    await tester.pumpAndSettle();
    final paper = tester.getSize(find.byKey(const ValueKey('story-card-paper')));
    final toggles = tester.getRect(find.byKey(const ValueKey('story-option-toggles')));
    final actions = tester.getRect(find.byKey(const ValueKey('story-action-buttons')));
    expect(paper.height, lessThan(280));
    expect(actions.top - toggles.bottom, closeTo(44, 1));
    expect(actions.bottom, lessThan(700));
    expect(find.byKey(const ValueKey('story-changed-thought')), findsNothing);
    final toggle = tester.widget<FilterChip>(find.byKey(const ValueKey('toggle-changed-thought')));
    expect(toggle.selected, isFalse);
    expect(tester.takeException(), isNull);
  });
}
