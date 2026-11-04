import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/kakao_book_api.dart';
import '../lib/library_navigation.dart';
import '../lib/recipe_shelf_batch.dart';
import '../lib/recipe_shelf_completion.dart';

RecipeShelfBook entry(String id, {bool added = true}) => RecipeShelfBook(
  book: ShelfBook(id: id, title: '책 $id', author: '저자 $id', cover: '', publisher: ''),
  ingredients: const ['힐링', '감성'], addedNow: added);

void phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size; tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('one book shows tags and completion buttons open the intended destination', (tester) async {
    phone(tester, const Size(360, 800));
    final destinations = <String>[];
    await tester.pumpWidget(MaterialApp(home: LibraryNavigationScope(
      onHome: () => destinations.add('home'), onRecords: () => destinations.add('books'),
      onStories: () => destinations.add('stories'),
      child: Builder(builder: (context) => Scaffold(body: RecipeShelfCompletion(books: [entry('one')],
        onShelf: () => LibraryNavigationScope.maybeOf(context)!.open(LibraryDestination.records),
        onHome: () => LibraryNavigationScope.maybeOf(context)!.open(LibraryDestination.home),
        onCookAgain: () => destinations.add('ingredients')))))));
    await tester.pumpAndSettle();
    expect(find.text('1권을 책장에 담았어!'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.byKey(const ValueKey('recipe-saved-tag-힐링')), findsOneWidget);
    expect(find.byKey(const ValueKey('recipe-completion-chef')), findsOneWidget);
    for (final key in ['recipe-completion-shelf', 'recipe-completion-home', 'recipe-completion-again']) {
      await tester.ensureVisible(find.byKey(ValueKey(key))); await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
    }
    expect(destinations, ['books', 'home', 'ingredients']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('three books use a vertical compact list with three NEW badges', (tester) async {
    phone(tester, const Size(360, 800));
    final books = [entry('one'), entry('two'), entry('three')];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RecipeShelfCompletion(books: books,
      onShelf: () {}, onHome: () {}, onCookAgain: () {}))));
    await tester.pumpAndSettle();
    expect(find.text('3권을 책장에 담았어!'), findsOneWidget);
    expect(find.text('NEW'), findsNWidgets(3));
    expect(find.byKey(const ValueKey('recipe-saved-tag-힐링')), findsNothing);
    final cards = books.map((book) => find.byKey(ValueKey('recipe-saved-book-${book.book.documentId}'))).toList();
    expect(tester.getTopLeft(cards[0]).dy, lessThan(tester.getTopLeft(cards[1]).dy));
    expect(tester.getTopLeft(cards[1]).dy, lessThan(tester.getTopLeft(cards[2]).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('existing books are not shown as newly added', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RecipeShelfCompletion(
      books: [entry('old', added: false)], onShelf: () {}, onHome: () {}, onCookAgain: () {}))));
    await tester.pumpAndSettle();
    expect(find.text('이미 책장에 있는 책이야!'), findsOneWidget);
    expect(find.text('NEW'), findsNothing);
    expect(find.text('책장에 있음'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RecipeShelfCompletion(
      books: [entry('new'), entry('old', added: false)], onShelf: () {}, onHome: () {}, onCookAgain: () {}))));
    await tester.pumpAndSettle();
    expect(find.text('1권을 책장에 담았어!'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('이미 책장에 있던 1권은 그대로 두었어.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long titles and large text remain scrollable on a small screen', (tester) async {
    phone(tester, const Size(320, 430));
    final books = [for (var i = 0; i < 3; i++) RecipeShelfBook(book: ShelfBook(id: '$i',
      title: '아주 긴 책 제목이 여러 줄로 이어지는 경우에도 잘 보이는 책 $i',
      author: '이름이 긴 저자와 공동 저자', cover: '', publisher: ''), addedNow: true)];
    await tester.pumpWidget(MaterialApp(builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)), child: child!),
      home: Scaffold(body: RecipeShelfCompletion(books: books,
        onShelf: () {}, onHome: () {}, onCookAgain: () {}))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('recipe-completion-again')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recipe-completion-again')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
