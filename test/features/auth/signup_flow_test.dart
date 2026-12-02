import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/auth/signup_flow.dart';
import 'package:gaegulbook/features/auth/signup_store.dart';
import 'package:gaegulbook/features/auth/signup_taste.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/recommendation/recommendation_api.dart';

/// 작성: 2026-12-01 19:54 · 박건준
/// 함수: main
/// 목적: 가입 절차를 확인한다(필수 동의 없이 진행 불가, 연구 보관 동의 기본
///       꺼짐, 성별·연령대 건너뛰기, 중간에 닫은 뒤 이어서, 추천 실패 안내,
///       약관 버전이 바뀌면 다시 동의). 저장소는 가짜 Firestore, 서버
///       추천·화면 이동은 가짜다.
void main() {
  const uid = 'user-signup';
  late FakeFirebaseFirestore db;
  late SignupStore store;
  late List<List<String>> recommendCalls;

  setUp(() {
    db = FakeFirebaseFirestore();
    store = SignupStore(firestore: db);
    recommendCalls = [];
  });

  /// 가짜 의존성. recommend는 주어진 결과를 돌려주거나 실패한다
  SignupDeps deps({Future<RecommendationResult> Function()? recommend}) => SignupDeps(
    store: store,
    recommend: (emotions, interests) {
      recommendCalls.add([...emotions, ...interests]);
      return recommend?.call() ?? Future.error(StateError('서버 실패'));
    },
    onComplete: (_) async {},
    hasBook: (_) async => false,
    addBook: (_, _, _) async {},
    openSearch: (_, _) async {},
    openRecipe: (_, _) async {},
  );

  /// 가입 화면을 띄운다(넉넉한 화면 크기)
  Future<bool Function()> pump(WidgetTester tester, SignupState initial, SignupDeps d) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var done = false;
    await tester.pumpWidget(MaterialApp(home: SignupFlow(uid: uid, initial: initial, deps: d, onDone: () => done = true)));
    await tester.pumpAndSettle();
    return () => done;
  }

  /// 지금 버전 필수 동의·연구 보관·닉네임까지 마친 사용자 문서
  Map<String, dynamic> agreedUser(int step) => {
    'consents': {
      for (final key in requiredConsents) key: {'version': consentVersions[key], 'agreedAt': Timestamp.now()},
      'research': {'agreed': false, 'version': consentVersions['research'], 'at': Timestamp.now()},
    },
    'nickname': '개굴친구', 'signupStep': step,
    'taste': {'emotions': ['조금 지쳤어요'], 'interests': ['에세이']},
  };

  Future<Map<String, dynamic>> saved() async => (await db.doc('users/$uid').get()).data() ?? {};

  testWidgets('필수 동의 3개를 모두 체크해야 다음으로 가고, 지금 버전과 동의 시각을 저장한다', (tester) async {
    await pump(tester, const SignupState(savedStep: SignupStep.terms), deps());
    expect(find.textContaining('약관에 동의해 주세요'), findsOneWidget);

    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(find.text('필수 항목에 모두 동의해 주세요.'), findsOneWidget);

    await tester.tap(find.text('[필수] 서비스 이용약관 동의'));
    await tester.tap(find.text('[필수] 개인정보 수집·이용 동의'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('연구 보관에 동의할까요?'), findsNothing); // 만 14세 확인이 빠졌다
    expect((await saved())['consents'], isNull);

    await tester.tap(find.text('[필수] 만 14세 이상입니다'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('연구 보관에 동의할까요?'), findsOneWidget);
    final consents = (await saved())['consents'] as Map;
    for (final key in requiredConsents) {
      expect(consents[key]['version'], consentVersions[key]);
      expect(consents[key]['agreedAt'], isA<Timestamp>());
    }
    expect((await saved())['signupStep'], SignupStep.research);
    expect((await saved())['createdAt'], isA<Timestamp>());
  });

  testWidgets('연구 보관 동의는 기본으로 꺼져 있고, 그대로 넘어가면 동의하지 않음으로 저장한다', (tester) async {
    final data = agreedUser(SignupStep.research)..['consents'].remove('research');
    await pump(tester, SignupState.fromMap(data), deps());
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    final research = ((await saved())['consents'] as Map)['research'] as Map;
    expect(research['agreed'], isFalse);
    expect(research['version'], consentVersions['research']);
    expect(find.textContaining('닉네임을 정해주세요'), findsOneWidget);
  });

  testWidgets('성별·연령대는 골랐다가도 건너뛰면 저장하지 않고 결과 단계로 간다', (tester) async {
    await db.doc('users/$uid').set(agreedUser(SignupStep.profile));
    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.profile)), deps());
    expect(find.textContaining('성별과 연령대를'), findsOneWidget);

    await tester.tap(find.text('여성'));
    await tester.tap(find.text('20대'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('건너뛰기'));
    await tester.pumpAndSettle();
    final profile = (await saved())['profile'] as Map;
    expect(profile['gender'], isNull);
    expect(profile['ageBand'], isNull);
    expect(find.text('이런 책을 추천해드려요'), findsOneWidget);
    expect(recommendCalls.single, ['조금 지쳤어요', '에세이']); // 성별·연령대는 추천 요청에도 없다
  });

  testWidgets('중간에 닫았다가 다시 열면 저장한 단계(관심 분야)부터 이어서 한다', (tester) async {
    await db.doc('users/$uid').set(agreedUser(SignupStep.interests));
    final state = await store.load(uid);
    expect(state.isComplete, isFalse);
    await pump(tester, state, deps());
    expect(find.textContaining('관심 있는 분야를'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
  });

  testWidgets('추천을 받지 못하면 규칙 문장과 "나중에 홈에서 추천받기" 안내를 보이고 다음으로 갈 수 있다', (tester) async {
    await db.doc('users/$uid').set(agreedUser(SignupStep.result));
    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps());
    expect(find.text(ruleSummary(['조금 지쳤어요'], ['에세이'])), findsOneWidget);
    expect(find.textContaining('나중에 홈에서 추천받기'), findsOneWidget);
    expect(((await saved())['taste'] as Map)['summary'], ruleSummary(['조금 지쳤어요'], ['에세이']));

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.textContaining('첫 칸에 꽂을 책은 뭐야?'), findsOneWidget);
    expect((await saved())['signupStep'], SignupStep.firstBook);
  });

  testWidgets('추천을 받으면 서버 성향 문장과 3권을 보인다', (tester) async {
    RecommendedBook book(String title) => RecommendedBook(bookKey: '978000000000${title.length}', reason: '$title 이유',
      book: ShelfBook(id: '978000000000${title.length}', title: title, author: '작가', cover: '', publisher: ''));
    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps(recommend: () async =>
      RecommendationResult(id: 'r1', summary: "당신은 '쉬어 가고 싶은 마음'을 가지고 있어요.",
        books: [book('가'), book('나나'), book('다다다'), book('라라라라')])));
    expect(find.text("당신은 '쉬어 가고 싶은 마음'을 가지고 있어요."), findsOneWidget);
    expect(find.text('서재에 담기'), findsNWidgets(3));
    expect(find.textContaining('나중에 홈에서 추천받기'), findsNothing);
  });

  testWidgets('첫 책 단계에서 가입을 마치면 가입 완료 시각을 저장한다', (tester) async {
    await db.doc('users/$uid').set(agreedUser(SignupStep.firstBook));
    final done = await pump(tester, SignupState.fromMap(agreedUser(SignupStep.firstBook)), deps());
    await tester.tap(find.text('다음에 꽂을게'));
    await tester.pumpAndSettle();
    expect(done(), isTrue);
    expect((await saved())['signupCompletedAt'], isA<Timestamp>());
    expect((await store.load(uid)).isComplete, isTrue);
  });

  test('다시 시작 단계: 처음·약관·연구 보관·닉네임이 빠지면 그 단계로, 약관 버전만 바뀌면 약관만', () {
    expect(const SignupState().resumeStep, SignupStep.welcome);
    final old = agreedUser(SignupStep.result)..['signupCompletedAt'] = Timestamp.now();
    (old['consents'] as Map)['terms'] = {'version': '2000-01-01', 'agreedAt': Timestamp.now()};
    final outdated = SignupState.fromMap(old);
    expect(outdated.isComplete, isFalse);
    expect(outdated.reconsentOnly, isTrue);
    expect(outdated.resumeStep, SignupStep.terms);
    final noName = SignupState.fromMap(agreedUser(SignupStep.result)..['nickname'] = '');
    expect(noName.resumeStep, SignupStep.nickname);
    expect(SignupState.fromMap(agreedUser(SignupStep.profile)).resumeStep, SignupStep.profile);
    // 예전 가입 문서(completed만 있음)는 가입 화면으로 보낸다
    expect(SignupState.fromMap({'nickname': '예전', 'completed': true, 'topics': ['일상']}).isComplete, isFalse);
  });

  test('닉네임은 2~12자이고 줄바꿈을 쓸 수 없다', () {
    expect(nicknameError('개'), isNotNull);
    expect(nicknameError('개굴'), isNull);
    expect(nicknameError('가' * 13), isNotNull);
    expect(nicknameError('개굴\n친구'), isNotNull);
  });

  testWidgets('약관 버전만 바뀐 사용자는 약관에 다시 동의하면 바로 앱으로 간다', (tester) async {
    final old = agreedUser(SignupStep.firstBook)..['signupCompletedAt'] = Timestamp.now();
    (old['consents'] as Map)['privacy'] = {'version': '2000-01-01', 'agreedAt': Timestamp.now()};
    await db.doc('users/$uid').set(old);
    final done = await pump(tester, SignupState.fromMap(old), deps());
    expect(find.textContaining('약관이 바뀌었어요'), findsOneWidget);
    expect(find.byTooltip('뒤로'), findsNothing);
    await tester.tap(find.text('전체 동의'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동의하고 계속하기'));
    await tester.pumpAndSettle();
    expect(done(), isTrue);
    expect((await store.load(uid)).isComplete, isTrue);
  });
}
