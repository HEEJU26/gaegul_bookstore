import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/core/data/reading_history.dart';

void main() {
  Map<String, dynamic> book(String id, int day,
      {String status = 'reading', int updated = 1, int? completed}) => {
    'bookId': id, 'title': id, 'author': '저자', 'cover': '', 'publisher': '',
    'status': status, 'registeredAt': DateTime.utc(2026, 10, day),
    'updatedAt': DateTime.utc(2026, 10, updated),
    'completedAt': completed == null ? null : DateTime.utc(2026, 10, completed),
  };

  test('book-free stories count as saved stories without becoming read-book recommendation seeds', () {
    final history = ReadingHistory.merge(reviews: [
      const HistoryDocument('free_story', {'bookTitle': '개굴이와 자유 대화',
        'title': '오늘의 이야기', 'body': '친구와 이야기했다.', 'status': 'completed'}),
    ], shelf: [
      HistoryDocument('real_book', {...book('개굴이와 자유 대화', 27), 'reviewId': 'book_chat'}),
    ]);
    expect(history.saved.length, 1);
    expect(history.saved.single.bookId, isEmpty);
    expect(history.seeds, isEmpty);
  });
}
