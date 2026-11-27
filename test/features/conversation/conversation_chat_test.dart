import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_chat.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_turn.dart';
import 'package:gaegul_bookshop/features/conversation/frog_pose_controller.dart';
import 'package:gaegul_bookshop/features/conversation/reply_reveal.dart';

void main() {
  testWidgets('topic chips and free typing both remain usable; empty story stays disabled', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    final messages = conversationOpening('테스트 책');
    reveal.show(id: 'first', text: messages.first['content'] as String, animate: false);
    var selected = -1, sent = 0, drafted = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, bookTitle: '테스트 책',
      onSend: () => sent++, onTopic: () {}, onDraft: () => drafted++, onChoice: (index) => selected = index))));
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('conversation-choice-0')));
    expect(selected, 0);
    await tester.enterText(find.byKey(const ValueKey('conversation-input')), '내가 기억하는 장면은 조금 달라');
    // 보내기 버튼은 입력값이 반영된 다음 프레임에 켜진다.
    await tester.pump();
    await tester.tap(find.byTooltip('답변 보내기'));
    expect(sent, 1);
    final draft = tester.widget<FilledButton>(find.byKey(const ValueKey('conversation-make-story')));
    expect(draft.onPressed, isNull);
    expect(drafted, 0);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });

  testWidgets('a chip cannot silently discard text that the user is still writing', (tester) async {
    final input = TextEditingController(text: '작성하던 감상');
    final reveal = ReplyRevealController();
    final messages = <Map>[{'role': 'assistant', 'content': '어떤 마음이었어?',
      'choices': [const ConversationChoice('아쉬웠어').toMap()]}];
    reveal.show(id: 'reply', text: '어떤 마음이었어?', animate: false);
    var selected = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, onSend: () {}, onTopic: () {}, onDraft: () {},
      onChoice: (_) => selected++))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('conversation-choice-0')));
    expect(input.text, '작성하던 감상');
    expect(selected, 0);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });

  testWidgets('small keyboard viewport and large text keep all controls reachable', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    reveal.show(id: 'reply', text: '그 생각은 어떤 장면에서 떠올랐어?', animate: false);
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.8),
        viewInsets: EdgeInsets.only(bottom: 300)),
      child: Scaffold(body: ConversationChat(
        messages: const [{'role': 'assistant', 'content': '그 생각은 어떤 장면에서 떠올랐어?'}],
        controller: input, reveal: reveal, poses: FrogPoseController(), blocked: false, thinking: false,
        bookTitle: '길이가 긴 책 제목도 작은 화면 안에서 잘 읽을 수 있어야 해',
        onSend: () {}, onTopic: () {}, onDraft: () {})))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('conversation-input')));
    await tester.enterText(find.byKey(const ValueKey('conversation-input')), '내 생각');
    expect(input.text, '내 생각');
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });
}
