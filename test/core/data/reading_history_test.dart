import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/data/reading_history.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';

/// 작성: 2026-11-27 15:09 · 박건준
/// 수정: 2026-12-01 02:24 · 박건준
/// 함수: main
/// 목적: `ReadingHistory`의 이야기·서재 연결과 추천 근거를 확인한다.
void main() {
  /// 작성: 기존 개발팀
  /// 함수: book
  /// 목적: 서재 책 문서 필드를 만든다(2026년 10월 기준 날짜).
  /// 인자: id — 책 id(제목으로도 쓴다)
  ///       day — 등록 일
  ///       status — 상태
  ///       updated — 수정 일
  ///       completed — 완독 일. 없으면 null
  Map<String, dynamic> book(String id, int day,
      {String status = 'reading', int updated = 1, int? completed}) => {
    'bookId': id, 'title': id, 'author': '저자', 'cover': '', 'publisher': '',
    'status': status, 'registeredAt': DateTime.utc(2026, 10, day),
    'updatedAt': DateTime.utc(2026, 10, updated),
    'completedAt': completed == null ? null : DateTime.utc(2026, 10, completed),
  };

  test('이야기(하루 카드)는 bookId로 서재 책에 붙고 같은 책은 추천 근거에 한 번만 든다', () {
    final history = ReadingHistory.merge(reviews: [
      HistoryDocument('20261020_book_doc', dailyEntryAsStory({'bookTitle': '어린 왕자', 'author': '저자', 'bookId': 'book_doc',
        'oneLine': '나의 이야기', 'body': '여우가 기억에 남았다.', 'status': 'ready'})),
    ], shelf: [
      HistoryDocument('book_doc', book('어린 왕자', 20, status: 'completed', completed: 25)),
    ]);
    expect(history.saved.single.bookId, '어린 왕자');
    expect(history.seeds.length, 1);
    expect(history.seeds.single.reviewText, contains('여우가 기억에 남았다.'));
  });
}
