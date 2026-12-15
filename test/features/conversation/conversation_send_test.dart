import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/data/draft_store.dart';
import 'package:gaegulbook/core/design/design_scale.dart';
import 'package:gaegulbook/features/conversation/conversation_turn.dart';
import 'package:gaegulbook/features/conversation/reading_pages.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_auth.dart';

/// 작성: 2026-12-15 10:37 · 박건준
/// 함수: main
/// 목적: 대화 화면(`ConversationWorkspace`)의 보내기와 입력칸을 가짜 서버로
///       확인한다(15j).
///       - 보내면 서버 답 전에 입력칸과 임시 글이 비고 흐린 말풍선이 보인다
///       - 다시 보낼 수 없는 오류면 글이 입력칸에 돌아온다(새로 쓴 글은 덮지
///         않는다)
///       - 다시 보낼 수 있는 오류면 입력칸은 비어 있고 "다시 보내기"가 있다
///       - 입력칸 글이 아닌 요청("다른 질문 받기")은 입력칸을 건드리지 않는다
void main() {
  setUpAll(installFakeAuth);

  /// 세션 문서(메시지 포함). 가짜 서버가 바꾼다
  late Map<String, dynamic> doc;

  /// 가짜 서버에 보낸 말
  late List<String> sent;

  /// 대화 한 턴 처리(테스트마다 정한다). 기본은 답을 하나 더한다
  late Future<void> Function(String message) reply;

  setUp(() {
    // 개굴이를 이미 골랐다
    SharedPreferences.setMockInitialValues({'gaegul_tone': 'basic'});
    sent = [];
    doc = {'mode': 'daily', 'status': 'ended', 'bookTitle': '데미안', 'author': '헤르만 헤세', 'date': '',
      'crisisLocked': false, 'messages': [
        {'role': 'assistant', 'kind': 'reply', 'content': '오늘 읽은 부분 어땠어?',
          'choices': [{'label': '좋았어', 'value': '좋았어', 'kind': 'answer'}]},
      ]};
    reply = (message) async {
      doc = {...doc, 'messages': [...doc['messages'] as List,
        {'role': 'user', 'content': message}, {'role': 'assistant', 'kind': 'reply', 'content': '그랬구나', 'choices': []}]};
    };
  });

  /// 대화 화면을 띄우고 준비 막대가 끝날 때까지 기다린다
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(402, 874) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(builder: (context, child) => DesignScaleFrame(child: child),
      home: ConversationWorkspace(uid: 'u1', sessionId: 's1',
        loadConversation: (uid, sessionId) async => {...doc, 'messages': [...doc['messages'] as List]},
        sendTurn: ({required sessionId, required message, choiceIndex, required requestId, locked = false}) {
          sent.add(message);
          return reply(message);
        })));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation-input')), findsOneWidget);
  }

  /// 입력칸 글
  String input(WidgetTester tester) => tester.widget<TextField>(find.byKey(const ValueKey('conversation-input'))).controller!.text;

  /// 입력칸에 쓰고 보내기를 누른다
  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const ValueKey('conversation-input')), text);
    await tester.pump();
  }

  /// 기기에 남은 이 세션 임시 글
  Future<String?> draft() async => (await SharedPreferences.getInstance()).getString(DraftStore.chatKey('s1'));

  testWidgets('보내면 서버 답 전에 입력칸이 비고 흐린 말풍선이 보이며, 기다리는 동안 다음 글을 쓸 수 있다', (tester) async {
    final answer = Completer<void>();
    reply = (message) async {
      await answer.future;
      doc = {...doc, 'messages': [...doc['messages'] as List, {'role': 'user', 'content': message},
        {'role': 'assistant', 'kind': 'reply', 'content': '그랬구나', 'choices': []}]};
    };
    await open(tester);
    await type(tester, '주인공이 마음에 남았어');
    await tester.pump(const Duration(seconds: 1)); // 임시 저장(0.5초 뒤)
    expect(await tester.runAsync(draft), isNotNull);
    await tester.tap(find.byTooltip('답변 보내기'));
    await tester.pump();
    expect(input(tester), isEmpty, reason: '서버 답 전에 입력칸이 빈다');
    expect(sent, ['주인공이 마음에 남았어']);
    expect(find.textContaining('주인공이 마음에 남았어', findRichText: true), findsWidgets, reason: '흐린 말풍선');
    expect(await tester.runAsync(draft), isNull, reason: '임시 글도 지운다');
    // 답을 기다리는 동안 다음 글을 쓸 수 있고, 보내기는 막힌다
    await type(tester, '다음 글');
    expect(input(tester), '다음 글');
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.arrow_upward_rounded)).onPressed, isNull);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('그랬구나', findRichText: true), findsWidgets);
    expect(input(tester), '다음 글', reason: '답이 와도 새로 쓴 글은 그대로다');
  });

  testWidgets('다시 보낼 수 없는 오류면 보낸 글이 입력칸에 돌아온다', (tester) async {
    reply = (_) async => throw StateError('답은 1~1500자로 써 주세요.');
    await open(tester);
    await type(tester, '돌아와야 할 글');
    await tester.tap(find.byTooltip('답변 보내기'));
    await tester.pumpAndSettle();
    expect(input(tester), '돌아와야 할 글');
    expect(find.byKey(const ValueKey('conversation-retry')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(await tester.runAsync(draft), contains('돌아와야 할 글'), reason: '임시 저장도 다시 한다');
  });

  testWidgets('다시 보낼 수 없는 오류라도 그새 쓴 새 글은 덮지 않는다', (tester) async {
    final answer = Completer<void>();
    reply = (_) async { await answer.future; throw StateError('답은 1~1500자로 써 주세요.'); };
    await open(tester);
    await type(tester, '보낸 글');
    await tester.tap(find.byTooltip('답변 보내기'));
    await tester.pump();
    await type(tester, '새로 쓴 글');
    answer.complete();
    await tester.pumpAndSettle();
    expect(input(tester), '새로 쓴 글');
  });

  testWidgets('다시 보낼 수 있는 오류면 입력칸은 비어 있고 다시 보내기가 있다', (tester) async {
    var fail = true;
    reply = (message) async {
      if (fail) throw Exception('연결 끊김');
      doc = {...doc, 'messages': [...doc['messages'] as List, {'role': 'user', 'content': message},
        {'role': 'assistant', 'kind': 'reply', 'content': '그랬구나', 'choices': []}]};
    };
    await open(tester);
    await type(tester, '다시 보낼 글');
    await tester.tap(find.byTooltip('답변 보내기'));
    await tester.pumpAndSettle();
    expect(input(tester), isEmpty, reason: '같은 글이 두 곳에 보이지 않는다');
    expect(find.byKey(const ValueKey('conversation-retry')), findsOneWidget);
    expect(find.textContaining('다시 보낼 글', findRichText: true), findsWidgets);
    fail = false;
    await tester.tap(find.byKey(const ValueKey('conversation-retry')));
    await tester.pumpAndSettle();
    expect(sent, ['다시 보낼 글', '다시 보낼 글']);
    expect(find.byKey(const ValueKey('conversation-retry')), findsNothing);
    expect(input(tester), isEmpty);
  });

  testWidgets('다른 질문 받기·선택지는 입력칸 글을 건드리지 않는다', (tester) async {
    await open(tester);
    await type(tester, '쓰던 글');
    await tester.tap(find.byKey(const ValueKey('conversation-other-question')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('계속')); // 입력 중인 글을 두고 다른 질문을 받을지 묻는다
    await tester.pumpAndSettle();
    expect(sent, [conversationQuestionRequest]);
    expect(input(tester), '쓰던 글', reason: '입력칸 글이 아닌 요청은 입력칸을 비우지 않는다');
  });

  testWidgets('선택지를 눌러 보내도 빈 입력칸은 그대로다', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('conversation-choice-0')));
    await tester.pumpAndSettle();
    expect(sent, ['좋았어']);
    expect(input(tester), isEmpty);
  });
}
