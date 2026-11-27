import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_entry.dart';

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: 책 이야기 입구의 마지막 대화 날 문구와 입장 버튼을 확인한다.
void main() {
  test('마지막 대화 날은 실제 달력 날짜로 세고 없는 기록을 지어내지 않는다', () {
    final now = DateTime(2026, 11, 1, 0, 1);
    expect(conversationLastTalkLabel(null, now: now), isEmpty);
    expect(conversationLastTalkLabel(DateTime(2026, 10, 31, 23, 59), now: now), '어제 이야기함');
    expect(conversationLastTalkLabel(DateTime(2026, 11, 1), now: now), '오늘 이야기함');
    expect(conversationLastTalkLabel(DateTime(2026, 11, 2), now: now), isEmpty);
    expect(conversationLastTalkLabel(DateTime(2026, 10, 1), now: now), '10월 1일 이야기함');
  });

  testWidgets('고른 책이 먼저 보이고 초록 버튼을 눌러야 대화가 시작된다', (tester) async {
    var enters = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationEntry(
      bookTitle: '내가 고른 책', readingStatus: 'reading', onEnter: () => enters++))));
    await tester.pumpAndSettle();
    expect(find.text('내가 고른 책'), findsWidgets);
    expect(find.textContaining('읽는 중'), findsOneWidget);
    expect(find.textContaining('어제'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(enters, 0);
    await tester.tap(find.byKey(const ValueKey('conversation-enter-chat')));
    expect(enters, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('짧은 화면과 큰 글자에서도 입장 버튼에 닿는다', (tester) async {
    tester.view.physicalSize = const Size(320, 280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var enters = 0;
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(size: Size(320, 280), textScaler: TextScaler.linear(2)),
      child: Scaffold(body: ConversationEntry(
        bookTitle: '제목이 길어도 실제 선택한 책의 이름을 보여 주는 준비 화면',
        readingStatus: 'completed', onEnter: () => enters++)))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('conversation-enter-chat')));
    await tester.tap(find.byKey(const ValueKey('conversation-enter-chat')));
    expect(enters, 1);
  });
}
