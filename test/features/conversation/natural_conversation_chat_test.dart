import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_chat.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_turn.dart';
import 'package:gaegul_bookshop/features/conversation/frog_pose_controller.dart';
import 'package:gaegul_bookshop/features/conversation/reply_reveal.dart';

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: 자연스러운 대화 화면(짧은 답, 인용, 반대편 표시, 다시 보내기, 늦은
///       답)을 확인한다.
void main() {
  late TextEditingController input;
  late ReplyRevealController reveal;
  setUp(() { input = TextEditingController(); reveal = ReplyRevealController(); });
  tearDown(() { input.dispose(); reveal.dispose(); });

  /// 작성: 기존 개발팀
  /// 함수: show
  /// 목적: 360×740 화면에 대화 화면을 띄운다. 마지막 개굴이 답은 바로 다 보인다.
  /// 인자: tester — 위젯 테스트 도구
  ///       messages — 대화 메시지
  ///       `blocked`, `thinking`, `failed` — 화면 상태
  ///       pending — 보냈지만 저장 전인 말
  ///       `send`, `retry`, `draft`, `more` — 버튼을 누르면 부를 함수
  Future<void> show(WidgetTester tester, List<Map> messages, {
      bool blocked = false, bool thinking = false, bool failed = false,
      String? pending, VoidCallback? send, VoidCallback? retry,
      VoidCallback? draft, VoidCallback? more}) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final last = messages.lastWhere((m) => m['role'] == 'assistant');
    reveal.show(id: 'reply', text: last['content'] as String, animate: false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: blocked, thinking: thinking, failed: failed, pendingText: pending,
      onSend: send ?? () {}, onTopic: () {}, onDraft: draft ?? () {}, onRetry: retry,
      onContinue: more, onChoice: (_) {}, bookTitle: '모순',
    ))));
    await tester.pump();
  }

  testWidgets('짧은 실제 답은 쓸 수 있지만 조작만으로는 이야기를 만들 수 없다', (tester) async {
    var sent = 0;
    await show(tester, [
      {'role': 'assistant', 'content': '어떤 느낌이 들었어?'},
      {'role': 'user', 'content': '응'},
      {'role': 'user', 'content': '잘 모르겠어', 'kind': 'unsure'},
      {'role': 'assistant', 'content': '괜찮아, 느낌만 골라도 돼. 편안했어, 조금 답답했어?',
        'choices': [const ConversationChoice('편안했어').toMap(),
          const ConversationChoice('답답했어').toMap(),
          const ConversationChoice('잘 모르겠어', kind: 'unsure').toMap()]},
    ], send: () => sent++);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('conversation-make-story'))).onPressed, isNull);
    expect(find.byKey(const ValueKey('conversation-choice-2')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('conversation-input')), '슬펐어');
    await tester.pump();
    await tester.tap(find.byTooltip('답변 보내기'));
    expect(sent, 1);
    expect(input.text, '슬펐어'); // 저장이 확인돼야 `ReviewWorkspace`가 입력 글을 지운다
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('인용은 문장 안에 한 번 보이고 반대편 표시가 보인다', (tester) async {
    const body = '끝까지 기다려 주는 마음도, 혼자 있고 싶은 친구에게는 부담일 수 있지 않을까?';
    await show(tester, [
      {'role': 'user', 'content': '끝까지 기다려 주는 마음이 좋았어'},
      {'role': 'assistant', 'content': body, 'quote': '끝까지 기다려 주는', 'perspective': 'opposite'},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('🔄 반대편 개굴이'), findsOneWidget);
    expect(find.text('‘끝까지 기다려 주는’'), findsNothing);
    final rich = tester.widgetList<SelectableText>(find.byType(SelectableText))
      .where((w) => w.textSpan?.toPlainText() == body).single;
    final highlighted = rich.textSpan!.children!.whereType<TextSpan>()
      .where((span) => span.style?.backgroundColor != null).single;
    expect(highlighted.text, '끝까지 기다려 주는');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('이야기를 권한 뒤에도 대화를 더 이어 갈 수 있다', (tester) async {
    var drafts = 0, continued = 0;
    await show(tester, [
      for (var i = 0; i < 5; i++) {'role': 'user', 'content': '내 생각은 $i 이야'},
      {'role': 'assistant', 'content': '네 생각이 차곡차곡 모였네. 한 장의 이야기로 남겨 볼까?', 'suggestStory': true},
    ], draft: () => drafts++, more: () => continued++);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation-story-recommendation')), findsOneWidget);
    await tester.tap(find.text('조금 더 이야기할래'));
    expect(continued, 1);
    expect(drafts, 0);
    await tester.tap(find.byKey(const ValueKey('conversation-make-story')));
    expect(drafts, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('실패해도 답을 남기고 다시 보내기 버튼을 하나만 보인다', (tester) async {
    input.text = '그래도 친구를 기다려 줄 것 같아';
    var retries = 0;
    final messages = <Map>[{'role': 'assistant', 'content': '너라면 어떤 선택을 했을까?'}];
    await show(tester, messages, blocked: true, failed: true, pending: input.text,
      retry: () => retries++);
    await tester.pumpAndSettle();
    expect(find.text('다시 보내기'), findsOneWidget);
    expect(find.text('앗, 연결이 잠깐 끊겼어. 네 말은 이 화면에 그대로 있어.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('conversation-retry')));
    await tester.tap(find.byKey(const ValueKey('conversation-retry')));
    expect(retries, 1);
    expect(input.text, '그래도 친구를 기다려 줄 것 같아');
    expect(messages.length, 1);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('conversation-make-story'))).onPressed, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('답이 늦으면 기다림 문구가 바뀌고 쓴 답은 남는다', (tester) async {
    input.text = '기다려 주는 친구가 있으면 든든할 것 같아';
    await show(tester, [{'role': 'assistant', 'content': '어떤 느낌이 들었어?'}],
      blocked: true, thinking: true, pending: input.text);
    expect(find.text('개굴이가 생각 중이야…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('조금만 기다려 줘. 네 말을 천천히 읽고 있어…'), findsOneWidget);
    expect(input.text, '기다려 주는 친구가 있으면 든든할 것 같아');
    await tester.pumpWidget(const SizedBox());
  });
}
