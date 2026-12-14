import 'dart:async';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';
import 'package:gaegulbook/features/recommendation/book_recommendation_page.dart';
import 'package:gaegulbook/features/recommendation/recommendation_api.dart';
import 'package:gaegulbook/features/recommendation/reference_recommendation_data.dart';

// 플랫폼 인터페이스는 firebase_auth·firebase_core가 함께 가져온다(가짜 로그인용)
// ignore_for_file: depend_on_referenced_packages

/// 작성: 2026-12-14 01:00 · 박건준
/// 클래스: _FakeUser
/// 목적: 가짜 로그인 사용자(u1). 추천 화면이 `FirebaseAuth.instance`로
///       본인인지 확인할 때 쓴다.
class _FakeUser extends UserPlatform {
  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: _FakeUser
  /// 목적: u1 사용자 값을 만든다.
  /// 인자: auth — 가짜 로그인 플랫폼
  _FakeUser(FirebaseAuthPlatform auth) : super(auth, _FakeMultiFactor(auth), InternalUserDetails(
    userInfo: InternalUserInfo(uid: 'u1', displayName: '개굴친구', isAnonymous: false, isEmailVerified: true,
      providerId: 'firebase', creationTimestamp: DateTime(2026, 11, 20).millisecondsSinceEpoch),
    providerData: const []));
}

/// 작성: 2026-12-14 01:00 · 박건준
/// 클래스: _FakeMultiFactor
/// 목적: 가짜 다단계 인증(쓰지 않는다).
class _FakeMultiFactor extends MultiFactorPlatform {
  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: _FakeMultiFactor
  /// 목적: 가짜 다단계 인증을 만든다.
  /// 인자: auth — 가짜 로그인 플랫폼
  _FakeMultiFactor(super.auth);
}

/// 작성: 2026-12-14 01:00 · 박건준
/// 클래스: _FakeAuthPlatform
/// 목적: 가짜 로그인 플랫폼. 늘 u1로 로그인한 상태다.
class _FakeAuthPlatform extends FirebaseAuthPlatform {
  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: _FakeAuthPlatform
  /// 목적: 가짜 로그인 플랫폼을 만든다.
  _FakeAuthPlatform() : super();

  /// 로그인한 사용자(u1)
  late final UserPlatform _user = _FakeUser(this);

  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: delegateFor
  /// 목적: 앱마다 같은 가짜 플랫폼을 준다.
  /// 인자: app — Firebase 앱
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: setInitialValues
  /// 목적: 처음 값은 받지 않는다.
  /// 인자: currentUser — 쓰지 않는다
  ///       languageCode — 쓰지 않는다
  @override
  FirebaseAuthPlatform setInitialValues({InternalUserDetails? currentUser, String? languageCode}) => this;

  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: currentUser
  /// 목적: 지금 사용자(u1).
  @override
  UserPlatform? get currentUser => _user;

  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: currentUser
  /// 목적: 사용자는 바꾸지 않는다.
  /// 인자: userPlatform — 쓰지 않는다
  @override
  set currentUser(UserPlatform? userPlatform) {}

  /// 작성: 2026-12-14 01:00 · 박건준
  /// 함수: authStateChanges
  /// 목적: 로그인 상태(늘 u1).
  @override
  Stream<UserPlatform?> authStateChanges() => Stream.value(_user);
}

/// 작성: 2026-12-14 01:00 · 박건준
/// 수정: 2026-12-14 09:40 · 박건준
/// 함수: main
/// 목적: 취향 저격 대표 카드의 주제 태그(15c)를 확인한다. 태그가 있으면
///       "#주제"를 특별판·"전에 추천했던 책" 앞에 보이고, 태그·표시가 모두
///       없으면 태그 줄을 그리지 않는다. 옛 이력처럼 `tags`가 없는 응답은
///       빈 목록으로 읽는다. 목록 불러오는 중 막대 로딩(15e)도 본다. 책 정보는
///       테스트용이다.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseAuthPlatform.instance = _FakeAuthPlatform();
  });

  Future<ReferenceRecommendationShelf> shelf(String uid) async => ReferenceRecommendationShelf(nickname: '개굴친구',
    entries: [ReferenceShelfEntry(documentId: 'b_demian', completed: true, registeredAt: DateTime(2026, 11, 1),
      completedAt: DateTime(2026, 11, 20), book: const ShelfBook(id: '9788937460449', title: '데미안',
        author: '헤르만 헤세', cover: '', publisher: '예시출판'))]);

  Future<void> open(WidgetTester tester, Map<String, dynamic> first) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = RecommendationApi(call: (data, requestId) async => {'id': 'rec1', 'books': [
      {'bookKey': '9788900000201', 'isbn': '9788900000201', 'title': '수레바퀴 아래서', 'authors': ['헤르만 헤세'],
        'reason': '자라는 마음의 무게를 따라가는 소설이야.', 'source': 'ai', 'thumbnail': '', 'contents': '', ...first},
    ]});
    await tester.pumpWidget(MaterialApp(home: BookRecommendationPage(uid: 'u1', api: api, loadShelf: shelf)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  Finder inFeatured(String text) => find.descendant(of: find.byKey(const ValueKey('recommend-featured')),
    matching: find.text(text));

  testWidgets('태그가 있으면 #주제를 특별판·전에 추천했던 책 앞에 보인다', (tester) async {
    await open(tester, {'tags': ['성장', '자아'], 'seenBefore': true, 'edition': 'special', 'editionLabel': '리커버판'});
    expect(inFeatured('#성장'), findsOneWidget);
    expect(inFeatured('#자아'), findsOneWidget);
    expect(inFeatured('#비슷한 장르'), findsNothing); // 탭 이름은 태그로 쓰지 않는다
    final labels = tester.widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('recommend-featured-tags')),
      matching: find.byType(Text))).map((t) => t.data).toList();
    expect(labels, ['#성장', '#자아', '리커버판', '전에 추천했던 책']);
  });

  testWidgets('태그도 특별판·전에 추천했던 책도 없으면 태그 줄을 그리지 않는다', (tester) async {
    await open(tester, {'tags': <String>[]});
    expect(find.byKey(const ValueKey('recommend-featured-tags')), findsNothing);
    expect(inFeatured('#비슷한 장르'), findsNothing);
    expect(inFeatured('자라는 마음의 무게를 따라가는 소설이야.'), findsOneWidget);
  });

  testWidgets('옛 이력처럼 tags가 없으면 태그 없이 다른 표시만 남는다', (tester) async {
    await open(tester, {'seenBefore': true});
    final labels = tester.widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('recommend-featured-tags')),
      matching: find.byType(Text))).map((t) => t.data).toList();
    expect(labels, ['전에 추천했던 책']);
  });

  testWidgets('목록 불러오는 중은 작은 막대 로딩 하나뿐이고(대표 카드는 자리 표시), 결과가 오면 막대를 끝까지 채운 뒤 보인다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final reply = Completer<Map<String, dynamic>>();
    final api = RecommendationApi(call: (data, requestId) => reply.future);
    await tester.pumpWidget(MaterialApp(home: BookRecommendationPage(uid: 'u1', api: api, loadShelf: shelf)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 10));
    expect(find.byKey(const ValueKey('recommend-waiting')), findsOneWidget);
    expect(find.text('개굴이가 책을 고르고 있어요 · · ·'), findsOneWidget);
    expect(find.text('다음 이야기를 고르고 있어…'), findsNothing);
    // 로딩 표시는 막대 하나: 대표 카드 자리는 글 없는 자리 표시(15f)
    expect(find.byKey(const ValueKey('recommend-featured-placeholder')), findsOneWidget);
    expect(find.textContaining('고르고 있어요…'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    reply.complete({'id': 'rec1', 'books': [
      {'bookKey': '9788900000201', 'isbn': '9788900000201', 'title': '수레바퀴 아래서', 'authors': ['헤르만 헤세'],
        'reason': '자라는 마음의 무게를 따라가는 소설이야.', 'source': 'ai', 'thumbnail': '', 'contents': ''},
    ]});
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('recommend-waiting')), findsOneWidget);
    expect(inFeatured('수레바퀴 아래서'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recommend-waiting')), findsNothing);
    expect(inFeatured('수레바퀴 아래서'), findsWidgets); // 제목과 표지 대체 그림
    expect(find.byKey(const ValueKey('recommend-featured-placeholder')), findsNothing);
  });

  test('응답의 tags는 글만 읽고, 없거나 목록이 아니면 빈 목록이다', () {
    RecommendedBook read(Object? tags) => RecommendedBook.fromJson({'bookKey': '9788900000201', 'title': '책',
      'tags': ?tags});
    expect(read(['희망', ' 성장 ', '', 3, null]).tags, ['희망', '성장']);
    expect(read(null).tags, isEmpty);
    expect(read('희망').tags, isEmpty);
  });
}
