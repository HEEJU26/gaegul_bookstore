import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/conversation/previous_conversation.dart';
import 'package:gaegulbook/features/home/story_start_sheet.dart';

/// 작성: 2026-12-01 14:30 · 박건준
/// 함수: main
/// 목적: "오늘은 어떤 이야기를 할까?" 시트의 선택지 표시 조건(지난 대화 없음·
///       오늘 대화 있음·다 읽은 책), 고른 결과, 대화 화면의 이전 대화 영역을
///       확인한다.
void main() {
  const today = '2026-12-01';
  Map<String, dynamic> session(String date, {int materials = 2, String mode = 'daily', bool crisis = false,
      String words = '영혜가 안쓰러웠어'}) => {'date': date, 'mode': mode, 'crisisFlagged': crisis,
      'preview': {'materialCount': materials, 'lastUserWords': words}};

  group('선택지 조건', () {
    test('지난 대화가 없으면 어제 이야기 이어서·오늘 기록 이어서 하기가 없다', () {
      final options = StoryStartOptions.fromSessions({}, today);
      expect(options.previousId, isNull);
      expect(options.hasToday, isFalse);
    });

    test('오늘보다 앞 날짜 중 가장 최근 대화를 고르고, 감상 없는 대화·마무리 대화·위기 대화는 뺀다', () {
      final options = StoryStartOptions.fromSessions({
        'old': session('2026-11-20', words: '예전 생각'),
        'recent': session('2026-11-28', words: '어제 생각'),
        'empty': session('2026-11-30', materials: 0),
        'done': session('2026-11-30', mode: 'completion'),
        'crisis': session('2026-11-30', crisis: true),
        'now': session(today),
      }, today);
      expect(options.previousId, 'recent');
      expect(options.previousDate, '2026-11-28');
      expect(options.previousWords, '어제 생각');
      expect(options.hasToday, isTrue);
    });

    test('날짜 문구와 한국 날짜', () {
      expect(storyDayLabel('2026-11-28'), '11월 28일');
      expect(storyDayLabel(''), '');
      // 한국 시각으로는 다음 날 01시다
      expect(kstToday(DateTime.utc(2026, 11, 30, 16)), '2026-12-01');
    });
  });

  group('시트', () {
    Future<StoryStartPick?> open(WidgetTester tester, StoryStartOptions options, {String status = 'reading'}) async {
      StoryStartPick? picked;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () async {
          picked = await showModalBottomSheet<StoryStartPick>(context: context, isScrollControlled: true,
              builder: (_) => StoryStartSheet(book: {'title': '채식주의자', 'author': '한강', 'status': status},
                  load: () async => options));
        },
        child: const Text('열기'))))));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      return picked;
    }

    testWidgets('지난 대화가 없으면 새 이야기와 다 읽었어만 보인다', (tester) async {
      await open(tester, const StoryStartOptions());
      expect(find.text('오늘은 어떤 이야기를 할까?'), findsOneWidget);
      expect(find.text('새 이야기'), findsOneWidget);
      expect(find.text('다 읽었어'), findsOneWidget);
      expect(find.text('어제 이야기 이어서'), findsNothing);
      expect(find.text('오늘 기록 이어서 하기'), findsNothing);
      expect(find.textContaining('쪽'), findsNothing); // 책갈피 요소는 없다
    });

    testWidgets('오늘 대화가 있으면 오늘 기록 이어서 하기를 먼저 고르고, 고른 것을 돌려준다', (tester) async {
      StoryStartPick? picked;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () async {
          picked = await showModalBottomSheet<StoryStartPick>(context: context, isScrollControlled: true,
              builder: (_) => StoryStartSheet(book: const {'title': '채식주의자', 'status': 'reading'},
                  load: () async => const StoryStartOptions(previousId: 'prev_1', previousDate: '2026-11-28',
                      previousWords: '어제 생각', hasToday: true)));
        },
        child: const Text('열기'))))));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text('어제 이야기 이어서'), findsOneWidget);
      expect(find.text('11월 28일 · "어제 생각"'), findsOneWidget);
      expect(find.text('오늘 기록 이어서 하기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('story-start-button')));
      await tester.pumpAndSettle();
      expect(picked?.choice, StoryStartChoice.today);
      // 어제 이야기 이어서를 고르면 이전 세션 id를 돌려준다
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('story-start-previous')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('story-start-button')));
      await tester.pumpAndSettle();
      expect(picked?.choice, StoryStartChoice.previous);
      expect(picked?.previousId, 'prev_1');
    });

    testWidgets('다 읽은 책이면 다 읽었어를 보이지 않는다', (tester) async {
      await open(tester, const StoryStartOptions(), status: 'completed');
      expect(find.text('다 읽었어'), findsNothing);
    });
  });

  testWidgets('이전 대화 영역은 접혀 있다가 펴면 이전 날짜 구분선과 메시지를 보여 준다', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PreviousConversation(
      previousDate: '2026-11-28', todayDate: today,
      load: () async => [
        {'role': 'assistant', 'greeting': '왔구나!', 'content': '오늘 읽은 부분 어땠어?'},
        {'role': 'user', 'content': '영혜가 안쓰러웠어'},
      ])))));
    expect(find.text('이전 대화 이어보기'), findsOneWidget);
    expect(find.text('오늘 · 12월 1일의 이야기'), findsOneWidget);
    expect(find.text('영혜가 안쓰러웠어'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('previous-conversation-open')));
    await tester.pumpAndSettle();
    expect(find.text('11월 28일의 이야기'), findsOneWidget);
    expect(find.text('영혜가 안쓰러웠어'), findsOneWidget);
    expect(find.text('왔구나!\n오늘 읽은 부분 어땠어?'), findsOneWidget);
  });
}
