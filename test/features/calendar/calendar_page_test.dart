import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/calendar/calendar_page.dart';
import 'package:gaegulbook/features/library/shelf_repository.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';

/// 작성: 2026-12-01 14:35 · 박건준
/// 클래스: _FakeAuth
/// 목적: 테스트용 Firebase 로그인. 저장소를 만들 때만 쓰고 기능은 부르지 않는다.
class _FakeAuth implements FirebaseAuth {
  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-01 14:35 · 박건준
/// 수정: 2026-12-14 04:20 · 박건준
/// 함수: main
/// 목적: 달력 탭의 날짜별 값(표지·+N·완독일), 기록 있는 날·없는 날, 여러 권인
///       날 시트(15d), 달 이동과 빈 상태를 확인한다.
void main() {
  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: kst
  /// 목적: 한국 시각으로 Timestamp를 만든다.
  /// 인자: y·m·d·h — 한국 날짜·시
  Timestamp kst(int y, int m, int d, [int h = 12]) => Timestamp.fromDate(DateTime.utc(y, m, d, h - 9));

  Map<String, dynamic> entry(String date, String bookId, String title, {String status = 'ready'}) =>
      {'date': date, 'bookId': bookId, 'bookTitle': title, 'status': status, 'oneLine': '$title 한 줄', 'body': '본문'};

  test('날짜별 칸 값: 같은 날 여러 권, 완독일(한국 날짜), 다른 달·만드는 중인 카드는 뺀다', () {
    final days = calendarMonth(DateTime(2026, 12), {
      '20261201_a': entry('2026-12-01', 'a', '채식주의자'),
      '20261201_b': entry('2026-12-01', 'b', '데미안'),
      '20261203_a': entry('2026-12-03', 'a', '채식주의자', status: 'building'),
      '20261130_a': entry('2026-11-30', 'a', '채식주의자'),
    }, {
      'a': {'title': '채식주의자', 'cover': ''},
      // 한국 시각 4일 01시(UTC로는 3일)
      'b': {'title': '데미안', 'completedAt': kst(2026, 12, 4, 1)},
    });
    expect(days.keys.toSet(), {'2026-12-01', '2026-12-04'});
    expect(days['2026-12-01']!.entries.map((e) => e.bookTitle), ['채식주의자', '데미안']);
    expect(days['2026-12-04']!.completed, ['데미안']);
    expect(days['2026-12-04']!.entries, isEmpty);
  });

  group('달력 화면', () {
    late FakeFirebaseFirestore db;
    // 몇 번째 이야기를 셀 때 부른 값(책 id/날짜)
    late List<String> counted;
    // [+ 책 추가하기]를 누른 횟수
    late int added;
    Widget page() => MaterialApp(home: CalendarPage(uid: 'u1', today: DateTime(2026, 12, 1),
        entries: DailyEntryRepository(firestore: db, auth: _FakeAuth()),
        shelf: ShelfRepository(firestore: db, auth: _FakeAuth()),
        storyCount: (bookId, date) async { counted.add('$bookId/$date'); return bookId == 'a' ? 2 : 1; },
        onAddBook: () => added++));

    setUp(() async {
      counted = [];
      added = 0;
      db = FakeFirebaseFirestore();
      final user = db.collection('users').doc('u1');
      await user.collection('books').doc('a').set({'title': '채식주의자', 'author': '한강', 'status': 'reading'});
      await user.collection('books').doc('b').set({'title': '데미안', 'status': 'completed', 'completedAt': kst(2026, 12, 3)});
      await user.collection('dailyEntries').doc('20261201_a').set(entry('2026-12-01', 'a', '채식주의자'));
      await user.collection('dailyEntries').doc('20261201_b').set(entry('2026-12-01', 'b', '데미안'));
      await user.collection('dailyEntries').doc('20261203_b').set(entry('2026-12-03', 'b', '데미안'));
    });

    testWidgets('기록한 날은 첫 표지와 +N, 완독일은 표시, 기록 없는 날은 누를 수 없다', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('2026년 12월'), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-cover-2026-12-01')), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-done-2026-12-03')), findsOneWidget);
      expect(find.text('아직 쌓인 기록이 없어요'), findsNothing);
      // 기록 없는 날은 눌러도 아무 화면도 열지 않는다
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-02')));
      await tester.pumpAndSettle();
      expect(find.text('12월 2일의 이야기'), findsNothing);
    });

    testWidgets('여러 권인 날은 시트(제목·줄 수·이야기 N·한 줄)를 열고, 줄을 누르면 그 책 카드를 바로 보여 준다', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-01')));
      await tester.pumpAndSettle();
      // 바로 카드 화면으로 가지 않고 시트를 연다
      expect(find.text('12월 1일의 이야기'), findsNothing);
      expect(find.text('12월 1일 (화) · 읽은 책 2권'), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-sheet-row-20261201_a')), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-sheet-row-20261201_b')), findsOneWidget);
      expect(find.byType(InkWell).evaluate().where((e) =>
          (e.widget.key as ValueKey?)?.value.toString().startsWith('calendar-sheet-row-') ?? false).length, 2);
      expect(find.text('이야기 2'), findsOneWidget);
      expect(find.text('이야기 1'), findsOneWidget);
      expect(find.text('채식주의자 한 줄'), findsOneWidget);
      expect(find.text('한강'), findsOneWidget);
      expect(find.text('+ 책 추가하기'), findsOneWidget);
      // 두 번째 줄을 누르면 시트를 닫고 그 책의 그날 카드만 보여 준다
      await tester.tap(find.byKey(const ValueKey('calendar-sheet-row-20261201_b')));
      await tester.pumpAndSettle();
      expect(find.text('12월 1일 (화) · 읽은 책 2권'), findsNothing);
      expect(find.text('독서 일지'), findsOneWidget);
      expect(find.text('12월 1일의 이야기'), findsOneWidget);
      expect(find.text('첫 번째 이야기'), findsOneWidget);
      expect(find.text('데미안 한 줄'), findsOneWidget);
      expect(find.text('본문'), findsOneWidget);
      expect(find.text('채식주의자 한 줄'), findsNothing);
      expect(find.byKey(const ValueKey('calendar-dot-0')), findsNothing);
      expect(counted, contains('b/2026-12-01'));
    });

    testWidgets('시트의 [+ 책 추가하기]는 시트를 닫고 책 등록 화면을 연다', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-01')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-sheet-add')));
      await tester.pumpAndSettle();
      expect(added, 1);
      expect(find.text('12월 1일 (화) · 읽은 책 2권'), findsNothing);
      expect(find.text('12월 1일의 이야기'), findsNothing);
    });

    test('시트 제목 날짜는 요일 한 글자를 붙인다', () {
      expect(calendarDayLabel('2026-12-02'), '12월 2일 (수)');
      expect(calendarDayLabel('2026-12-06'), '12월 6일 (일)');
    });

    testWidgets('한 권인 날은 시트 없이 책 머리말·카드를 바로 보여 주고, 완독을 알린다', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-03')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-sheet-title')), findsNothing);
      expect(find.text('12월 3일의 이야기'), findsOneWidget);
      expect(find.text('데미안 한 줄'), findsOneWidget);
      expect(find.text('본문'), findsOneWidget);
      expect(find.text('눌러서 나의 이야기 보기 ›'), findsNothing);
      expect(find.text('이날 「데미안」을 다 읽었어요'), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-dot-0')), findsNothing);
    });

    testWidgets('다음 달로 옮기면 그 달 기록만 보이고, 없으면 빈 상태 안내를 보여 준다', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendar-next')));
      await tester.pumpAndSettle();
      expect(find.text('2027년 1월'), findsOneWidget);
      expect(find.text('+1'), findsNothing);
      expect(find.text('아직 쌓인 기록이 없어요'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('calendar-prev')));
      await tester.pumpAndSettle();
      expect(find.text('+1'), findsOneWidget);
    });
  });
}
