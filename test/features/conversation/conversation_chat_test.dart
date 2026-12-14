import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/conversation_turn.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/previous_conversation.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-10 15:00 · 박건준
/// 함수: main
/// 목적: 대화 화면의 칩·입력·버튼 동작, 작은 화면 배치, 위기 안내 잠금,
///       연결 질문의 "그건 좀 달라" 칩, 책 머리말("N번째 이야기"·이전 대화
///       버튼·대표 캐릭터 그림), 이전 대화 버튼이 하나만 나오는지, 개굴이 말
///       길게 눌러 신고·복사를 확인한다.
void main() {
  testWidgets('머리말은 "두 번째 이야기" 칩과 이전 대화 버튼이고, 말풍선 옆은 대표 캐릭터 그림이다', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    var history = 0;
    final messages = <Map>[{'role': 'assistant', 'content': '오늘 읽은 부분 어땠어?'}];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, bookTitle: '당신 인생의 이야기', author: '테드 창',
      storyLabel: '두 번째 이야기', todayLabel: '오늘 · 12월 9일의 이야기', onHistory: () => history++,
      onSend: () {}, onTopic: () {}, onDraft: () {}))));
    await tester.pumpAndSettle();
    expect(find.text('두 번째 이야기'), findsOneWidget);
    expect(find.text('오늘 · 12월 9일의 이야기'), findsOneWidget);
    expect(find.image(const AssetImage('assets/images/figma_2026-12/chat_frog@3x.png')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('conversation-history')));
    expect(history, 1);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });

  testWidgets('이어 온 대화에서 "처음부터 보기"가 있으면 "이어보기"는 없고, 없을 때만 "이어보기"가 나온다', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    final messages = <Map>[{'role': 'assistant', 'content': '지난번 이야기 이어서 해 볼까?'}];
    /// 이어 온 대화 화면(이전 대화 영역 있음). history가 있으면 처음부터 보기 버튼
    Widget chat(VoidCallback? history) => MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, bookTitle: '데미안', author: '헤르만 헤세',
      todayLabel: '오늘 · 12월 9일의 이야기', onHistory: history,
      earlier: PreviousConversation(previousDate: '2026-12-08', todayDate: '2026-12-09', load: () async => []),
      onSend: () {}, onTopic: () {}, onDraft: () {})));

    await tester.pumpWidget(chat(() {}));
    await tester.pumpAndSettle();
    expect(find.text('이전 대화 처음부터 보기'), findsOneWidget);
    expect(find.text('이전 대화 이어보기'), findsNothing);
    expect(find.text('오늘 · 12월 9일의 이야기'), findsOneWidget); // 날짜 구분선은 남는다

    await tester.pumpWidget(chat(null));
    await tester.pumpAndSettle();
    expect(find.text('이전 대화 처음부터 보기'), findsNothing);
    expect(find.text('이전 대화 이어보기'), findsOneWidget);
    expect(find.text('오늘 · 12월 9일의 이야기'), findsOneWidget); // 이전 대화 영역 끝의 구분선 하나
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });

  testWidgets('주제 칩과 직접 입력을 모두 쓸 수 있고 감상이 없으면 이야기 만들기가 꺼져 있다', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    final messages = <Map>[{'role': 'assistant', 'kind': 'opening', 'greeting': '왔구나!',
      'content': '오늘은 어떤 이야기부터 해 볼까?',
      'choices': conversationOpeningChoices.map((choice) => choice.toMap()).toList()}];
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

  testWidgets('연결 질문의 "그건 좀 달라"는 기존 칩으로 보이고 눌러서 보낼 수 있다', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    const text = "지난번 『어린 왕자』 이야기할 때 '친구를 도운 장면이 따뜻했어'라고 했잖아. 이번에도 그랬어?";
    final messages = <Map>[{'role': 'assistant', 'kind': 'reply', 'questionType': 'connection', 'content': text,
      'connection': 'session_old_0', 'choices': [const ConversationChoice('응 비슷했어').toMap(),
        const ConversationChoice(conversationConnectionDeny).toMap(),
        const ConversationChoice('잘 모르겠어', kind: 'unsure').toMap()]}];
    reveal.show(id: 'reply', text: text, animate: false);
    var selected = -1;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, onSend: () {}, onTopic: () {}, onDraft: () {},
      onChoice: (index) => selected = index))));
    await tester.pumpAndSettle();
    expect(find.text(conversationConnectionDeny), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('conversation-choice-1')));
    expect(selected, 1);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });

  testWidgets('칩을 눌러도 쓰고 있던 글이 몰래 사라지지 않는다', (tester) async {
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

  testWidgets('키보드가 올라온 작은 화면과 큰 글자에서도 모든 버튼에 닿는다', (tester) async {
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

  testWidgets('위기 안내로 잠기면 입력·칩 대신 대화 마치기와 연락처만 보인다', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    var finished = 0;
    final messages = <Map>[
      {'role': 'assistant', 'content': '어떤 마음이었어?', 'choices': [const ConversationChoice('아쉬웠어').toMap()]},
      {'role': 'user', 'content': '테스트 문장', 'kind': 'answer'},
      {'role': 'assistant', 'kind': 'crisis', 'crisis': 2, 'content': '말해 줘서 고마워. 지금 많이 힘든 것 같아서 걱정돼.',
        'contacts': [{'label': '자살예방상담전화 109', 'dial': '109', 'note': '24시간, 전화·문자'},
          {'label': '마들랜(자살예방 SNS 상담)', 'dial': null, 'note': '카카오톡 채널 "마들랜" 또는 앱, 24시간'}]},
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, locked: true, onFinish: () => finished++,
      onSend: () {}, onTopic: () {}, onDraft: () {}, onChoice: (_) {}))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation-crisis')), findsOneWidget);
    expect(find.textContaining('자살예방상담전화 109'), findsOneWidget);
    expect(find.textContaining('마들랜'), findsOneWidget);
    expect(find.byKey(const ValueKey('conversation-input')), findsNothing);
    expect(find.byKey(const ValueKey('conversation-choice-0')), findsNothing);
    expect(find.byKey(const ValueKey('conversation-make-story')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('conversation-finish')));
    expect(finished, 1);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });

  testWidgets('개굴이 말풍선을 길게 누르면 신고하기·복사하기가 뜨고, 신고하면 고맙다는 안내가 보인다', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    final reports = <String>[];
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final messages = <Map>[
      {'role': 'assistant', 'kind': 'opening', 'order': 0, 'content': '오늘 읽은 부분 어땠어?'},
      {'role': 'user', 'kind': 'answer', 'order': 1, 'content': '내 말'},
      {'role': 'assistant', 'kind': 'reply', 'order': 2, 'content': '그 장면이 오래 남았구나.'},
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, bookTitle: '테스트 책',
      onSend: () {}, onTopic: () {}, onDraft: () {},
      onReport: (order, reason, note) async => reports.add('$order/$reason/$note')))));
    await tester.pumpAndSettle();
    // 사용자 말은 길게 눌러도 메뉴가 없다
    await tester.longPress(find.text('내 말'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reply-action-report')), findsNothing);
    // 복사하기
    await tester.longPress(find.byKey(const ValueKey('assistant-bubble-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reply-action-copy')));
    await tester.pumpAndSettle();
    expect(copied, '그 장면이 오래 남았구나.');
    // 신고하기: 사유를 고르기 전에는 보낼 수 없다
    await tester.pump(const Duration(seconds: 5));
    await tester.longPress(find.byKey(const ValueKey('assistant-bubble-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reply-action-report')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('report-submit'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('report-reason-incorrect')));
    await tester.enterText(find.byKey(const ValueKey('report-note')), '책 내용과 달라');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('report-submit')));
    await tester.pumpAndSettle();
    expect(reports, ['2/incorrect/책 내용과 달라']);
    expect(find.text('알려 주셔서 고마워요. 더 조심할게요.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });
}
