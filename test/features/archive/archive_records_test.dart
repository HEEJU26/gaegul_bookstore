import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/archive/archive_records.dart';
import 'package:gaegulbook/features/archive/archive_book_style.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 함수: main
/// 목적: 기록 보관소의 책별 이야기 묶음, 책등 색, 미리보기를 확인한다.
void main() {
  /// 작성: 기존 개발팀
  /// 함수: book
  /// 목적: 서재 책 문서를 만든다.
  /// 인자: id — 문서 id
  ///       title — 제목
  ///       reviewId — 처음 이야기 id
  ///       author — 저자
  ///       status — 상태
  ArchiveDocument book(String id, String title, String reviewId,
      {String author = '저자', String status = 'reading'}) => ArchiveDocument(id, {
    'title': title, 'author': author, 'reviewId': reviewId, 'status': status,
  });

  /// 작성: 기존 개발팀
  /// 함수: story
  /// 목적: 이야기 문서를 만든다(2026년 10월 기준 날짜).
  /// 인자: id — 문서 id
  ///       title — 책 제목
  ///       created — 생성 일
  ///       updated — 수정 일
  ///       author — 저자
  ///       status — 상태
  ///       bookId — 이어진 서재 책 문서 id(하루 카드의 `bookId`)
  ArchiveDocument story(String id, String title, int created, int updated,
      {String author = '저자', String status = 'completed', String bookId = ''}) => ArchiveDocument(id, {
    'bookTitle': title, 'author': author, 'title': '$id 제목', 'body': '$id 본문', 'bookId': bookId,
    'status': status, 'createdAt': DateTime.utc(2026, 10, created),
    'updatedAt': DateTime.utc(2026, 10, updated),
  });

  test('새 대화는 책 하나에 붙고 예전 이야기를 고쳐도 카드 순서는 그대로다', () {
    final groups = groupArchiveStories(books: [book('book', '어린 왕자', 'first')], reviews: [
      story('second', '어린 왕자', 20, 20, bookId: 'book'), story('first', '어린 왕자', 10, 28, bookId: 'book'),
    ]);
    expect(groups.length, 1);
    expect(groups.single.stories.map((s) => s.id), ['first', 'second']);
    expect(groups.single.representative.id, 'first');
    expect(groups.single.readingBook, isTrue);
  });
  test('제목과 저자가 같은 책은 하루 카드의 bookId로 구분한다', () {
    final groups = groupArchiveStories(books: [book('one', '같은 제목', 'first'), book('two', '같은 제목', 'second')],
      reviews: [story('first', '같은 제목', 1, 1, bookId: 'one'), story('second', '같은 제목', 2, 2, bookId: 'two'),
        story('unknown', '같은 제목', 3, 3)]);
    expect(groups.length, 3);
    expect(groups.singleWhere((g) => g.stories.single.id == 'first').book!.id, 'one');
    expect(groups.singleWhere((g) => g.stories.single.id == 'second').book!.id, 'two');
    expect(groups.singleWhere((g) => g.stories.single.id == 'unknown').book, isNull);
  });
  test('책을 지워도 그 책의 이야기는 보인다', () {
    final groups = groupArchiveStories(books: [book('real', '다른 책', 'book_story')],
      reviews: [story('orphan', '삭제한 책', 2, 2)]);
    expect(groups.length, 1);
    expect(groups.single.book, isNull);
    expect(groups.single.readingBook, isFalse);
  });
  test('다 읽은 책은 초안을 더 최근에 고쳤어도 저장한 이야기를 대표로 고른다', () {
    final groups = groupArchiveStories(books: [book('book', '책', 'saved', status: 'completed')], reviews: [
      story('saved', '책', 1, 2), story('draft', '책', 3, 28, status: 'draft'),
    ]);
    expect(groups.single.completedBook, isTrue);
    expect(groups.single.representative.id, 'saved');
  });
  test('책등 색은 등록 때 정한 id로 정해져 제목·상태가 바뀌어도 그대로다', () {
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
  test('저장된 형광펜 위치는 공백을 지우지 않은 원래 본문 기준이고 잘못된 구간은 건너뛴다', () {
    const record = ArchiveDocument('review', {'body': '  기억할 문장  ',
      'highlights': [{'start': -1, 'end': 2}, {'start': 2, 'end': 8}]});
    expect(archiveHighlight(record), '기억할 문장');
  });
}
