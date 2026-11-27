import 'package:flutter/foundation.dart';

/// 작성: 기존 개발팀
/// 클래스: BookmarkCompletion
/// 목적: 이야기를 처음 책갈피로 저장(완성)했다는 축하 이벤트 하나.
class BookmarkCompletion {
  /// 작성: 기존 개발팀
  /// 함수: BookmarkCompletion
  /// 목적: 축하 이벤트를 만든다.
  /// 인자: uid — 저장한 사용자 id
  ///       reviewId — 저장한 이야기(`reviews` 문서) id
  ///       createdAt — 이야기 문서의 `createdAt` 값. 같은 기록인지 가릴 때 쓴다
  ///       title — 이야기 제목
  ///       coverUrl — 책 표지 주소. 없으면 빈 문자열
  const BookmarkCompletion({required this.uid, required this.reviewId,
    required this.createdAt, required this.title, this.coverUrl = ''});
  final String uid, reviewId, title, coverUrl;
  final Object createdAt;
  /// 작성: 기존 개발팀
  /// 함수: sameRecord
  /// 목적: 두 이벤트가 같은 이야기의 같은 저장인지 판단한다.
  /// 인자: other — 비교할 이벤트
  /// 반환: 사용자·이야기 id·`createdAt`이 모두 같으면 true
  bool sameRecord(BookmarkCompletion other) => uid == other.uid &&
    reviewId == other.reviewId && createdAt == other.createdAt;
}

/// 작성: 기존 개발팀
/// 클래스: BookmarkCompletionQueue
/// 목적: 한 로그인 세션 안에서 저장 성공 축하 이벤트만 모아 둔다.
///       다시 로그인하거나 앱을 다시 켜면 비워서, 예전 완독 책을 다시
///       축하하지 않는다.
///       지금은 `ReviewWorkspace`가 넣기만 하고 꺼내 쓰는 화면이 없다(꺼내
///       보여 주던 예전 홈은 01단계에서 삭제).
class BookmarkCompletionQueue extends ChangeNotifier {
  /// 아직 보여 주지 않은 이벤트
  final List<BookmarkCompletion> _pending = [];
  /// 한 번이라도 받은 이벤트. 같은 저장을 두 번 넣지 않게 막는다
  final List<BookmarkCompletion> _seen = [];
  /// 작성: 기존 개발팀
  /// 함수: forUser
  /// 목적: 한 사용자의 대기 중인 이벤트를 돌려준다. 지금은 부르는 곳이 없다.
  /// 인자: uid — 사용자 id
  /// 반환: 바꿀 수 없는 이벤트 목록
  List<BookmarkCompletion> forUser(String uid) =>
    _pending.where((item) => item.uid == uid).toList(growable: false);

  /// 작성: 기존 개발팀
  /// 함수: add
  /// 목적: 새 축하 이벤트를 넣는다. 이미 받은 저장이면 무시한다.
  /// 인자: event — 넣을 이벤트
  /// 반환: 없음. 넣으면 듣는 쪽에 알린다
  void add(BookmarkCompletion event) {
    if (_seen.any((item) => item.sameRecord(event))) return;
    _seen.add(event);
    _pending.add(event);
    notifyListeners();
  }
  /// 작성: 기존 개발팀
  /// 함수: consume
  /// 목적: 보여 준 이벤트를 대기 목록에서 뺀다. 지금은 부르는 곳이 없다.
  /// 인자: event — 뺄 이벤트
  void consume(BookmarkCompletion event) {
    _pending.removeWhere((item) => item.sameRecord(event));
    notifyListeners();
  }
  /// 작성: 기존 개발팀
  /// 함수: removeReview
  /// 목적: 이야기를 지웠을 때 그 이야기의 대기 이벤트를 뺀다.
  /// 인자: uid — 사용자 id
  ///       reviewId — 지운 이야기 id
  void removeReview(String uid, String reviewId) {
    _pending.removeWhere((item) => item.uid == uid && item.reviewId == reviewId);
    notifyListeners();
  }
  /// 작성: 기존 개발팀
  /// 함수: clear
  /// 목적: 로그인 계정이 바뀔 때 대기·기록 목록을 모두 비운다.
  void clear() {
    _pending.clear();
    _seen.clear();
    notifyListeners();
  }
}

/// 작성: 기존 개발팀
/// 함수: isFirstBookmarkSave
/// 목적: 저장 요청 결과가 "처음으로 이야기를 완성한 저장"인지 판단한다.
///       수정 저장·초안·실패·다른 요청의 결과에는 축하 이벤트를 만들지 않는다.
/// 인자: before — 저장 전 이야기 문서
///       after — 저장 후 이야기 문서
///       request — 보낸 요청(`action`, `status`, `requestId`,
///       `expectedCreatedAt`)
/// 반환: 미완성 → 완성으로 바뀌었고, 같은 문서(`createdAt` 일치)이며,
///       마지막 요청이 이 요청이면 true
bool isFirstBookmarkSave({required Map<String, dynamic> before,
  required Map<String, dynamic> after, required Map<String, dynamic> request}) =>
    request['action'] == 'save' && request['status'] == 'completed' &&
    before['status'] != 'completed' && after['status'] == 'completed' &&
    before['createdAt'] != null && before['createdAt'] == after['createdAt'] &&
    request['expectedCreatedAt'] == after['createdAt'] &&
    request['requestId'] == after['lastRequestId'];
