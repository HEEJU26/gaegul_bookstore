import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/story/book_card_page.dart';
import 'package:gaegulbook/features/story/completion_page.dart';
import 'package:gaegulbook/features/story/daily_card_page.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';
import 'package:gaegulbook/features/story/story_details.dart';
import 'package:gaegulbook/features/story/story_drafting_scene.dart';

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
/// 함수: main
/// 목적: 이야기 쓰는 중 단계 표시, 하루 카드 편집 저장, 완독 화면 수치, 책 카드
///       섹션 표시를 확인한다.
void main() {
  testWidgets('이야기 쓰는 중은 네 단계를 보여 주고 지금 단계까지 진행을 표시한다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: StoryDraftingScene(stage: StoryDraftStage.checking))));
    await tester.pump(const Duration(milliseconds: 100));
    for (final step in ['대화에서 네가 한 말 고르기', '글로 엮기', '네 말 그대로인지 확인하기', '저장하기']) {
      expect(find.text(step), findsOneWidget);
    }
    expect(find.bySemanticsLabel('글로 엮기, 완료'), findsOneWidget);
    expect(find.bySemanticsLabel('네 말 그대로인지 확인하기, 진행 중'), findsOneWidget);
    expect(find.bySemanticsLabel('저장하기, 대기'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('하루 카드에서 한 줄을 고치고 책갈피로 저장하면 편집 필드가 저장된다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = FakeFirebaseFirestore();
    final repository = DailyEntryRepository(firestore: db, auth: _FakeAuth(_FakeUser('u1')));
    await repository.entry('u1', '20261102_b1').set({'status': 'ready', 'revision': 1, 'bookTitle': '채식주의자',
      'author': '한강', 'oneLine': '답답했지만 이해됐다', 'body': '영혜가 답답했다.\n그래도 이해됐다.', 'comment': '끝까지 함께했네',
      'frogIndex': 2, 'highlights': [], 'style': {}});
    await tester.pumpWidget(MaterialApp(home: DailyCardPage(uid: 'u1', entryId: '20261102_b1', repository: repository)));
    await tester.pumpAndSettle();
    expect(find.text('답답했지만 이해됐다'), findsWidgets);
    await tester.tap(find.text('✏️ 이야기 수정하기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('daily-card-oneline')), '고친 오늘의 한 줄');
    await tester.tap(find.text('고치기 완료'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('📌 책갈피로 저장'));
    await tester.pumpAndSettle();
    final saved = (await repository.entry('u1', '20261102_b1').get()).data()!;
    expect(saved['oneLine'], '고친 오늘의 한 줄');
    expect(saved['body'], '영혜가 답답했다.\n그래도 이해됐다.');
    expect(saved['revision'], 1); // 판은 서버만 올린다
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
      'timeline': [{'entryId': '20261102_b1', 'date': '2026-11-02', 'bookmarkPercent': 40, 'line': '답답했다'},
        {'entryId': '', 'date': '2026-11-20', 'bookmarkPercent': 100, 'line': '이해했다'}],
      'firstSelf': {'text': '답답했어'}, 'nowSelf': {'text': '이해했어'},
      'sections': {'scene': '고기를 거부하는 장면', 'comment': '끝까지 함께해서 좋았어'}};
    String? toggled;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: BookCardView(data: data,
        visibility: const {'scene': false}, onToggle: (key) => toggled = key)))));
    expect(find.text('40%'), findsOneWidget);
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
