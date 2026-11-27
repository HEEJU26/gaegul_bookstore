/// 작성: 기존 개발팀
/// 클래스: ReviewVersion
/// 목적: 화면이 읽은 이야기 문서의 버전(`revision`, `createdAt`). 삭제 뒤 같은
///       id로 새 기록을 만들어도 예전 요청이 새 기록을 덮어쓰지 않게 한다.
class ReviewVersion {
  /// 작성: 기존 개발팀
  /// 함수: ReviewVersion
  /// 목적: 버전 값을 만든다.
  /// 인자: revision — 고칠 때마다 1씩 느는 번호(1부터)
  ///       createdAt — 문서 생성 시각(Firestore 값 그대로)
  const ReviewVersion({required this.revision, required this.createdAt});
  final int revision;
  final Object createdAt;

  /// 작성: 기존 개발팀
  /// 함수: ReviewVersion.fromMap
  /// 목적: 이야기 문서에서 버전을 읽는다.
  /// 인자: data — 이야기 문서 필드
  /// 반환: 버전. `revision`이 1 이상의 정수가 아니거나 `createdAt`이 없으면
  ///       `StateError`
  factory ReviewVersion.fromMap(Map<String, dynamic> data) {
    final revision = data['revision'];
    final createdAt = data['createdAt'];
    if (revision is! int || revision < 1 || createdAt == null) {
      throw StateError('기록 정보를 확인하지 못했어요. 목록에서 다시 열어 주세요.');
    }
    return ReviewVersion(revision: revision, createdAt: createdAt);
  }

  /// 작성: 기존 개발팀
  /// 함수: requireSameCreation
  /// 목적: 지금 문서가 같은 생성 시각의 같은 기록인지 확인한다.
  /// 인자: current — 지금 문서 필드. 지워졌으면 null
  /// 반환: 없음. 지워졌거나 새로 만들어졌으면 `StateError`
  void requireSameCreation(Map<String, dynamic>? current) {
    if (current == null) throw StateError('이미 삭제된 기록이에요. 목록으로 돌아가 주세요.');
    if (current['createdAt'] != createdAt) {
      throw StateError('이 기록이 새로 만들어졌어요. 목록에서 다시 열어 주세요.');
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: requireUnchanged
  /// 목적: 같은 기록이고 그 사이 아무도 고치지 않았는지(`revision` 같음)
  ///       확인한다.
  /// 인자: current — 지금 문서 필드
  /// 반환: 없음. 다르면 `StateError`
  void requireUnchanged(Map<String, dynamic>? current) {
    requireSameCreation(current);
    if (current!['revision'] != revision) {
      throw StateError('다른 화면에서 기록이 변경됐어요. 저장된 기록을 다시 불러와 확인해 주세요.');
    }
  }
}
