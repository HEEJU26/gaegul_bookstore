import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/archive/archive_records.dart';
import 'package:gaegul_bookshop/features/archive/archive_book_style.dart';
import 'package:gaegul_bookshop/features/monthly_story/monthly_story_card.dart';
import 'package:gaegul_bookshop/features/monthly_story/monthly_story_data.dart';
import 'package:gaegul_bookshop/features/monthly_story/monthly_story_page.dart';

MonthlyStoryCollection fixture({int october = 3, bool november = false, bool withCovers = false}) =>
  MonthlyStoryCollection.fromDocuments(books: [
    if (withCovers) for (var i = 0; i < october; i++) ArchiveDocument('book$i', {
      'title': '책 $i', 'author': '저자', 'reviewId': 's$i', 'status': 'reading',
      'cover': 'https://example.org/registered-cover-$i.png',
    }),
  ], reviews: [
    for (var i = 0; i < october; i++) ArchiveDocument('s$i', {
      'bookTitle': '책 $i', 'author': '저자', 'title': '남긴 이야기 $i', 'body': '저장한 본문',
      'status': 'completed', 'createdAt': DateTime(2026, 10, 15 + i),
      'messages': [{'role': 'user', 'content': i == 1 ? '행복은' : i == 0 ? '선택이' : '선택을'}],
    }),
    if (november) ArchiveDocument('november', {
      'bookTitle': '11월 책', 'author': '저자', 'title': '11월의 새 이야기', 'body': '저장한 본문',
      'status': 'completed', 'createdAt': DateTime(2026, 11, 1),
      'messages': [{'role': 'user', 'content': '용기'}],
    }),
  ], now: DateTime(2026, 11, 2));

void phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size; tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
}

Widget screen({MonthlyStoryCollection? collection, double scale = 1,
    Future<void> Function(MonthlyStoryEntry)? onOpen,
    Future<void> Function(MonthlyStorySummary, String?)? onExport}) => MaterialApp(
  builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(
    textScaler: TextScaler.linear(scale)), child: child!),
  home: MonthlyStoryView(collection: collection ?? fixture(), initialMonth: DateTime(2026, 10),
    onClose: () {}, onOpenStory: onOpen ?? (_) async {}, onExport: onExport ?? (_, _) async {}));

void main() {
  testWidgets('monthly banner opens the actual most recent month', (tester) async {
    final collection = fixture();
    DateTime? opened;
    final summary = collection.month(collection.bannerMonth);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MonthlyStoryBanner(
      summary: summary, onTap: () => opened = summary.month))));
    expect(find.text('10월의 이야기가 도착했어'), findsOneWidget);
    expect(find.text('이야기 3장 · 이달의 단어 ‘선택’'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('monthly-story-banner')));
    expect(opened, DateTime(2026, 10));
  });

  testWidgets('selecting a word reveals actual evidence and opens its source story', (tester) async {
    phone(tester, const Size(360, 800));
    final opened = <String>[];
    await tester.pumpWidget(screen(onOpen: (entry) async { opened.add(entry.story.id); }));
    await tester.pumpAndSettle();
    final word = find.byKey(const ValueKey('monthly-word-행복'));
    await tester.ensureVisible(word); await tester.tap(word); await tester.pumpAndSettle();
    expect(find.textContaining('‘행복’이라는 말을 1번'), findsOneWidget);
    final evidence = find.byKey(const ValueKey('monthly-word-evidence'));
    await tester.ensureVisible(evidence); await tester.tap(evidence); await tester.pumpAndSettle();
    expect(find.text('‘행복’ · 1번'), findsOneWidget);
    await tester.tap(find.text('“행복은”')); await tester.pumpAndSettle();
    expect(opened, ['s1']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card collection lists only the selected month and opens the exact selected card', (tester) async {
    phone(tester, const Size(360, 800));
    final opened = <String>[];
    await tester.pumpWidget(screen(collection: fixture(november: true),
      onOpen: (entry) async { opened.add(entry.story.id); }));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('monthly-open-cards')));
    await tester.tap(find.byKey(const ValueKey('monthly-open-cards'))); await tester.pumpAndSettle();
    expect(find.text('10월의 이야기 카드 3장'), findsOneWidget);
    expect(find.byKey(const ValueKey('monthly-story-november')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('monthly-story-s0'))); await tester.pumpAndSettle();
    expect(opened, ['s0']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('month arrows cross an empty month; future navigation and unfinished export stay unavailable', (tester) async {
    phone(tester, const Size(360, 800));
    await tester.pumpWidget(screen(collection: fixture(november: true))); await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('이전 달')); await tester.pumpAndSettle();
    expect(find.text('2026년 9월'), findsOneWidget);
    expect(find.text('9월엔 쉬어 갔어'), findsOneWidget);
    expect(find.byKey(const ValueKey('monthly-export')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('monthly-empty-next'))); await tester.pumpAndSettle();
    expect(find.text('2026년 10월'), findsOneWidget);
    expect(find.byKey(const ValueKey('monthly-export')), findsOneWidget);
    await tester.tap(find.byTooltip('다음 달')); await tester.pumpAndSettle();
    expect(find.text('2026년 11월'), findsOneWidget);
    expect(find.text('11월의 이야기를 모으는 중이야'), findsOneWidget);
    expect(find.byKey(const ValueKey('monthly-export')), findsNothing);
    expect(tester.widget<IconButton>(find.ancestor(of: find.byTooltip('다음 달'),
      matching: find.byType(IconButton))).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new saved card updates the open collecting page without restarting', (tester) async {
    phone(tester, const Size(360, 800));
    var collection = fixture(october: 2);
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(builder: (_, change) {
      update = change;
      return MonthlyStoryView(collection: collection, initialMonth: DateTime(2026, 10),
        onClose: () {}, onOpenStory: (_) async {}, onExport: (_, _) async {});
    })));
    await tester.pumpAndSettle();
    expect(find.byType(MonthlyStoryWaitingCard), findsOneWidget);
    expect(find.byKey(const ValueKey('monthly-export')), findsNothing);
    update(() => collection = fixture()); await tester.pumpAndSettle();
    expect(find.byType(MonthlyStoryCard), findsOneWidget);
    expect(find.byKey(const ValueKey('monthly-export')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('save acknowledgement is awaited, duplicate taps are blocked, and failure permits retry', (tester) async {
    phone(tester, const Size(360, 800));
    final pending = Completer<void>();
    var requests = 0;
    await tester.pumpWidget(screen(onExport: (_, word) {
      requests++;
      expect(word, '선택');
      return requests == 1 ? pending.future : Future<void>.value();
    }));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('monthly-export'));
    await tester.ensureVisible(button); await tester.pumpAndSettle();
    await tester.tap(button); await tester.pump();
    expect(requests, 1);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.text('이달의 이야기를 이미지로 저장했어 📥'), findsNothing);
    pending.completeError(StateError('저장 공간이 부족해'));
    await tester.pumpAndSettle();
    expect(find.text('저장 공간이 부족해'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    await tester.tap(button); await tester.pumpAndSettle();
    expect(requests, 2);
    expect(find.text('이달의 이야기를 이미지로 저장했어 📥'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('tall screens keep the actions near the card instead of pinned to the bottom', (tester) async {
    phone(tester, const Size(412, 1100));
    await tester.pumpWidget(screen()); await tester.pumpAndSettle();
    final card = tester.getRect(find.byKey(const ValueKey('monthly-card-frame')));
    final actions = tester.getRect(find.byKey(const ValueKey('monthly-story-actions')));
    expect(actions.top - card.bottom, inInclusiveRange(20, 36));
    expect(actions.width, closeTo(card.width, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('each book shows the cover stored on its registered book document', (tester) async {
    phone(tester, const Size(360, 800));
    await tester.pumpWidget(screen(collection: fixture(withCovers: true)));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      final cover = tester.widget<ArchiveBookCover>(find.byKey(ValueKey('monthly-cover-book:book$i')));
      expect(cover.url, 'https://example.org/registered-cover-$i.png');
      expect(cover.title, '책 $i');
    }
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 430), const Size(412, 850)]) {
    testWidgets('large text stays scrollable with reachable actions at $size', (tester) async {
      phone(tester, size);
      await tester.pumpWidget(screen(scale: 2)); await tester.pumpAndSettle();
      for (final key in ['monthly-open-cards', 'monthly-export']) {
        final action = find.byKey(ValueKey(key));
        await tester.ensureVisible(action); await tester.pumpAndSettle();
        expect(action.hitTestable(), findsOneWidget);
      }
      final evidence = find.byKey(const ValueKey('monthly-word-evidence'));
      await tester.ensureVisible(evidence); await tester.pumpAndSettle();
      expect(evidence.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
