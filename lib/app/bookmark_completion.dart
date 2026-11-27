import 'package:flutter/foundation.dart';

class BookmarkCompletion {
  const BookmarkCompletion({required this.uid, required this.reviewId,
    required this.createdAt, required this.title, this.coverUrl = ''});
  final String uid, reviewId, title, coverUrl;
  final Object createdAt;
  bool sameRecord(BookmarkCompletion other) => uid == other.uid &&
    reviewId == other.reviewId && createdAt == other.createdAt;
}

/// 한 로그인 세션 안에서 저장 성공 이벤트만 대기시킵니다.
/// 재로그인/앱 재실행 때 예전 완독 책을 다시 축하하지 않습니다.
class BookmarkCompletionQueue extends ChangeNotifier {
  final List<BookmarkCompletion> _pending = [];
  final List<BookmarkCompletion> _seen = [];
  List<BookmarkCompletion> forUser(String uid) =>
    _pending.where((item) => item.uid == uid).toList(growable: false);

  void add(BookmarkCompletion event) {
    if (_seen.any((item) => item.sameRecord(event))) return;
    _seen.add(event);
    _pending.add(event);
    notifyListeners();
  }
  void consume(BookmarkCompletion event) {
    _pending.removeWhere((item) => item.sameRecord(event));
    notifyListeners();
  }
  void removeReview(String uid, String reviewId) {
    _pending.removeWhere((item) => item.uid == uid && item.reviewId == reviewId);
    notifyListeners();
  }
  void clear() {
    _pending.clear();
    _seen.clear();
    notifyListeners();
  }
}

/// 수정 저장·초안·실패·다른 요청의 결과에는 축하 이벤트를 만들지 않습니다.
bool isFirstBookmarkSave({required Map<String, dynamic> before,
  required Map<String, dynamic> after, required Map<String, dynamic> request}) =>
    request['action'] == 'save' && request['status'] == 'completed' &&
    before['status'] != 'completed' && after['status'] == 'completed' &&
    before['createdAt'] != null && before['createdAt'] == after['createdAt'] &&
    request['expectedCreatedAt'] == after['createdAt'] &&
    request['requestId'] == after['lastRequestId'];
