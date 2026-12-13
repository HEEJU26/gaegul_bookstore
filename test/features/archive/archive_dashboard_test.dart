import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/core/design/app_shapes.dart';
import 'package:gaegulbook/features/archive/archive_book_style.dart';
import 'package:gaegulbook/features/archive/archive_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
/// 수정: 2026-12-14 04:10 · 박건준
/// 함수: main
/// 목적: 기록 보관소 화면을 확인한다(검색창 키보드 유지, 바깥 스크롤 하나,
///       나무 책장 + 표지(전환 없음), 정렬, 책 12권, 돋보기 모양, 저장하고
///       온 책 맨 위·강조).
void main() {
  late FakeFirebaseFirestore db;

  setUp(() {
    db = FakeFirebaseFirestore();
    SharedPreferences.setMockInitialValues({});
  });

  /// 서재 책 n권(짝수는 읽는 중, 홀수는 다 읽음)을 넣고 기록 보관소를 띄운다(360×740)
  Future<void> open(WidgetTester tester, {int books = 3, Map<int, String> titles = const {},
      Map<String, DateTime> talks = const {}, Key? key}) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (var i = 0; i < books; i++) {
      await db.doc('users/u1/books/b$i').set({'title': titles[i] ?? '책 $i', 'author': '저자 $i',
        'status': i.isEven ? 'reading' : 'completed', 'registeredAt': Timestamp.fromMillisecondsSinceEpoch(1000 * i),
        if (i.isOdd) 'completedAt': Timestamp.fromDate(DateTime(2026, 11, 1 + i))});
    }
    for (final MapEntry(:key, :value) in talks.entries) {
      await db.doc('users/u1/dailyEntries/e_$key').set({'bookId': key, 'status': 'ready', 'updatedAt': Timestamp.fromDate(value)});
    }
    final docs = (await db.collection('users/u1/books').get()).docs;
    final reviews = (await db.collection('users/u1/dailyEntries').get()).docs;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ArchiveDashboard(key: key, uid: 'u1', books: docs,
      reviews: reviews, onOpenBook: (_) {}, auth: _FakeAuth(_FakeUser('u1')),
      bookCards: db.collection('users/u1/bookCards').snapshots()))));
    await tester.pumpAndSettle();
  }

  /// 화면 왼쪽 위부터 읽는 순서로 보이는 표지 id
  List<String> coverOrder(WidgetTester tester, List<String> ids) => ids
    ..sort((a, b) {
      final pa = tester.getTopLeft(find.byKey(ValueKey('archive-cover-$a')));
      final pb = tester.getTopLeft(find.byKey(ValueKey('archive-cover-$b')));
      return pa.dy == pb.dy ? pa.dx.compareTo(pb.dx) : pa.dy.compareTo(pb.dy);
    });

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

  testWidgets('돋보기는 흰 원(36)에만 그림자가 있고 버튼 자체에는 바탕·테두리가 없다', (tester) async {
    await open(tester);
    final circle = find.byKey(const ValueKey('archive-search-circle'));
    expect(tester.getSize(circle), const Size(36, 36));
    final box = tester.widget<DecoratedBox>(find.descendant(of: circle, matching: find.byType(DecoratedBox)));
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, AppColors.surface);
    expect(decoration.border, isNull);
    expect(decoration.boxShadow, AppShapes.softShadow);
    final button = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.search));
    expect(button.style?.backgroundColor, isNull);
    expect(button.style?.side, isNull);
    // 그림자는 이 원 하나뿐(누르는 자리 전체에 그림자를 주지 않는다)
    final shadowed = find.descendant(of: find.ancestor(of: circle, matching: find.byType(Stack)).first, matching: find.byWidgetPredicate((w) =>
        w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).boxShadow != null));
    expect(shadowed, findsOneWidget);
  });

  testWidgets('책장은 나무 책장에 표지로만 꽂고 보기 전환·+N이 없다', (tester) async {
    await open(tester, books: 12);
    expect(find.byKey(const ValueKey('archive-view')), findsNothing);
    expect(find.text('책등'), findsNothing);
    expect(find.byType(ArchiveBookSpine), findsNothing);
    expect(find.textContaining('+'), findsNothing);
    expect(find.image(const AssetImage('assets/images/frog_peek.png')), findsOneWidget);
    // 12권 모두 표지(너비 56~64)로 보인다. 한 칸에 다 안 들어가면 같은 칸 안 다음 줄로
    for (var i = 0; i < 12; i++) {
      final cover = find.byKey(ValueKey('archive-cover-b$i'));
      expect(cover, findsOneWidget);
      final width = tester.getSize(cover).width;
      expect(width, inInclusiveRange(56, 64));
    }
    final reading = coverOrder(tester, ['b0', 'b2', 'b4', 'b6', 'b8', 'b10']);
    final rows = reading.map((id) => tester.getTopLeft(find.byKey(ValueKey('archive-cover-$id'))).dy).toSet();
    expect(rows.length, greaterThan(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('정렬: 최근 읽은 순(마지막 대화 → 등록일)과 제목 순이 책장 표지 순서에 적용된다', (tester) async {
    // 읽는 중: b0(다, 가장 먼저 등록), b2(가), b4(나, 가장 늦게 등록). b0은 어제 이야기했다
    await open(tester, books: 5, titles: {0: '다', 2: '가', 4: '나'}, talks: {'b0': DateTime(2026, 12, 1)});
    expect(coverOrder(tester, ['b0', 'b2', 'b4']), ['b0', 'b4', 'b2']);
    await tester.tap(find.byKey(const ValueKey('archive-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('제목 순').last);
    await tester.pumpAndSettle();
    expect(coverOrder(tester, ['b0', 'b2', 'b4']), ['b2', 'b4', 'b0']);
    // 검색도 책장에 적용된다
    await tester.tap(find.byTooltip('기록 검색'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('archive-search')), '가');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('archive-cover-b2')), findsOneWidget);
    expect(find.byKey(const ValueKey('archive-cover-b0')), findsNothing);
  });

  testWidgets('저장하고 온 책(focusBookId)은 이야기 탭 맨 위에 오고 잠깐 주색 테두리로 강조된다(15d)', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 3; i++) {
      await db.doc('users/u1/books/b$i').set({'title': '책 $i', 'author': '저자 $i', 'status': 'reading',
        'registeredAt': Timestamp.fromMillisecondsSinceEpoch(1000 * i)});
      // 뒤 번호 책일수록 최근에 쓴 이야기라 원래는 b2가 맨 위다
      await db.doc('users/u1/dailyEntries/2026110${i + 1}_b$i').set({'bookId': 'b$i', 'bookTitle': '책 $i',
        'author': '저자 $i', 'status': 'ready', 'oneLine': '한 줄 $i', 'body': '본문 $i', 'date': '2026-11-0${i + 1}',
        'createdAt': Timestamp.fromDate(DateTime(2026, 11, 1 + i)), 'updatedAt': Timestamp.fromDate(DateTime(2026, 11, 1 + i))});
    }
    final docs = (await db.collection('users/u1/books').get()).docs;
    final reviews = (await db.collection('users/u1/dailyEntries').get()).docs;
    Future<void> show(String? focus) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ArchiveDashboard(key: ValueKey('a-$focus'), uid: 'u1',
        books: docs, reviews: reviews, onOpenBook: (_) {}, auth: _FakeAuth(_FakeUser('u1')),
        initialStories: true, focusBookId: focus, bookCards: db.collection('users/u1/bookCards').snapshots()))));
      await tester.pump();
    }
    double top(String id) => tester.getTopLeft(find.byKey(ValueKey('archive-story-card-book:$id'))).dy;
    BorderSide side(String id) => ((tester.widget<Material>(find.byKey(ValueKey('archive-story-card-book:$id'))).shape!
      as RoundedRectangleBorder).side);

    await show(null);
    expect(top('b2'), lessThan(top('b0')));
    expect(side('b0').width, isNot(2));

    await show('b0');
    expect(top('b0'), lessThan(top('b2'))); // 맨 위로
    expect(side('b0').color, AppColors.primary);
    expect(side('b0').width, 2);
    expect(side('b2').width, isNot(2));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(side('b0').width, isNot(2)); // 강조는 잠깐
    expect(top('b0'), lessThan(top('b2'))); // 순서는 그대로
  });

  testWidgets('책 12권: 바깥 스크롤 하나로 마지막 책까지 닿고, 안쪽 스크롤이 없다(책장·이야기)', (tester) async {
    await open(tester, books: 12);
    expect(find.byType(Scrollable), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('archive-cover-b11')), 300,
      scrollable: find.byType(Scrollable));
    expect(find.byKey(const ValueKey('archive-cover-b11')).hitTestable(), findsOneWidget);
    // 탭 줄은 위에 붙어 있다
    expect(find.byKey(const ValueKey('archive-tab-1')).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('archive-tab-1')));
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
