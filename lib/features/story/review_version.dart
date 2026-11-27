/// 삭제 후 같은 ID로 새 기록을 만들더라도 예전 요청이 덮어쓰지 않도록 합니다.
class ReviewVersion {
  const ReviewVersion({required this.revision, required this.createdAt});
  final int revision;
  final Object createdAt;

  factory ReviewVersion.fromMap(Map<String, dynamic> data) {
    final revision = data['revision'];
    final createdAt = data['createdAt'];
    if (revision is! int || revision < 1 || createdAt == null) {
      throw StateError('기록 정보를 확인하지 못했어요. 목록에서 다시 열어 주세요.');
    }
    return ReviewVersion(revision: revision, createdAt: createdAt);
  }

  void requireSameCreation(Map<String, dynamic>? current) {
    if (current == null) throw StateError('이미 삭제된 기록이에요. 목록으로 돌아가 주세요.');
    if (current['createdAt'] != createdAt) {
      throw StateError('이 기록이 새로 만들어졌어요. 목록에서 다시 열어 주세요.');
    }
  }

  void requireUnchanged(Map<String, dynamic>? current) {
    requireSameCreation(current);
    if (current!['revision'] != revision) {
      throw StateError('다른 화면에서 기록이 변경됐어요. 저장된 기록을 다시 불러와 확인해 주세요.');
    }
  }
}
