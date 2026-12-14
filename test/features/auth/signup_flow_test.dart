import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:gaegulbook/core/config/policy_links.dart';
import 'package:gaegulbook/core/design/app_text.dart';
import 'package:gaegulbook/core/design/design_scale.dart';
import 'package:gaegulbook/core/design/app_theme.dart';
import 'package:gaegulbook/core/widgets/book_cover.dart';
import 'package:gaegulbook/features/auth/signup_flow.dart';
import 'package:gaegulbook/features/auth/signup_store.dart';
import 'package:gaegulbook/features/auth/signup_taste.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/recommendation/recommendation_api.dart';

/// 작성: 2026-12-01 19:54 · 박건준
/// 수정: 2026-12-15 08:28 · 박건준
/// 함수: main
/// 목적: 가입 절차를 확인한다(필수 동의 없이 진행 불가, 약관 "보기"는 웹
///       문서, 연구 보관 동의 기본 꺼짐, 닉네임 다음 환영, 성별·연령대
///       건너뛰기, 중간에 닫은 뒤 이어서, 옛 단계 번호 변환, 관심 분야
///       3칸씩 4줄(폭 360·393·412), 취향 분석 중 막대, 취향 결과 4권·2권·
///       0권 표시와 대표책 주제 태그, 가입 완료, 약관 버전이 바뀌면 다시
///       동의). 저장소는 가짜 Firestore,
///       서버 추천·화면 이동은 가짜다.
void main() {
  const uid = 'user-signup';
  late FakeFirebaseFirestore db;
  late SignupStore store;
  late List<List<String>> recommendCalls;
  late List<String> openedBooks;

  setUp(() {
    db = FakeFirebaseFirestore();
    store = SignupStore(firestore: db);
    recommendCalls = [];
    openedBooks = [];
  });

  /// 가짜 의존성. recommend는 주어진 결과를 돌려주거나 실패한다. 연 웹 문서는
  /// opened에 모은다
  final opened = <Uri>[];
  SignupDeps deps({Future<RecommendationResult> Function()? recommend}) => SignupDeps(
    openUrl: (uri) async { opened.add(uri); return true; },
    store: store,
    recommend: (emotions, interests) {
      recommendCalls.add([...emotions, ...interests]);
      return recommend?.call() ?? Future.error(StateError('서버 실패'));
    },
    onComplete: (_) async {},
    openBook: (_, _, _, item) async => openedBooks.add(item.book.title),
  );

  /// 추천 책 하나(제목 길이로 ISBN 끝자리를 만든다)
  RecommendedBook book(String title) => RecommendedBook(bookKey: '978000000000${title.length}', reason: '$title 이유',
    book: ShelfBook(id: '978000000000${title.length}', title: title, author: '작가', cover: '', publisher: ''));

  /// 주어진 책들로 성공하는 추천
  Future<RecommendationResult> Function() books(List<String> titles) => () async => RecommendationResult(id: 'r1',
    summary: "당신은 '쉬어 가고 싶은 마음'을 가지고 있어요.", books: [for (final t in titles) book(t)]);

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
    'nickname': '개굴친구', 'signupStep': step, 'signupStepVersion': SignupStep.format,
    'taste': {'emotions': ['조금 지쳤어요'], 'interests': ['에세이']},
  };

  Future<Map<String, dynamic>> saved() async => (await db.doc('users/$uid').get()).data() ?? {};

  testWidgets('필수 동의 3개를 모두 체크해야 다음으로 가고, 지금 버전과 동의 시각을 저장한다', (tester) async {
    await pump(tester, const SignupState(savedStep: SignupStep.terms), deps());
    expect(find.textContaining('약관에 동의해 주세요'), findsOneWidget);

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.text('필수 항목에 모두 동의해 주세요.'), findsOneWidget);

    await tester.tap(find.text('[필수] 서비스 이용약관 동의'));
    await tester.tap(find.text('[필수] 개인정보 수집·이용 동의'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.textContaining('연구 보관에 동의할까요?'), findsNothing); // 만 14세 확인이 빠졌다
    expect((await saved())['consents'], isNull);

    await tester.tap(find.text('[필수] 만 14세 이상입니다'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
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

  testWidgets('약관 "보기"는 정책 사이트의 이용약관·개인정보처리방침·14세 조항을 연다', (tester) async {
    opened.clear();
    await pump(tester, const SignupState(savedStep: SignupStep.terms), deps());
    await tester.tap(find.byKey(const ValueKey('consent-view-terms')));
    await tester.tap(find.byKey(const ValueKey('consent-view-privacy')));
    await tester.tap(find.byKey(const ValueKey('consent-view-age14')));
    await tester.pumpAndSettle();
    expect(opened, [PolicyLinks.terms, PolicyLinks.privacy, PolicyLinks.termsAge]);
    expect(PolicyLinks.privacy.toString(), 'https://gaegulbook-app.web.app/privacy');
    expect(PolicyLinks.termsAge.toString(), 'https://gaegulbook-app.web.app/terms#age');
  });

  testWidgets('연구 보관 동의는 기본으로 꺼져 있고, 그대로 넘어가면 동의하지 않음으로 저장한다', (tester) async {
    final data = agreedUser(SignupStep.research)..['consents'].remove('research');
    await pump(tester, SignupState.fromMap(data), deps());
    expect(tester.getSemantics(find.text('대화 연구 보관에 동의')), isSemantics(hasCheckedState: true, isChecked: false));
    expect(find.textContaining('이용할 수 있어요.'), findsOneWidget);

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
    expect(find.textContaining('나중에 홈에서 추천받기'), findsOneWidget); // 가짜 추천은 실패한다
    expect(recommendCalls.single, ['조금 지쳤어요', '에세이']); // 성별·연령대는 추천 요청에도 없다
  });

  testWidgets('중간에 닫았다가 다시 열면 저장한 단계(관심 분야)부터 이어서 한다', (tester) async {
    await db.doc('users/$uid').set(agreedUser(SignupStep.interests));
    final state = await store.load(uid);
    expect(state.isComplete, isFalse);
    await pump(tester, state, deps());
    expect(find.text('관심 분야를 선택해주세요.'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
  });

  for (final size in const [Size(360, 760), Size(393, 852), Size(412, 915)]) {
    testWidgets('관심 분야는 폭 ${size.width.toInt()}에서도 3칸씩 4줄이고 [다음] 버튼과 겹치지 않는다', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // 앱과 같이 반응형 틀(15g)로 감싼다. 폭 360이면 안쪽은 402 × (760 ÷ 0.896)
      await tester.pumpWidget(MaterialApp(builder: (context, child) => DesignScaleFrame(child: child),
        home: SignupFlow(uid: uid,
          initial: SignupState.fromMap(agreedUser(SignupStep.interests)), deps: deps(), onDone: () {})));
      await tester.pumpAndSettle();

      /// 분야 칸 하나의 자리(글씨를 감싼 가장 가까운 Material)
      Rect tile(String label) =>
          tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(Material)).first);
      final rects = [for (final label in signupInterests) tile(label)];
      expect(rects, hasLength(12));
      for (var row = 0; row < 4; row++) {
        final line = rects.sublist(row * 3, row * 3 + 3);
        expect(line.map((r) => r.top).toSet(), hasLength(1), reason: '${row + 1}째 줄 칸 3개가 같은 높이');
        if (row > 0) expect(line.first.top, greaterThan(rects[row * 3 - 1].top));
      }
      expect(rects.first.width, lessThanOrEqualTo(102 * DesignScale.scaleFor(size.width) + .01));
      expect(tester.takeException(), isNull); // 글씨 넘침 없음
      final button = tester.getRect(find.widgetWithText(FilledButton, '다음'));
      expect(rects.last.bottom, lessThan(button.top));
    });
  }

  testWidgets('추천을 받지 못하면 규칙 문장과 "나중에 홈에서 추천받기" 안내를 보이고, [다음]을 누르면 가입을 마친다', (tester) async {
    await db.doc('users/$uid').set(agreedUser(SignupStep.result));
    final done = await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps());
    // 규칙 문장(마음 부분은 굵게 나눠 그린다)
    expect(find.textContaining('지쳤지만, 다시 힘내고 싶은 마음', findRichText: true), findsOneWidget);
    expect(find.textContaining('나중에 홈에서 추천받기'), findsOneWidget);
    expect(((await saved())['taste'] as Map)['summary'], ruleSummary(['조금 지쳤어요'], ['에세이']));

    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(done(), isTrue);
    expect((await saved())['signupCompletedAt'], isA<Timestamp>());
    expect((await saved())['signupStep'], SignupStep.result);
    expect((await store.load(uid)).isComplete, isTrue);
  });

  testWidgets('추천 4권이면 대표책 1권 카드와 선반 3권을 보이고, 책을 누르면 추천 이유 시트를 연다', (tester) async {
    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps(recommend: books(['가', '나나', '다다다', '라라라라'])));
    expect(find.textContaining('쉬어 가고 싶은 마음', findRichText: true), findsOneWidget);
    expect(find.text('이런 책을 추천해 드려요'), findsOneWidget);
    expect(find.text('가 이유'), findsOneWidget); // 대표책만 이유를 보인다
    expect(find.text('나나 이유'), findsNothing);
    expect(find.text('개굴친구 님을 위한 추천 리스트', findRichText: true), findsOneWidget);
    for (final t in ['나나', '다다다', '라라라라']) {
      expect(find.text(t), findsWidgets);
    }
    expect(find.text('에세이'), findsOneWidget); // 대표책 태그(책 태그가 없어 고른 관심 분야)
    expect(find.textContaining('나중에 홈에서 추천받기'), findsNothing);
    expect(find.text('서재에 담기'), findsNothing);

    await tester.tap(find.text('가 이유'));
    await tester.pumpAndSettle();
    expect(openedBooks, ['가']);
  });

  testWidgets('취향 분석 중: 막대가 천천히 차오르다 결과가 오면 끝까지 채우고 결과로 넘어간다', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final waiting = Completer<RecommendationResult>();
    double bar() => tester.widget<LinearProgressIndicator>(find.byKey(const ValueKey('loading-progress-bar'))).value!;
    await tester.pumpWidget(MaterialApp(home: SignupFlow(uid: uid,
        initial: SignupState.fromMap(agreedUser(SignupStep.result)),
        deps: deps(recommend: () => waiting.future), onDone: () {})));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('개굴이가 취향을\n살펴보고 있어요'), findsOneWidget);
    expect(find.text('잠시만 기다려 주세요 · · ·'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    final early = bar();
    expect(early, inExclusiveRange(0, .9));
    await tester.pump(const Duration(seconds: 50));
    expect(bar(), closeTo(.9, .001)); // 60초에 90%에서 멈춘다
    expect((bar() - early) / 50, lessThan(early / 10)); // 뒤로 갈수록 느리다(초당 차는 양)
    waiting.complete(await books(['가'])());
    await tester.pump(); // 결과를 받아 막대 목표를 100%로
    await tester.pump(); // 움직임 시작
    await tester.pump(const Duration(milliseconds: 200));
    expect(bar(), inExclusiveRange(.9, 1)); // 끝까지 채우는 중
    expect(find.text('가 이유'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('signup-result-waiting')), findsNothing);
    expect(find.text('가 이유'), findsOneWidget);
  });

  testWidgets('대표책에 주제 태그가 있으면 고른 분야 대신 그 책의 태그를 보인다', (tester) async {
    final lead = RecommendedBook(bookKey: '9780000000001', reason: '가 이유', tags: const ['힐링', '감성', '일상', '넷째'],
      book: const ShelfBook(id: '9780000000001', title: '가', author: '작가', cover: '', publisher: ''));
    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps(recommend: () async =>
      RecommendationResult(id: 'r1', summary: "당신은 '쉬어 가고 싶은 마음'을 가지고 있어요.", books: [lead, book('나나')])));
    final tags = find.byKey(const ValueKey('signup-lead-tags'));
    expect(tester.widgetList<Text>(find.descendant(of: tags, matching: find.byType(Text))).map((t) => t.data),
      ['힐링', '감성', '일상']); // 최대 3개, #은 붙이지 않는다
    expect(find.descendant(of: tags, matching: find.text('에세이')), findsNothing);
  });

  testWidgets('추천 2권이면 대표책 1권과 선반 1권만 보인다', (tester) async {
    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps(recommend: books(['가', '나나'])));
    expect(find.text('가 이유'), findsOneWidget);
    expect(find.text('개굴친구 님을 위한 추천 리스트', findRichText: true), findsOneWidget);
    expect(find.text('나나'), findsWidgets);
    expect(find.byType(BookCover), findsNWidgets(2));
  });

  testWidgets('추천 1권이면 선반 없이 대표책만, 0권이면 안내만 보인다', (tester) async {
    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps(recommend: books(['가'])));
    expect(find.text('가 이유'), findsOneWidget);
    expect(find.text('개굴친구 님을 위한 추천 리스트', findRichText: true), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)), deps(recommend: books([])));
    expect(find.byType(BookCover), findsNothing);
    expect(find.textContaining('나중에 홈에서 추천받기'), findsOneWidget);
  });

  testWidgets('취향 결과의 닫기를 누르면 가입 완료 시각을 저장하고 홈으로 간다', (tester) async {
    await db.doc('users/$uid').set(agreedUser(SignupStep.result));
    final done = await pump(tester, SignupState.fromMap(agreedUser(SignupStep.result)),
        deps(recommend: books(['가', '나나', '다다다', '라라라라'])));
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(done(), isTrue);
    expect((await saved())['signupCompletedAt'], isA<Timestamp>());
  });

  testWidgets('새 순서: 닉네임을 저장하면 닉네임을 넣은 환영 화면, [시작하기]를 누르면 요즘 감정으로 간다', (tester) async {
    final data = agreedUser(SignupStep.nickname)..['nickname'] = '';
    await db.doc('users/$uid').set(data);
    await pump(tester, SignupState.fromMap(data), deps());
    expect(find.textContaining('닉네임을 정해주세요'), findsOneWidget);
    expect(find.text('0/12'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '개굴러');
    await tester.pumpAndSettle();
    expect(find.text('3/12'), findsOneWidget);
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    expect(find.textContaining('개굴러님,', findRichText: true), findsOneWidget);
    expect(find.textContaining('에 오신 걸', findRichText: true), findsOneWidget);
    // 개구리 그림 없음
    expect(find.image(const AssetImage('assets/images/frog_reading.png')), findsNothing);
    expect((await saved())['signupStep'], SignupStep.welcome);
    expect((await saved())['signupStepVersion'], SignupStep.format);

    await tester.tap(find.text('시작하기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('어떤 감정이 드나요?'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    expect((await saved())['signupStep'], SignupStep.emotions);

    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    // 뒤로 가면 환영
    expect(find.textContaining('에 오신 걸', findRichText: true), findsOneWidget);
  });

  testWidgets('가입 화면의 글자는 모두 Pretendard다(버튼·건너뛰기 글자 포함)', (tester) async {
    void expectPretendard() {
      for (final paragraph in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
        final family = paragraph.text.style?.fontFamily;
        if (family == 'MaterialIcons') continue; // 아이콘 글꼴
        expect(family, AppText.fontFamily, reason: paragraph.text.toPlainText());
      }
    }
    Widget themed(SignupState state, SignupDeps d) => MaterialApp(theme: AppTheme.light(),
        home: SignupFlow(uid: uid, initial: state, deps: d, onDone: () {}));
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(themed(const SignupState(), deps()));
    await tester.pumpAndSettle();
    expectPretendard();
    await tester.pumpWidget(themed(SignupState.fromMap(agreedUser(SignupStep.emotions)), deps()));
    await tester.pumpAndSettle();
    expectPretendard();
    await tester.pumpWidget(themed(SignupState.fromMap(agreedUser(SignupStep.result)),
        deps(recommend: books(['가', '나나', '다다다', '라라라라']))));
    await tester.pumpAndSettle();
    expectPretendard();
  });

  test('옛 단계 번호(형식 표시 없음)를 새 번호로 바꾼다', () {
    expect(migrateSignupStep(0, null), 0);
    expect(migrateSignupStep(1, null), SignupStep.terms); // 옛 시작
    expect(migrateSignupStep(2, null), SignupStep.terms);
    expect(migrateSignupStep(3, null), SignupStep.research);
    expect(migrateSignupStep(4, null), SignupStep.nickname);
    expect(migrateSignupStep(5, null), SignupStep.emotions);
    expect(migrateSignupStep(6, null), SignupStep.interests);
    expect(migrateSignupStep(7, null), SignupStep.profile);
    expect(migrateSignupStep(8, null), SignupStep.result);
    expect(migrateSignupStep(9, null), isNull); // 옛 첫 책 꽂기 → 가입 완료
    // 새 형식은 그대로
    expect(migrateSignupStep(4, SignupStep.format), SignupStep.welcome);
    expect(migrateSignupStep(8, SignupStep.format), SignupStep.result);
  });

  test('옛 번호로 저장한 사용자: 옛 4(닉네임)는 닉네임, 옛 5(감정)는 감정부터 이어서 한다', () {
    Map<String, dynamic> old(int step) => agreedUser(step)..remove('signupStepVersion');
    expect(SignupState.fromMap(old(4)..['nickname'] = '').resumeStep, SignupStep.nickname);
    expect(SignupState.fromMap(old(5)).resumeStep, SignupStep.emotions);
    expect(SignupState.fromMap(old(8)).resumeStep, SignupStep.result);
    expect(SignupState.fromMap({'signupStep': 1}).resumeStep, SignupStep.terms);
  });

  test('옛 9(첫 책 꽂기)에 멈춘 사용자는 읽을 때 가입 완료를 써서 앱으로 보낸다', () async {
    final old = agreedUser(9)..remove('signupStepVersion');
    await db.doc('users/$uid').set(old);
    expect(SignupState.fromMap(old).legacyFinished, isTrue);
    final state = await store.load(uid);
    expect(state.isComplete, isTrue);
    expect((await saved())['signupCompletedAt'], isA<Timestamp>());
    expect((await saved())['signupStep'], SignupStep.result);
    expect((await saved())['signupStepVersion'], SignupStep.format);
    // 이미 가입을 마친 옛 9 사용자는 다시 쓰지 않는다
    final finished = agreedUser(9)..remove('signupStepVersion')..['signupCompletedAt'] = Timestamp.now();
    expect(SignupState.fromMap(finished).legacyFinished, isFalse);
  });

  test('다시 시작 단계: 처음·약관·연구 보관·닉네임이 빠지면 그 단계로, 약관 버전만 바뀌면 약관만', () {
    expect(const SignupState().resumeStep, SignupStep.terms);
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
    final old = agreedUser(SignupStep.result)..['signupCompletedAt'] = Timestamp.now();
    (old['consents'] as Map)['privacy'] = {'version': '2000-01-01', 'agreedAt': Timestamp.now()};
    await db.doc('users/$uid').set(old);
    final done = await pump(tester, SignupState.fromMap(old), deps());
    expect(find.textContaining('약관이 바뀌었어요'), findsOneWidget);
    expect(find.byTooltip('뒤로'), findsNothing);
    await tester.tap(find.text('전체 동의'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(done(), isTrue);
    expect((await store.load(uid)).isComplete, isTrue);
  });
}
