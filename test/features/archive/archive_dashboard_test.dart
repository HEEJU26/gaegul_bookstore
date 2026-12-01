import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/archive/archive_dashboard.dart';

/// 작성: 2026-12-02 01:10 · 박건준
/// 클래스: _FakeUser
/// 목적: 테스트용 로그인 사용자. `uid`만 쓴다.
class _FakeUser implements User {
  /// 작성: 2026-12-02 01:10 · 박건준
  /// 함수: _FakeUser
  /// 목적: 사용자 id로 가짜 사용자를 만든다.
  /// 인자: uid — 사용자 id
  _FakeUser(this.uid);
  @override
  final String uid;

  /// 작성: 2026-12-02 01:10 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-02 01:10 · 박건준
/// 클래스: _FakeAuth
/// 목적: 테스트용 Firebase 로그인. `currentUser`만 쓴다.
class _FakeAuth implements FirebaseAuth {
  /// 작성: 2026-12-02 01:10 · 박건준
  /// 함수: _FakeAuth
  /// 목적: 로그인한 사용자를 정해 가짜 로그인을 만든다.
  /// 인자: currentUser — 로그인한 사용자
  _FakeAuth(this.currentUser);
  @override
  final User? currentUser;

  /// 작성: 2026-12-02 01:10 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 나머지 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-02 01:10 · 박건준
/// 함수: main
/// 목적: 기록 보관소 화면을 확인한다(검색창 키보드 유지).
void main() {
  late FakeFirebaseFirestore db;

  setUp(() => db = FakeFirebaseFirestore());

  /// 서재 책 n권을 넣고 기록 보관소를 띄운다(360×740)
  Future<void> open(WidgetTester tester, {int books = 3}) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (var i = 0; i < books; i++) {
      await db.doc('users/u1/books/b$i').set({'title': '책 ${String.fromCharCode(0xAC00 + i)}', 'author': '저자 $i',
        'status': i.isEven ? 'reading' : 'completed', 'registeredAt': Timestamp.fromMillisecondsSinceEpoch(1000 * i),
        if (i.isOdd) 'completedAt': Timestamp.fromDate(DateTime(2026, 11, 1 + i))});
    }
    final docs = (await db.collection('users/u1/books').get()).docs;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ArchiveDashboard(uid: 'u1', books: docs, reviews: const [],
      onOpenBook: (_) {}, auth: _FakeAuth(_FakeUser('u1')),
      bookCards: db.collection('users/u1/bookCards').snapshots()))));
    await tester.pumpAndSettle();
  }

  Finder field() => find.descendant(of: find.byKey(const ValueKey('archive-search')), matching: find.byType(EditableText));

  testWidgets('검색창을 열고 키보드가 올라와도 검색창이 그대로이고 키보드가 유지된다', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('기록 검색'));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field()).focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    final before = tester.state<EditableTextState>(field());

    tester.view.viewInsets = const FakeViewPadding(bottom: 1200); // 키보드 400dp
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.state<EditableTextState>(field()), same(before));
    expect(tester.widget<EditableText>(field()).focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byKey(const ValueKey('archive-search')), '책');
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
