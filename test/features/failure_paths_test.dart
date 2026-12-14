import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/server/server_api.dart';
import 'package:gaegulbook/features/conversation/conversation_chat.dart';
import 'package:gaegulbook/features/conversation/frog_pose_controller.dart';
import 'package:gaegulbook/features/conversation/reading_service.dart';
import 'package:gaegulbook/features/conversation/reply_reveal.dart';
import 'package:gaegulbook/features/recipe/recipe_page.dart';
import 'package:gaegulbook/features/recommendation/recommendation_api.dart';
import 'package:gaegulbook/features/story/daily_card_page.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';
import 'package:gaegulbook/features/story/story_drafting_scene.dart';

/// 작성: 2026-12-02 00:05 · 박건준
/// 클래스: _FakeUser
/// 목적: 테스트용 로그인 사용자. `uid`만 쓴다.
class _FakeUser implements User {
  /// 작성: 2026-12-02 00:05 · 박건준
  /// 함수: _FakeUser
  /// 목적: 사용자 id로 가짜 사용자를 만든다.
  /// 인자: uid — 사용자 id
  _FakeUser(this.uid);
  @override
  final String uid;

  /// 작성: 2026-12-02 00:05 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-02 00:05 · 박건준
/// 클래스: _FakeAuth
/// 목적: 테스트용 Firebase 로그인. `currentUser`만 쓴다.
class _FakeAuth implements FirebaseAuth {
  /// 작성: 2026-12-02 00:05 · 박건준
  /// 함수: _FakeAuth
  /// 목적: 로그인한 사용자를 정해 가짜 로그인을 만든다.
  /// 인자: currentUser — 로그인한 사용자
  _FakeAuth(this.currentUser);
  @override
  final User? currentUser;

  /// 작성: 2026-12-02 00:05 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-02 00:05 · 박건준
/// 수정: 2026-12-14 20:35 · 박건준
/// 함수: main
/// 목적: AI·네트워크 실패 경로에서 빈 화면·무한 로딩·영문 오류 없이
///       존댓말 안내와 다시 하기가 나오는지 확인한다(대화 턴, 이야기 카드,
///       추천, 호출 제한).
void main() {
  const limited = ServerException('resource-exhausted', '조금 천천히! 잠시 뒤에 다시 해 주세요.');

  test('대화 턴 실패: 서버 안내만 그대로 보이고(쓴 말이 남는다는 덧붙임 없음) 다시 보낼 수 있다', () {
    expect(ReadingApi.conversationError(limited), '조금 천천히! 잠시 뒤에 다시 해 주세요.');
    expect(ReadingApi.canRetry(limited), isTrue);
    final ai = ServerApi.describe('unavailable', '개굴이가 답을 정리하지 못했어. 한 번만 다시 보내 줘.');
    expect(ReadingApi.conversationError(ai), contains('한 번만 다시 보내 줘'));
    expect(ReadingApi.canRetry(ai), isTrue);
    // 영어 오류(시간 초과·서버 오류)는 존댓말 기본 문구로 바뀐다
    for (final code in ['deadline-exceeded', 'internal']) {
      final error = ServerApi.describe(code, 'DEADLINE_EXCEEDED');
      expect(error.message, isNot(contains(RegExp('[A-Za-z]'))));
      expect(error.message, contains('요.'));
      expect(ReadingApi.canRetry(error), isTrue);
    }
    // 다시 보내도 같은 오류는 버튼 대신 안내만
    final gone = ServerApi.describe('failed-precondition', '선택지가 바뀌었어. 대화를 다시 열고 골라 줘.');
    expect(ReadingApi.canRetry(gone), isFalse);
    expect(ReadingApi.conversationError(gone), '선택지가 바뀌었어. 대화를 다시 열고 골라 줘.');
  });

  testWidgets('대화 턴 실패: 보낸 말 아래에 안내와 다시 보내기가 보인다', (tester) async {
    final input = TextEditingController();
    final reveal = ReplyRevealController();
    final messages = <Map>[{'role': 'assistant', 'kind': 'reply', 'content': '어땠어?', 'choices': []}];
    reveal.show(id: 'a', text: '어땠어?', animate: false);
    var retried = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ConversationChat(
      messages: messages, controller: input, reveal: reveal, poses: FrogPoseController(),
      blocked: false, thinking: false, bookTitle: '테스트 책', pendingText: '영혜가 안쓰러웠어',
      failed: true, failureText: ReadingApi.conversationError(limited), onRetry: () => retried++,
      onSend: () {}, onTopic: () {}, onDraft: () {}, onChoice: (_) {}))));
    await tester.pumpAndSettle();
    expect(find.text('영혜가 안쓰러웠어'), findsOneWidget);
    expect(find.text('조금 천천히! 잠시 뒤에 다시 해 주세요.'), findsOneWidget);
    expect(find.textContaining('네 말은'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('conversation-retry')));
    expect(retried, 1);
    await tester.pumpWidget(const SizedBox());
    input.dispose(); reveal.dispose();
  });

  group('이야기 카드 실패', () {
    late FakeFirebaseFirestore db;
    late DailyEntryRepository repository;
    const id = '20261102_b1';

    setUp(() {
      db = FakeFirebaseFirestore();
      repository = DailyEntryRepository(firestore: db, auth: _FakeAuth(_FakeUser('u1')));
    });

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: DailyCardPage(uid: 'u1', entryId: id, repository: repository)));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('만들기에 실패한 카드는 안내와 다시 만들기를 보인다', (tester) async {
      await repository.entry('u1', id).set({'status': 'failed', 'buildError': 'invalid', 'bookTitle': '채식주의자'});
      await open(tester);
      expect(find.text('이야기를 정리하지 못했어요.'), findsOneWidget);
      expect(find.byKey(const ValueKey('daily-card-retry')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('만드는 중으로 멈춘 카드(200초 넘음)는 쓰는 중 화면 대신 다시 만들기를 보인다', (tester) async {
      final old = DateTime.now().subtract(const Duration(minutes: 5));
      await repository.entry('u1', id).set({'status': 'building', 'buildStage': 'write',
        'buildStartedAt': Timestamp.fromDate(old), 'bookTitle': '채식주의자'});
      await open(tester);
      expect(find.byType(StoryDraftingScene), findsNothing);
      expect(find.text('이야기를 쓰는 데 너무 오래 걸렸어요. 다시 만들어 볼까요?'), findsOneWidget);
      expect(find.byKey(const ValueKey('daily-card-retry')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('방금 시작한 카드는 쓰는 중 화면을 보이다가 멈춘 시각이 되면 다시 만들기로 바뀐다', (tester) async {
      final started = DateTime.now().subtract(cardBuildStaleAfter - const Duration(seconds: 2));
      await repository.entry('u1', id).set({'status': 'building', 'buildStage': 'collect',
        'buildStartedAt': Timestamp.fromDate(started), 'bookTitle': '채식주의자'});
      await open(tester);
      expect(find.byType(StoryDraftingScene), findsOneWidget);
      // 실제 시계(멈춤 판단)와 테스트 시계(다시 그리기 타이머)를 함께 보낸다
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.byType(StoryDraftingScene), findsNothing);
      expect(find.byKey(const ValueKey('daily-card-retry')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    test('멈춤 판단: 만드는 중이 아니면 null, 시작 시각이 없거나 200초가 지나면 0', () {
      final now = DateTime(2026, 12, 2, 12);
      expect(cardBuildTimeLeft({'status': 'ready'}, now), isNull);
      expect(cardBuildTimeLeft(null, now), isNull);
      expect(cardBuildTimeLeft({'status': 'building'}, now), Duration.zero);
      expect(cardBuildTimeLeft({'status': 'building',
        'buildStartedAt': Timestamp.fromDate(now.subtract(const Duration(seconds: 50)))}, now), const Duration(seconds: 150));
      expect(cardBuildTimeLeft({'status': 'building',
        'buildStartedAt': Timestamp.fromDate(now.subtract(const Duration(minutes: 10)))}, now), Duration.zero);
    });
  });

  testWidgets('추천 실패(호출 제한): 레시피는 안내를 보이고 재료 고르기로 돌아와 다시 할 수 있다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var calls = 0;
    final api = RecommendationApi(call: (data, requestId) async { calls++; throw limited; });
    await tester.pumpWidget(MaterialApp(home: RecipePage(uid: 'u1', api: api,
      loadRecent: (_) async => const [RecipeRecentBook('b_veg', '채식주의자')])));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recipe-chip-채식주의자')));
    await tester.tap(find.byKey(const ValueKey('recipe-chip-소설')));
    await tester.tap(find.byKey(const ValueKey('recipe-chip-감성')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('recipe-next')));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('조금 천천히! 잠시 뒤에 다시 해 주세요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('recipe-waiting')), findsNothing);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('recipe-next'))).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });
}
