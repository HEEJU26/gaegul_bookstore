import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/core/data/reading_history.dart';

/// 작성: 2026-11-27 15:09 · 박건준
/// 함수: main
/// 목적: `ReadingHistory`의 이야기·서재 연결과 추천 근거를 확인한다. 01단계에서
///       지운 `recipe_flow_data_test`의 케이스 하나를 옮겨 왔다.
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

  test('책 없는 대화 이야기는 저장한 이야기로 세지만 읽은 책 추천 근거가 되지 않는다', () {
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
