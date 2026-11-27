/// A saved status alone is not an acknowledgement of the current request.
/// Retries keep their request ID, revision and original creation timestamp.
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
