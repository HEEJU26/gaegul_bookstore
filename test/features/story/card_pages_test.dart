import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/app/app_navigation.dart';
import 'package:gaegulbook/core/data/draft_store.dart';
import 'package:gaegulbook/features/story/book_card_page.dart';
import 'package:gaegulbook/features/story/completion_page.dart';
import 'package:gaegulbook/features/story/daily_card_page.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';
import 'package:gaegulbook/features/story/story_details.dart';
import 'package:gaegulbook/features/story/story_drafting_scene.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: _FakeUser
/// 목적: 테스트용 로그인 사용자. `uid`만 쓴다.
class _FakeUser implements User {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _FakeUser
  /// 목적: 사용자 id로 가짜 사용자를 만든다.
  /// 인자: uid — 사용자 id
  _FakeUser(this.uid);
  @override
  final String uid;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: _FakeAuth
/// 목적: 테스트용 Firebase 로그인. `currentUser`만 쓴다.
class _FakeAuth implements FirebaseAuth {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _FakeAuth
  /// 목적: 로그인한 사용자를 정해 가짜 로그인을 만든다.
  /// 인자: currentUser — 로그인한 사용자
  _FakeAuth(this.currentUser);
  @override
  final User? currentUser;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 수정: 2026-12-14 03:10 · 박건준
/// 함수: main
/// 목적: 정리 중 화면(막대), 하루 카드 편집 저장과 저장 뒤 이동, 쓰다 만 글
///       이어 쓰기, 완독 화면 수치, 책 카드 섹션 표시를 확인한다.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('정리 중 화면은 두 줄 제목·진행 막대·단계 안내이고 막대는 단계를 따라 찬다', (tester) async {
    double bar() => tester.widget<LinearProgressIndicator>(find.byKey(const ValueKey('loading-progress-bar'))).value!;
    Future<void> show(StoryDraftStage stage) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: StoryDraftingScene(stage: stage))));
      await tester.pumpAndSettle();
    }
    await show(StoryDraftStage.collecting);
    expect(find.text('오늘 나눈 이야기를\n정리하는 중이에요'), findsOneWidget);
    expect(find.byType(Image), findsNothing); // 개굴이 그림 없음
    expect(find.byType(CircularProgressIndicator), findsNothing); // 둥근 로딩 대신 막대
    expect(bar(), closeTo(.25, .001));
    expect(find.text('대화 내용 모으는 중 · · ·'), findsOneWidget);
    expect(find.bySemanticsLabel('대화 내용 모으는 중'), findsOneWidget);
    await show(StoryDraftStage.writing);
    expect(bar(), closeTo(.55, .001));
    expect(find.text('이야기로 엮는 중 · · ·'), findsOneWidget);
    await show(StoryDraftStage.checking);
    expect(bar(), closeTo(.80, .001));
    expect(find.text('내가 한 말 그대로인지 확인하는 중 · · ·'), findsOneWidget);
    await show(StoryDraftStage.saving);
    expect(bar(), closeTo(.95, .001));
    expect(find.text('저장하는 중 · · ·'), findsOneWidget);
    // 단계 사이는 바로 뛰지 않고 움직인다(저장 → 모으기로 바꾸면 중간 값을 지난다)
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: StoryDraftingScene(stage: StoryDraftStage.collecting))));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bar(), inExclusiveRange(.25, .95));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: StoryDraftingScene(stage: StoryDraftStage.saving,
      title: StoryDraftingScene.bookDraftingTitle))));
    expect(find.text('다 읽은 이야기를\n정리하는 중이에요'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('하루 카드에서 한 줄을 고치고 이야기 저장하기를 누르면 편집 필드가 저장된다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = FakeFirebaseFirestore();
    final repository = DailyEntryRepository(firestore: db, auth: _FakeAuth(_FakeUser('u1')));
    await repository.entry('u1', '20261102_b1').set({'status': 'ready', 'revision': 1, 'bookTitle': '채식주의자',
      'author': '한강', 'oneLine': '답답했지만 이해됐다', 'body': '영혜가 답답했다.\n그래도 이해됐다.', 'comment': '끝까지 함께했네',
      'frogIndex': 2, 'highlights': [], 'style': {}, 'bookId': 'b1', 'date': '2026-11-02'});
    final counted = <String>[];
    await tester.pumpWidget(MaterialApp(home: DailyCardPage(uid: 'u1', entryId: '20261102_b1', repository: repository,
      storyCount: (bookId, date) async { counted.add('$bookId/$date'); return 2; })));
    await tester.pumpAndSettle();
    expect(find.text('답답했지만 이해됐다'), findsWidgets);
    // 카드 위 책 머리말: 이 카드 날짜까지 센 "두 번째 이야기"
    expect(find.text('두 번째 이야기'), findsOneWidget);
    expect(counted, ['b1/2026-11-02']);
    await tester.tap(find.text('이야기 수정하기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('daily-card-oneline')), '고친 오늘의 한 줄');
    await tester.tap(find.text('고치기 완료'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이야기 저장하기'));
    await tester.pumpAndSettle();
    final saved = (await repository.entry('u1', '20261102_b1').get()).data()!;
    expect(saved['oneLine'], '고친 오늘의 한 줄');
    expect(saved['body'], '영혜가 답답했다.\n그래도 이해됐다.');
    expect(saved['revision'], 1); // 판은 서버만 올린다
    await tester.pumpWidget(const SizedBox());
  });

  group('이야기 저장하기 뒤 이동(15d)', () {
    late FakeFirebaseFirestore db;
    late List<String> focused;

    // 하루 카드를 앱 셸 연결점 안, 앞 화면("앞 목록") 위에 띄운다. user가
    // 'u1'이 아니면 저장이 실패한다
    Future<DailyEntryRepository> open(WidgetTester tester, {String user = 'u1', bool returnOnSave = false}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      db = FakeFirebaseFirestore();
      focused = [];
      final repository = DailyEntryRepository(firestore: db, auth: _FakeAuth(_FakeUser(user)));
      await repository.entry('u1', '20261102_b1').set({'status': 'ready', 'revision': 1, 'bookTitle': '채식주의자',
        'author': '한강', 'oneLine': '답답했지만 이해됐다', 'body': '영혜가 답답했다.', 'comment': '끝까지 함께했네',
        'frogIndex': 2, 'highlights': [], 'style': {}, 'bookId': 'b1', 'date': '2026-11-02'});
      // 앱 셸처럼 연결점을 Navigator 위에 둔다
      await tester.pumpWidget(MaterialApp(builder: (context, child) => AppNavigationScope(onHome: () {},
        onRecords: () {}, onStoriesFor: focused.add, child: child!),
        home: Builder(builder: (context) => Scaffold(body: TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DailyCardPage(uid: 'u1',
            entryId: '20261102_b1', repository: repository, storyCount: (_, _) async => 1,
            returnOnSave: returnOnSave))),
          child: const Text('앞 목록'))))));
      await tester.tap(find.text('앞 목록'));
      await tester.pumpAndSettle();
      return repository;
    }

    Future<void> tapSave(WidgetTester tester) async {
      await tester.ensureVisible(find.text('이야기 저장하기'));
      await tester.tap(find.text('이야기 저장하기'));
      await tester.pumpAndSettle();
    }

    testWidgets('저장 안내 줄·"저장됨" 없이, 고친 것을 저장한 뒤 기록 보관소 이야기 탭으로 이 책을 맞춰 간다', (tester) async {
      final repository = await open(tester);
      expect(find.textContaining('보러 가기'), findsNothing);
      expect(find.text('🐸 개굴책방에서 나눈 이야기'), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('story-background-1')));
      await tester.tap(find.byKey(const ValueKey('story-background-1')));
      await tester.pump();
      await tapSave(tester);
      expect(((await repository.entry('u1', '20261102_b1').get()).data()!['style'] as Map)['background'], 1);
      expect(focused, ['b1']);
    });

    testWidgets('바뀐 것이 없으면 저장하지 않고 이동만 한다', (tester) async {
      final repository = await open(tester);
      await tapSave(tester);
      expect((await repository.entry('u1', '20261102_b1').get()).data()!.containsKey('updatedAt'), isFalse);
      expect(focused, ['b1']);
    });

    testWidgets('저장에 실패하면 스낵바로 알리고 카드에 머문다', (tester) async {
      await open(tester, user: 'someone-else');
      await tester.ensureVisible(find.byKey(const ValueKey('story-background-1')));
      await tester.tap(find.byKey(const ValueKey('story-background-1')));
      await tester.pump();
      await tapSave(tester);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(focused, isEmpty);
      expect(find.text('이야기 저장하기'), findsOneWidget);
    });

    testWidgets('기록 보관소에서 연 카드는 저장 뒤 앞 목록으로 돌아간다', (tester) async {
      await open(tester, returnOnSave: true);
      await tapSave(tester);
      expect(find.text('앞 목록'), findsOneWidget);
      expect(find.text('이야기 저장하기'), findsNothing);
      expect(focused, isEmpty);
    });
  });

  testWidgets('하루 카드 글 고치기를 다시 열면 쓰던 글을 이어서 쓸지 묻고, 취소하면 임시 글을 지운다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = DraftStore.dailyKey('20261102_b1');
    await tester.runAsync(() => DraftStore().save(key, 'u1', {'oneLine': '쓰다 만 한 줄', 'body': '쓰다 만 본문'}));
    final db = FakeFirebaseFirestore();
    final repository = DailyEntryRepository(firestore: db, auth: _FakeAuth(_FakeUser('u1')));
    await repository.entry('u1', '20261102_b1').set({'status': 'ready', 'revision': 1, 'bookTitle': '채식주의자',
      'author': '한강', 'oneLine': '답답했지만 이해됐다', 'body': '영혜가 답답했다.', 'comment': '끝까지 함께했네',
      'frogIndex': 2, 'highlights': [], 'style': {}, 'bookId': 'b1', 'date': '2026-11-02'});
    await tester.pumpWidget(MaterialApp(home: DailyCardPage(uid: 'u1', entryId: '20261102_b1', repository: repository,
      storyCount: (_, _) async => 1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이야기 수정하기'));
    await tester.pumpAndSettle();
    expect(find.text('쓰던 글을 이어서 쓸까요?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-resume')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const ValueKey('daily-card-oneline'))).controller!.text, '쓰다 만 한 줄');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('daily-card-body'))).controller!.text, '쓰다 만 본문');
    // 고치는 동안 입력이 멈추면 임시 저장한다
    await tester.enterText(find.byKey(const ValueKey('daily-card-oneline')), '조금 더 쓴 한 줄');
    await tester.pump(const Duration(milliseconds: 600));
    expect((await tester.runAsync(() => DraftStore().load(key, 'u1')))?['oneLine'], '조금 더 쓴 한 줄');
    await tester.ensureVisible(find.text('취소'));
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(() => DraftStore().load(key, 'u1')), isNull);
    // 임시 글이 없으면 묻지 않는다
    await tester.tap(find.text('이야기 수정하기'));
    await tester.pumpAndSettle();
    expect(find.text('쓰던 글을 이어서 쓸까요?'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('완독 화면 수치: 함께한 날·나의 이야기 수와 첫·마지막 한 줄(다 만든 카드만)', () {
    final stats = CompletionStats.fromEntries([
      {'status': 'ready', 'date': '2026-11-05', 'oneLine': '두 번째 생각'},
      {'status': 'ready', 'date': '2026-11-02', 'oneLine': '처음 생각'},
      {'status': 'ready', 'date': '2026-11-05', 'oneLine': '같은 날 다른 책'},
      {'status': 'failed', 'date': '2026-11-09', 'oneLine': ''},
    ]);
    expect(stats.days, 2);
    expect(stats.stories, 3);
    expect(stats.first!.line, '처음 생각');
    expect(stats.last!.date, '2026-11-05');
    expect(CompletionStats.fromEntries([]).stories, 0);
  });

  testWidgets('책 카드는 타임라인·처음의 나·지금의 나를 보여 주고, 숨긴 섹션은 보기에서 빠진다', (tester) async {
    final data = <String, dynamic>{'title': '영혜와 함께한 생각', 'bookTitle': '채식주의자', 'author': '한강', 'body': '종합 글',
      'materialCount': 3, 'version': 2,
      'timeline': [{'entryId': '20261102_b1', 'date': '2026-11-02', 'line': '답답했다'},
        {'entryId': '', 'date': '2026-11-20', 'line': '이해했다'}],
      'firstSelf': {'text': '답답했어'}, 'nowSelf': {'text': '이해했어'},
      'sections': {'scene': '고기를 거부하는 장면', 'comment': '끝까지 함께해서 좋았어'}};
    String? toggled;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: BookCardView(data: data,
        visibility: const {'scene': false}, onToggle: (key) => toggled = key)))));
    expect(find.text('11/2'), findsOneWidget); // 타임라인은 날짜로 표시한다(책갈피 삭제)
    expect(find.text('완독'), findsOneWidget);
    expect(find.text('“답답했어”'), findsOneWidget);
    expect(find.text('인상 깊은 장면'), findsOneWidget); // 편집 중에는 숨긴 섹션도 흐리게 보인다
    await tester.tap(find.byKey(const ValueKey('book-section-toggle-scene')));
    expect(toggled, 'scene');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: BookCardView(data: data,
        visibility: const {'scene': false})))));
    expect(find.text('인상 깊은 장면'), findsNothing);
    expect(find.text('개굴이 한마디'), findsOneWidget);
    expect(bookTimelineLabel({'entryId': 'x', 'date': '2026-11-02'}), '11/2');
  });
}
