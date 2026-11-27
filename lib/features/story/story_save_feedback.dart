/// 작성: 기존 개발팀
/// 함수: storyBookmarkAcknowledged
/// 목적: 서버에 저장된 문서가 이번 "책갈피로 저장" 요청의 결과인지 확인한다.
///       저장 상태만으로는 이번 요청의 결과라고 볼 수 없다. 다시 시도한 요청도
///       처음의 요청 id·버전·생성 시각을 그대로 쓴다.
/// 인자: request — 보낸 요청
///       stored — 저장 뒤 다시 읽은 문서
/// 반환: 완성 저장 요청이고, 마지막 요청 id가 같고, `revision`이 하나 늘었고,
///       생성 시각이 같으면 true
bool storyBookmarkAcknowledged(Map<String, dynamic>? request,
    Map<String, dynamic>? stored) {
  if (request == null || stored == null) return false;
  final id = request['requestId'], revision = request['revision'];
  return request['action'] == 'save' && request['status'] == 'completed' &&
    stored['status'] == 'completed' && id is String && id.isNotEmpty &&
    stored['lastRequestId'] == id && revision is int && revision >= 1 &&
    stored['revision'] is int && stored['revision'] == revision + 1 &&
    request['expectedCreatedAt'] != null &&
    stored['createdAt'] == request['expectedCreatedAt'];
}
