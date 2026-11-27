import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/archive/archive_records.dart';
import 'package:gaegul_bookshop/features/archive/archive_book_style.dart';

void main() {
  ArchiveDocument book(String id, String title, String reviewId,
      {String author = '저자', String status = 'reading'}) => ArchiveDocument(id, {
    'title': title, 'author': author, 'reviewId': reviewId, 'status': status,
  });
  ArchiveDocument story(String id, String title, int created, int updated,
      {String author = '저자', String status = 'completed'}) => ArchiveDocument(id, {
    'bookTitle': title, 'author': author, 'title': '$id 제목', 'body': '$id 본문',
    'status': status, 'createdAt': DateTime.utc(2026, 10, created),
    'updatedAt': DateTime.utc(2026, 10, updated),
  });

  test('new conversations attach to one book and old story edits preserve card order', () {
    final groups = groupArchiveStories(books: [book('book', '어린 왕자', 'first')], reviews: [
      story('second', '어린 왕자', 20, 20), story('first', '어린 왕자', 10, 28),
    ]);
    expect(groups.length, 1);
    expect(groups.single.stories.map((s) => s.id), ['first', 'second']);
    expect(groups.single.representative.id, 'first');
    expect(groups.single.readingBook, isTrue);
  });
  test('the original review ID disambiguates books with the same title and author', () {
    final groups = groupArchiveStories(books: [book('one', '같은 제목', 'first'), book('two', '같은 제목', 'second')],
      reviews: [story('first', '같은 제목', 1, 1), story('second', '같은 제목', 2, 2),
        story('unknown', '같은 제목', 3, 3)]);
    expect(groups.length, 3);
    expect(groups.singleWhere((g) => g.stories.single.id == 'first').book!.id, 'one');
    expect(groups.singleWhere((g) => g.stories.single.id == 'second').book!.id, 'two');
    expect(groups.singleWhere((g) => g.stories.single.id == 'unknown').book, isNull);
  });
  test('book deletion keeps the story visible; free chats cannot attach to an identically named book', () {
    final groups = groupArchiveStories(books: [book('real', '개굴이와 자유 대화', 'book_story')],
      reviews: [story('free_chat', '개굴이와 자유 대화', 1, 1), story('orphan', '삭제한 책', 2, 2)]);
    expect(groups.length, 2);
    expect(groups.every((g) => g.book == null), isTrue);
    expect(groups.singleWhere((g) => g.freeConversation).readingBook, isFalse);
  });
  test('completed books prefer a saved story even if a draft was edited more recently', () {
    final groups = groupArchiveStories(books: [book('book', '책', 'saved', status: 'completed')], reviews: [
      story('saved', '책', 1, 2), story('draft', '책', 3, 28, status: 'draft'),
    ]);
    expect(groups.single.completedBook, isTrue);
    expect(groups.single.representative.id, 'saved');
  });
  test('stored registration ID controls color regardless of later title/status changes', () {
    final first = archiveBookColorIndex(bookId: 'original-book', reviewId: 'random_registration_A1b2C3');
    final reloaded = archiveBookColorIndex(bookId: 'original-book', reviewId: 'random_registration_A1b2C3');
    expect(first, reloaded);
    expect(archiveBookColorIndex(bookId: 'legacy-id', reviewId: ''),
      archiveBookColorIndex(bookId: 'legacy-id'));
    final colors = {for (var i = 0; i < 100; i++) archiveBookColorIndex(
      bookId: 'same-isbn', reviewId: 'different_registration_$i')};
    expect(colors.length, greaterThan(1));
    expect(colors.every((index) => index >= 0 && index < archiveBookColors.length), isTrue);
  });
  test('saved highlight offsets use the original untrimmed body and invalid ranges are skipped', () {
    const record = ArchiveDocument('review', {'body': '  기억할 문장  ',
      'highlights': [{'start': -1, 'end': 2}, {'start': 2, 'end': 8}]});
    expect(archiveHighlight(record), '기억할 문장');
  });
}
