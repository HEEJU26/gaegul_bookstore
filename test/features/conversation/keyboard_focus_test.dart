import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';

/// 작성: 2026-12-02 01:10 · 박건준
/// 수정: 2026-12-15 10:36 · 박건준
/// 함수: main
/// 목적: 대화 입력칸을 누른 뒤 키보드가 올라와 화면 높이가 줄어도 포커스(키보드)가
///       유지되는지 확인한다. 12c 대표 기기 테스트 "키보드가 나왔다가 바로
///       닫힌다"의 재현 테스트다. 15j부터 책 머리말은 접지 않고 대화 기록과
///       함께 스크롤되어, 키보드가 올라오면 최근 말 쪽(맨 아래)으로 내려간다.
void main() {
  /// 360×740 화면에 대화 화면을 띄운다(Scaffold가 키보드만큼 몸통을 줄인다)
  Future<(TextEditingController, ReplyRevealController)> open(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    final messages = <Map>[{'role': 'assistant', 'kind': 'reply', 'content': '어땠어?', 'choices': []}];
    reveal.show(id: 'a', text: '어땠어?', animate: false);
    await tester.pumpWidget(MaterialApp(home: MediaQuery.withClampedTextScaling(
      minScaleFactor: textScale, maxScaleFactor: textScale,
      child: Scaffold(body: ConversationChat(messages: messages, controller: input, reveal: reveal,
        poses: FrogPoseController(), blocked: false, thinking: false, bookTitle: '테스트 책',
        onSend: () {}, onTopic: () {}, onDraft: () {}, onChoice: (_) {})))));
    await tester.pumpAndSettle();
    return (input, reveal);
  }

  /// 입력칸의 포커스
  Finder field() => find.descendant(of: find.byKey(const ValueKey('conversation-input')), matching: find.byType(EditableText));
  bool focused(WidgetTester tester) => tester.widget<EditableText>(field()).focusNode.hasFocus;

  for (final scale in [1.0, 1.4]) {
    testWidgets('입력칸을 누르고 키보드가 올라와도(글자 배율 $scale) 포커스가 유지되고 최근 말로 내려간다', (tester) async {
      final (input, reveal) = await open(tester, textScale: scale);
      expect(find.text('테스트 책'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('conversation-input')));
      await tester.pump();
      expect(focused(tester), isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      final before = tester.state<EditableTextState>(field());

      // 키보드(400dp)가 올라와 몸통 높이가 390 아래로 줄어든다
      tester.view.viewInsets = const FakeViewPadding(bottom: 1200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // 입력칸이 새로 만들어지면 키보드 연결이 끊긴다(기기에서 키보드가 닫힌 원인)
      expect(tester.state<EditableTextState>(field()), same(before));
      expect(tester.testTextInput.isVisible, isTrue);
      expect(focused(tester), isTrue);
      expect(tester.takeException(), isNull);
      // 책 머리말은 접지 않고 스크롤 안에 있다. 대화 기록은 맨 아래(최근 말)다
      final position = tester.state<ScrollableState>(find.descendant(
        of: find.byKey(const ValueKey('conversation-transcript-scroll')), matching: find.byType(Scrollable)).first).position;
      expect(position.pixels, position.maxScrollExtent);
      expect(find.byKey(const ValueKey('conversation-heading')), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('conversation-input')), '키보드가 그대로야');
      expect(input.text, '키보드가 그대로야');

      // 키보드가 내려가도 입력칸은 같은 것이다
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      expect(find.text('테스트 책'), findsWidgets);
      expect(tester.state<EditableTextState>(field()), same(before));
      expect(focused(tester), isTrue);
      await tester.pumpWidget(const SizedBox());
      input.dispose(); reveal.dispose();
    });
  }
}
