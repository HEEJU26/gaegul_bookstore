import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/conversation/gaegul_tone.dart';
import 'package:gaegulbook/features/conversation/tone_picker_sheet.dart';
import 'package:gaegulbook/features/story/story_book_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 2026-12-09 11:46 · 박건준
/// 수정: 2026-12-15 08:46 · 박건준
/// 함수: main
/// 목적: 개굴이 고르기 전체 화면이 처음 한 번만 뜨는지, 바꾸기 창의 문구·
///       저장, "N번째 이야기" 서수 표기를 확인한다.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('처음 대화면 개굴이 고르기 화면이 뜨고, 고른 뒤에는 다시 뜨지 않는다', (tester) async {
    final results = <bool>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () async => results.add(await pickToneIfFirst(context)), child: const Text('시작'))))));
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    expect(find.text('오늘은 어떤 개굴이와\n이야기 나눌까요?'), findsOneWidget);
    expect(find.text('원하는 개굴이를 선택해 주세요\n이야기하며 언제든 다시 바꿀 수 있어요'), findsOneWidget);
    for (final tone in GaegulTone.all) {
      expect(find.text(tone.name), findsOneWidget);
      expect(_desc(tone.desc), findsOneWidget);
    }
    expect(_desc('따뜻한 공감과 다정한 위로를 건네는 개굴이'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tone-page-fact')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tone-page-done')));
    await tester.pumpAndSettle();
    expect(results, [true]);
    expect((await GaegulTone.load()).id, 'fact'); // 저장 값은 그대로 fact
    // 두 번째부터는 화면 없이 바로 넘어간다
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    expect(find.text('선택 완료'), findsNothing);
    expect(results, [true, true]);
  });

  testWidgets('고르기 화면을 뒤로 닫으면 시작하지 않는다(false)', (tester) async {
    final results = <bool>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () async => results.add(await pickToneIfFirst(context)), child: const Text('시작'))))));
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('뒤로')); // 앱 바의 < 버튼(appBackButton)
    await tester.pumpAndSettle();
    expect(results, [false]);
    expect(await GaegulTone.hasChosen(), isFalse);
  });

  testWidgets('바꾸기 창은 2열 칸과 "○ 개굴이와 이야기하기" 버튼이고 고른 성격을 저장한다', (tester) async {
    GaegulTone? picked;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () async => picked = await showTonePicker(context, current: GaegulTone.basic),
      child: const Text('바꾸기'))))));
    await tester.tap(find.text('바꾸기'));
    await tester.pumpAndSettle();
    expect(find.text('오늘은 어떤 개굴이랑 이야기할래요?'), findsOneWidget);
    expect(find.text('개굴이와 이야기하기'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tone-sheet-soft')));
    await tester.pump();
    expect(find.text('F 개굴이와 이야기하기'), findsOneWidget);
    // 첫째 줄 두 칸은 같은 높이에 나란히 있다
    expect(tester.getTopLeft(find.byKey(const ValueKey('tone-sheet-basic'))).dy,
        tester.getTopLeft(find.byKey(const ValueKey('tone-sheet-soft'))).dy);
    await tester.tap(find.byKey(const ValueKey('tone-sheet-start')));
    await tester.pumpAndSettle();
    expect(picked, GaegulTone.soft);
    expect((await GaegulTone.load()).id, 'soft');
  });

  test('이야기 서수는 첫 번째~열 번째, 11부터 "11번째"다', () {
    expect(storyOrdinal(1), '첫 번째');
    expect(storyOrdinal(2), '두 번째');
    expect(storyOrdinal(10), '열 번째');
    expect(storyOrdinal(11), '11번째');
    expect(storyOrdinal(23), '23번째');
  });
}

/// 작성: 2026-12-15 08:46 · 박건준
/// 함수: _desc
/// 목적: 성격 소개 글을 찾는다. 화면은 낱말 안 줄바꿈을 막으려고 글자 사이에
///       U+2060을 넣으므로 그것을 빼고 견준다(15h).
/// 인자: text — 소개 글
Finder _desc(String text) =>
    find.byWidgetPredicate((w) => w is Text && w.data?.replaceAll('\u2060', '') == text);
