import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_chat.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_turn.dart';
import 'package:gaegul_bookshop/features/conversation/frog_pose_controller.dart';
import 'package:gaegul_bookshop/features/conversation/reply_reveal.dart';

void main() {
  for (final scale in [1.0, 1.8]) {
    testWidgets('long transcript and wrapped chips scroll without overflow at text scale $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final input = TextEditingController();
      final reveal = ReplyRevealController();
      final messages = <Map>[
        for (var i = 0; i < 8; i++) ...[
          {'role': 'assistant', 'content': '그 문장을 읽으며 어떤 생각이 들었어? 마음에 남은 부분을 편하게 이야기해 줘. $i'},
          {'role': 'user', 'content': '내가 예전에 겪었던 일이 생각났어. 책 속의 선택을 보며 나는 어떻게 했을지 오래 고민했어. $i'},
        ],
        {'role': 'assistant', 'content': '그 문장과 네 경험을 연결했을 때 어떤 마음이 가장 크게 남았어?',
          'quote': '내가 예전에 겪었던 일이 생각났어',
          'choices': [
            const ConversationChoice('예전의 나를 조금 더 이해할 수 있을 것 같아').toMap(),
            const ConversationChoice('비슷한 일을 겪은 사람에게 그 말을 전해 주고 싶어').toMap(),
            const ConversationChoice('잘 모르겠어', kind: 'unsure').toMap(),
          ]},
      ];
      reveal.show(id: 'last', text: messages.last['content'] as String, animate: false);
      var selected = -1;
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 740), textScaler: TextScaler.linear(scale)),
        child: Scaffold(appBar: AppBar(title: const Text('이야기 나누기')),
          bottomNavigationBar: const SizedBox(height: 70),
          body: ConversationChat(messages: messages, controller: input, reveal: reveal,
            poses: FrogPoseController(), blocked: false, thinking: false,
            bookTitle: '찌그러져도 동그라미입니다', onSend: () {}, onTopic: () {}, onDraft: () {},
            onChoice: (index) => selected = index)))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final scroll = tester.widget<SingleChildScrollView>(find.byKey(const ValueKey('conversation-transcript-scroll')));
      expect(scroll.controller!.position.maxScrollExtent, greaterThan(0));
      await tester.ensureVisible(find.byKey(const ValueKey('conversation-choice-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('conversation-choice-2')));
      expect(selected, 2);
      await tester.ensureVisible(find.byKey(const ValueKey('conversation-input')));
      await tester.enterText(find.byKey(const ValueKey('conversation-input')), '내 생각을 직접 쓸게');
      expect(input.text, '내 생각을 직접 쓸게');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      input.dispose(); reveal.dispose();
    });
  }

  testWidgets('short conversation sits above the controls without requiring scroll', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    reveal.show(id: 'first', text: '오늘은 어떤 생각을 나눌까?', animate: false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: const [{'role': 'assistant', 'content': '오늘은 어떤 생각을 나눌까?'}],
      controller: input, reveal: reveal, poses: FrogPoseController(), blocked: false, thinking: false,
      onSend: () {}, onTopic: () {}, onDraft: () {}))));
    await tester.pumpAndSettle();
    final scroll = tester.widget<SingleChildScrollView>(find.byKey(const ValueKey('conversation-transcript-scroll')));
    expect(scroll.controller!.position.maxScrollExtent, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });
}
