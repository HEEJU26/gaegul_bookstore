import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/conversation_turn.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 19:39 · 박건준
/// 함수: main
/// 목적: 자연스러운 대화 화면(짧은 답, 인용, 반대편 표시, 다시 보내기, 늦은
///       답, 긴 설명 답의 문단·목록과 보여 주기 시간)을 확인한다.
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
    final rich = tester.widgetList<Text>(find.byType(Text))
      .where((w) => w.textSpan?.toPlainText() == body).single;
    final highlighted = (rich.textSpan! as TextSpan).children!.whereType<TextSpan>()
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
    await tester.pump(const Duration(seconds: 17));
    expect(find.text('자세히 생각하느라 조금 오래 걸려. 곧 답할게…'), findsOneWidget);
    expect(input.text, '기다려 주는 친구가 있으면 든든할 것 같아');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('긴 설명 답은 문단과 내어쓴 목록으로 보이고 1,500자도 3.5초 안에 다 보인다', (tester) async {
    final filler = '아브락사스는 선과 악을 함께 품은 신이라서 싱클레어가 두 세계를 받아들이는 상징이 돼. ' * 30;
    final body = '아브락사스는 헤세가 그노시스 전통에서 가져온 이름이야.\n\n'
      '• 선과 악을 하나로 품는 신\n• 싱클레어가 두 세계를 함께 받아들이는 상징\n\n${filler.substring(0, 1400)}';
    await show(tester, [
      {'role': 'user', 'content': '아브락사스가 뭐야?'},
      {'role': 'assistant', 'content': body},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('•'), findsNWidgets(2));
    expect(find.text('선과 악을 하나로 품는 신'), findsOneWidget);
    // 13단계: 글 선택 대신 말풍선을 길게 눌러 복사·신고한다
    expect(find.byType(SelectionArea), findsNothing);
    expect(tester.takeException(), isNull);

    // 글자씩 보여 주기: 32ms × 1,500자 = 48초가 아니라 3.5초 안에 끝난다
    reveal.show(id: 'long', text: body, animate: true);
    await tester.pump(const Duration(seconds: 1));
    expect(reveal.isRevealing, isTrue);
    expect(find.text('•'), findsNWidgets(2)); // 보여 주는 중에도 같은 모양
    await tester.pump(const Duration(milliseconds: 2600));
    expect(reveal.isRevealing, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
