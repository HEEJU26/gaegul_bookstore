import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/app/app_navigation.dart';
import 'package:gaegulbook/features/story/review_story_view.dart';
import 'package:gaegulbook/features/story/story_details.dart';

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
/// 수정: 2026-12-15 10:36 · 박건준
/// 함수: main
/// 목적: 이야기 카드 저장 버튼(15d: 늘 같은 글, 저장 안내 줄 없음), 이야기
///       탭 맞춰 열기, 전체 화면 모드, 큰 글자·짧은 화면 배치, 피그마 카드
///       값(15h: 종이 353·도구 띠 260×33·카드 아래 개굴이)을 확인한다.
void main() {
  testWidgets('이야기 저장하기는 늘 같은 글로 누를 수 있고 저장 안내 줄·출처 줄이 없다', (tester) async {
    phone(tester, const Size(350, 770));
    var requests = 0, blocked = false;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(builder: (context, change) {
      update = change;
      return ReviewStoryView(bookTitle: '모순', author: '양귀자',
        body: '나는 이야기를 통해 다른 시선도 생각해 봤다.', storyDetails: details,
        blocked: blocked, highlights: const [], onHighlightsChanged: (_) {}, onEdit: () {},
        onSave: () => requests++);
    }))));
    await tester.pumpAndSettle();
    final frame = tester.getSize(find.byKey(const ValueKey('story-card-frame')));
    expect(frame.width, closeTo(328 * 350 / 360, 2));
    // 화면 카드에는 "개굴책방에서 나눈 이야기" 출처가 없다(이미지에만 넣는다)
    expect(find.text('🐸 개굴책방에서 나눈 이야기'), findsNothing);
    await tester.ensureVisible(find.text('이야기 저장하기'));
    await tester.tap(find.text('이야기 저장하기')); await tester.pump();
    await tester.tap(find.text('이야기 저장하기')); await tester.pump();
    expect(requests, 2); // 바뀐 것이 없어도 누를 수 있다(화면이 이동만 한다)
    expect(find.textContaining('저장되었어'), findsNothing);
    expect(find.textContaining('이야기 저장됨'), findsNothing);
    expect(find.textContaining('기록 보관소에 꽂았어'), findsNothing);
    expect(find.text('📥 이미지로 내 폰에 저장'), findsNothing); // 15j: 공유하기만
    expect(find.text('공유하기'), findsOneWidget);
    update(() => blocked = true); await tester.pump();
    await tester.tap(find.text('이야기 저장하기')); await tester.pump();
    expect(requests, 2); // 처리 중에는 막는다
    expect(tester.takeException(), isNull);
  });

  test('openStoriesFor: 책 id면 그 책을 맞춰 열고, 비었거나 받는 쪽이 없으면 이야기 탭만 연다', () {
    final calls = <String>[];
    AppNavigationScope scope({bool focus = true}) => AppNavigationScope(onHome: () {}, onRecords: () => calls.add('books'),
      onStories: () => calls.add('stories'), onStoriesFor: focus ? (id) => calls.add('stories:$id') : null,
      child: const SizedBox());
    scope().openStoriesFor('b1');
    scope().openStoriesFor('');
    scope(focus: false).openStoriesFor('b1');
    expect(calls, ['stories:b1', 'stories', 'stories']);
  });

  testWidgets('전체 화면 이야기에서 나오면 하단 탭이 돌아온다', (tester) async {
    final presentation = StoryPresentationController();
    addTearDown(presentation.dispose);
    var active = false, attached = true;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home: AppNavigationScope(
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
        body: List.filled(25, '서로 다른 시선으로 다시 생각해 보았다.').join('\n\n'),
        storyDetails: details, blocked: false,
        highlights: const [], onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('이야기 저장하기')); await tester.pumpAndSettle();
    expect(find.text('이야기 저장하기').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 412.0]) {
    testWidgets('너비 $width에서도 종이와 본문 글자 비율이 같다', (tester) async {
      phone(tester, Size(width, 920));
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReviewStoryView(
        bookTitle: '신데렐라', author: '샤를 페로',
        body: '그 사람에게는 다른 이유가 있었을지도 모르겠다.', storyDetails: details,
        blocked: false, highlights: const [],
        onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}))));
      await tester.pumpAndSettle();
      final f = width / 402; // 피그마 402 단위 → 화면
      final frame = tester.getRect(find.byKey(const ValueKey('story-card-frame')));
      final paper = tester.getRect(find.byKey(const ValueKey('story-card-paper')));
      final toolbar = tester.getRect(find.byKey(const ValueKey('story-card-toolbar')));
      expect(frame.width, closeTo(367.2 * f, 1));
      expect(paper.width, closeTo(353.2 * f, 1));
      expect(frame.center.dx, closeTo(width / 2, 1));
      // 도구 띠는 피그마 260×33(15h). 틀 아래로 개굴이 자리 34.5·바깥 4·간격 6
      expect(toolbar.width, closeTo(260 * f, 1));
      expect(toolbar.height, closeTo(33 * f, 1));
      expect(toolbar.top - frame.bottom, closeTo(44.5 * f, 1));
      expect(find.byKey(const ValueKey('story-card-frog')), findsOneWidget);
      final body = tester.widget<SelectableText>(find.byKey(const ValueKey('highlight-body-0')));
      // 본문은 피그마 12(화면 폭 402 기준, 15g)를 폭에 맞춰 늘이고 줄인다
      expect(body.style!.fontSize, closeTo(12 * width / 402, .01));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('짧은 예전 이야기에 키 큰 빈 종이나 화면 높이만 한 버튼 간격이 없다', (tester) async {
    phone(tester, const Size(360, 1100));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ReviewStoryView(
      bookTitle: '나의 책', author: '저자', body: '마지막 장면이 기억에 남았다.',
      blocked: false, highlights: const [],
      onHighlightsChanged: (_) {}, onEdit: () {}, onSave: () {}))));
    await tester.pumpAndSettle();
    final paper = tester.getSize(find.byKey(const ValueKey('story-card-paper')));
    final toggles = tester.getRect(find.byKey(const ValueKey('story-option-toggles')));
    final actions = tester.getRect(find.byKey(const ValueKey('story-action-buttons')));
    expect(paper.height, lessThan(280));
    // 스위치 → 버튼 피그마 32(15h)
    expect(actions.top - toggles.bottom, closeTo(32 * 360 / 402, 1));
    expect(actions.bottom, lessThan(700));
    expect(find.byKey(const ValueKey('story-changed-thought')), findsNothing);
    final toggle = find.byKey(const ValueKey('toggle-changed-thought'));
    expect(tester.widget<StoryToggle>(toggle).value, isFalse);
    // 두 스위치는 같은 x에 세로로 맞춘다(크기·x는 피그마 값 테스트, 15k)
    final frog = find.byKey(const ValueKey('toggle-frog-comment'));
    expect(tester.getTopLeft(frog).dx, tester.getTopLeft(toggle).dx);
    expect(tester.takeException(), isNull);
  });
}
