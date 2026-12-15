import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/app/app_bottom_bar.dart';
import 'package:gaegulbook/app/app_shell.dart';
import 'package:gaegulbook/core/design/design_scale.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/reply_report_sheet.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/recommendation/book_reference_picker.dart';
import 'package:gaegulbook/features/recommendation/reference_recommendation_data.dart';

import '../../support/fake_auth.dart';

/// 작성: 2026-12-15 10:35 · 박건준
/// 함수: main
/// 목적: 대화 화면을 앱처럼 앱 셸(바깥 `Scaffold` + 안쪽 Navigator) 안에 띄워
///       키보드 동작을 확인한다(15j).
///       - 책 머리말은 대화 기록 스크롤 안에 있어 대화와 함께 밀려 올라간다
///       - 키보드(300)가 올라오면 마지막 개굴이 말과 입력칸이 함께 보인다
///       - 키보드를 올렸다 내려도 입력칸이 그대로이고 포커스가 남는다(12c)
///       - 위로 올려 보고 있으면 키보드가 올라와도 끌어내리지 않는다
///       - 신고 메모·기준 책 검색 시트의 입력칸이 키보드에 가리지 않는다
void main() {
  setUpAll(installFakeAuth);

  const keyboard = 300.0; // 키보드 높이(논리)
  const screen = Size(402, 874); // 피그마 프레임 크기

  /// 개굴이 말과 사용자 말이 번갈아 있는 긴 대화(마지막은 개굴이 말)
  List<Map> longTalk() => [
    for (var i = 0; i < 6; i++) ...[
      {'role': 'assistant', 'kind': 'reply', 'content': '개굴이 말 $i. 이 장면에서 어떤 마음이 들었어? 조금 더 들려줄래?',
        'choices': []},
      {'role': 'user', 'content': '내 말 $i: 주인공이 고민하는 모습이 오래 남았어.'},
    ],
    {'role': 'assistant', 'kind': 'reply', 'content': '마지막 개굴이 말', 'choices': []},
  ];

  /// 앱 셸 안에 대화 화면을 띄운다. extra는 첫 화면 위쪽에 둘 단추(시트 열기)
  Future<void> open(WidgetTester tester, {List<Map>? messages, Widget Function(BuildContext)? extra}) async {
    tester.view.physicalSize = screen * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final talk = messages ?? longTalk();
    final reveal = ReplyRevealController();
    reveal.show(id: 'last', text: talk.last['content'] as String, animate: false);
    addTearDown(reveal.dispose);
    final input = TextEditingController();
    addTearDown(input.dispose);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => DesignScaleFrame(child: child),
      home: AppShell(onLogin: () async {}, onLogout: () async {},
        rootBuilder: (context, tab) => Scaffold(body: Column(children: [
          if (extra != null) extra(context),
          Expanded(child: ConversationChat(messages: talk, controller: input, reveal: reveal,
            poses: FrogPoseController(), blocked: false, thinking: false, bookTitle: '테스트 책', author: '저자',
            storyLabel: '첫 번째 이야기', onSend: () {}, onTopic: () {}, onDraft: () {}, onChoice: (_) {})),
        ])))));
    await tester.pumpAndSettle();
  }

  /// 대화 기록 스크롤의 위치
  ScrollPosition position(WidgetTester tester) => tester.state<ScrollableState>(find.descendant(
    of: find.byKey(const ValueKey('conversation-transcript-scroll')), matching: find.byType(Scrollable)).first).position;

  /// 대화 기록이 보이는 칸
  Rect viewport(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey('conversation-transcript-scroll')));

  /// 입력칸 글 상자
  Finder field() => find.descendant(of: find.byKey(const ValueKey('conversation-input')), matching: find.byType(EditableText));

  /// 키보드를 올리거나(true) 내린다(false)
  Future<void> setKeyboard(WidgetTester tester, bool up) async {
    tester.view.viewInsets = up ? const FakeViewPadding(bottom: keyboard * 3) : FakeViewPadding.zero;
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
  }

  testWidgets('책 머리말은 대화 기록 스크롤 안에 있고, 긴 대화는 최근 말이 보이게 열린다', (tester) async {
    await open(tester);
    final heading = find.byKey(const ValueKey('conversation-heading'));
    expect(find.descendant(of: find.byKey(const ValueKey('conversation-transcript-scroll')), matching: heading),
      findsOneWidget);
    expect(find.byKey(const ValueKey('conversation-heading-slot')), findsNothing);
    // 맨 아래(최근 말)로 열려 머리말은 화면 위로 나가 있다
    expect(position(tester).pixels, position(tester).maxScrollExtent);
    expect(tester.getRect(heading).bottom, lessThanOrEqualTo(viewport(tester).top));
    // 위로 스크롤하면 머리말이 다시 보인다
    await tester.drag(find.byKey(const ValueKey('conversation-transcript-scroll')), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(tester.getRect(heading).top, greaterThanOrEqualTo(viewport(tester).top));
    expect(find.text('테스트 책').hitTestable(), findsWidgets);
  });

  testWidgets('짧은 대화는 머리말 바로 아래에 대화가 이어지고 선택지는 입력칸 위에 붙는다', (tester) async {
    await open(tester, messages: [{'role': 'assistant', 'kind': 'reply', 'content': '오늘 읽은 부분 어땠어?', 'choices': []}]);
    final heading = tester.getRect(find.byKey(const ValueKey('conversation-heading')));
    final first = tester.getRect(find.textContaining('오늘 읽은 부분', findRichText: true).first);
    expect(first.top - heading.bottom, lessThan(60), reason: '머리말과 첫 대화 사이가 비지 않는다');
    final chips = tester.getRect(find.byKey(const ValueKey('conversation-other-question')));
    final input = tester.getRect(find.byKey(const ValueKey('conversation-input-slot')));
    expect(input.top - chips.bottom, lessThan(40), reason: '선택지는 입력칸 바로 위');
  });

  testWidgets('키보드가 올라오면 마지막 개굴이 말과 입력칸이 함께 보이고 하단 탭은 숨는다', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('conversation-input')));
    await tester.pump();
    await setKeyboard(tester, true);
    expect(find.byType(AppBottomBar), findsNothing);
    final view = viewport(tester);
    final last = tester.getRect(find.textContaining('마지막 개굴이 말', findRichText: true).last);
    expect(last.top, greaterThanOrEqualTo(view.top), reason: '마지막 개굴이 말이 보인다');
    expect(last.bottom, lessThanOrEqualTo(view.bottom));
    final input = tester.getRect(find.byKey(const ValueKey('conversation-input')));
    expect(input.bottom, lessThanOrEqualTo(screen.height - keyboard + .5), reason: '입력칸은 키보드 위');
    expect(input.top, greaterThan(view.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('입력칸을 누르고 키보드를 올렸다 내려도 입력칸이 그대로이고 포커스가 남는다', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('conversation-input')));
    await tester.pump();
    final before = tester.state<EditableTextState>(field());
    await setKeyboard(tester, true);
    expect(tester.state<EditableTextState>(field()), same(before));
    expect(tester.widget<EditableText>(field()).focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await setKeyboard(tester, false);
    expect(tester.state<EditableTextState>(field()), same(before));
    expect(tester.widget<EditableText>(field()).focusNode.hasFocus, isTrue);
  });

  testWidgets('위로 올려 보고 있으면 키보드가 올라와도 맨 아래로 끌어내리지 않는다', (tester) async {
    await open(tester);
    await tester.drag(find.byKey(const ValueKey('conversation-transcript-scroll')), const Offset(0, 400));
    await tester.pumpAndSettle();
    final scrolled = position(tester).pixels;
    expect(position(tester).maxScrollExtent - scrolled, greaterThan(80));
    await tester.tap(find.byKey(const ValueKey('conversation-input')));
    await tester.pump();
    await setKeyboard(tester, true);
    expect(position(tester).pixels, closeTo(scrolled, 1));
    expect(position(tester).maxScrollExtent - position(tester).pixels, greaterThan(80));
  });

  testWidgets('신고 메모 칸은 키보드가 올라와도 가리지 않는다', (tester) async {
    await open(tester, extra: (context) => TextButton(onPressed: () => showReplyActions(context, text: '개굴이 말',
      submit: (reason, note) async {}), child: const Text('신고 열기')));
    await tester.tap(find.text('신고 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reply-action-report')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-note')));
    await tester.pump();
    await setKeyboard(tester, true);
    final note = tester.getRect(find.byKey(const ValueKey('report-note')));
    expect(note.top, greaterThanOrEqualTo(0));
    expect(note.bottom, lessThanOrEqualTo(screen.height - keyboard + .5), reason: '메모 칸은 키보드 위');
    // 바깥(셸)이 이미 키보드만큼 줄였으니 시트가 키보드 여백을 한 번 더 넣지 않는다
    final sheet = tester.getRect(find.byType(BottomSheet));
    expect(sheet.bottom, closeTo(screen.height - keyboard, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('기준 책 검색칸은 키보드가 올라와도 가리지 않고 시트 머리도 화면 안이다', (tester) async {
    final shelf = [ReferenceShelfEntry(completed: false, book: ShelfBook(id: '9788900000001', title: '데미안',
      author: '헤르만 헤세', cover: '', publisher: '예시출판'))];
    await open(tester, extra: (context) => TextButton(onPressed: () => showRecommendationReferencePicker(context,
      uid: 'u1', shelf: shelf), child: const Text('기준 책 열기')));
    await tester.tap(find.text('기준 책 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('책 검색'));
    await tester.pumpAndSettle();
    final search = find.byType(TextField).last;
    await tester.tap(search);
    await tester.pump();
    await setKeyboard(tester, true);
    final box = tester.getRect(search);
    expect(box.top, greaterThanOrEqualTo(0));
    expect(box.bottom, lessThanOrEqualTo(screen.height - keyboard + .5), reason: '검색칸은 키보드 위');
    expect(tester.getRect(find.text('어떤 책으로 추천받을까요?')).top, greaterThanOrEqualTo(0));
    expect(tester.takeException(), isNull);
  });
}
