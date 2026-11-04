import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import '../lib/kakao_book_api.dart';
import '../lib/recipe_shelf_batch.dart';

RecipeShelfBook book(String id) => RecipeShelfBook(book: ShelfBook(id: id,
  title: '책 $id', author: '저자 $id', cover: '', publisher: ''), ingredients: const ['힐링']);

void main() {
  test('a receipt appears only after successful registration completes', () async {
    final batch = RecipeShelfBatch(), entry = book('one');
    final commit = Completer<bool>();
    final save = batch.save([entry], register: (_) => commit.future, isCurrent: () => true);
    expect(batch.books, isEmpty);
    await expectLater(batch.save([entry], register: (_) async => true, isCurrent: () => true), throwsStateError);
    commit.complete(true);
    final result = await save;
    expect(result.failures, isEmpty);
    expect(batch.addedCount, 1);
    expect(batch.books.single.book.id, 'one');
    expect(batch.books.single.ingredients, ['힐링']);
  });

  test('one or three distinct chosen books yield the real count without duplicate writes', () async {
    final batch = RecipeShelfBatch();
    final calls = <String>[];
    final first = book('one'), second = book('two'), third = book('three');
    await batch.save([first, second, first, third], register: (value) async {
      calls.add(value.id); return true;
    }, isCurrent: () => true);
    expect(calls, ['one', 'two', 'three']);
    expect(batch.addedCount, 3);
    await batch.save([first, second, third], register: (value) async {
      calls.add(value.id); return true;
    }, isCurrent: () => true);
    expect(calls.length, 3);
    expect(batch.addedCount, 3);
  });

  test('partial failure retries only failed items and does not call existing books NEW', () async {
    final batch = RecipeShelfBatch();
    final calls = <String>[];
    final entries = [book('one'), book('two'), book('existing')];
    var failing = true;
    Future<bool> register(ShelfBook value) async {
      calls.add(value.id);
      if (value.id == 'two' && failing) throw StateError('temporary failure');
      return value.id != 'existing';
    }
    final result = await batch.save(entries, register: register, isCurrent: () => true);
    expect(result.failures.keys, [entries[1].book.documentId]);
    expect(batch.addedCount, 1);
    expect(batch.books.where((item) => !item.addedNow).single.book.id, 'existing');
    failing = false;
    final retry = await batch.save(entries, register: register, isCurrent: () => true);
    expect(retry.failures, isEmpty);
    expect(calls, ['one', 'two', 'existing', 'two']);
    expect(batch.addedCount, 2);
    expect(batch.books.length, 3);
  });

  test('failure or changed ownership cannot create a success receipt', () async {
    final batch = RecipeShelfBatch();
    final failed = await batch.save([book('one')], register: (_) async => throw StateError('offline'),
      isCurrent: () => true);
    expect(failed.failures.length, 1);
    expect(batch.books, isEmpty);
    var current = true, calls = 0;
    final cancelled = await batch.save([book('one'), book('two')], register: (_) async {
      calls++; current = false; return true;
    }, isCurrent: () => current);
    expect(cancelled.cancelled, isTrue);
    expect(calls, 1);
    expect(batch.books, isEmpty);
  });

  test('a new recipe starts a new completion count', () async {
    final batch = RecipeShelfBatch();
    await batch.save([book('one')], register: (_) async => true, isCurrent: () => true);
    batch.reset();
    expect(batch.books, isEmpty);
    await batch.save([book('two')], register: (_) async => false, isCurrent: () => true);
    expect(batch.addedCount, 0);
    expect(batch.books.single.addedNow, isFalse);
  });
}
