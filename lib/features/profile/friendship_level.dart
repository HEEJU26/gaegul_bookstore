/// 작성: 기존 개발팀
/// 클래스: FriendshipLevel
/// 목적: 개굴이와의 친밀도 단계. 다 읽은 책 수로 계산하며 따로 저장하는
///       레벨 문서는 없다.
/// 근거: 기획 — 최종기획서 3장 "친밀도 5단계: 완독 수 기준(0·5·15·30·50권)"
class FriendshipLevel {
  /// 작성: 기존 개발팀
  /// 함수: FriendshipLevel._
  /// 목적: 단계 값을 만든다. 밖에서는 `fromCount`로만 만든다.
  /// 인자: count — 다 읽은 책 수(0 이상)
  ///       level — 단계(1~5)
  const FriendshipLevel._(this.count, this.level);

  /// 작성: 기존 개발팀
  /// 변수: thresholds
  /// 목적: 단계마다 필요한 다 읽은 책 수(1단계부터).
  /// 근거: 기획 — 최종기획서 3장 "0·5·15·30·50권"
  static const thresholds = [0, 5, 15, 30, 50];

  /// 작성: 기존 개발팀
  /// 변수: names
  /// 목적: 단계 이름(1단계부터).
  static const names = ['첫 만남', '알아가는 사이', '친한 사이', '절친', '베프'];

  /// 작성: 기존 개발팀
  /// 함수: FriendshipLevel.fromCount
  /// 목적: 다 읽은 책 수로 단계를 계산한다. 음수는 0으로 본다.
  /// 인자: value — 다 읽은 책 수
  /// 반환: 친밀도 단계
  /// 식: level = `thresholds` 중 count 이하인 값의 개수
  factory FriendshipLevel.fromCount(int value) {
    final count = value < 0 ? 0 : value;
    return FriendshipLevel._(count, thresholds.where((n) => count >= n).length);
  }
  final int count, level;

  /// 작성: 기존 개발팀
  /// 함수: label
  /// 목적: 지금 단계 이름을 돌려준다.
  String get label => names[level - 1];

  /// 작성: 기존 개발팀
  /// 함수: position
  /// 목적: 단계 막대에서 지금 위치를 0~1로 돌려준다.
  /// 식: position = (level − 1) / 4
  double get position => level <= 1 ? 0 : (level - 1) / 4;

  /// 작성: 기존 개발팀
  /// 함수: nextThreshold
  /// 목적: 다음 단계에 필요한 책 수를 돌려준다. 마지막 단계면 null.
  int? get nextThreshold => level == 5 ? null : thresholds[level];

  /// 작성: 기존 개발팀
  /// 함수: nextLabel
  /// 목적: 다음 단계 이름을 돌려준다. 마지막 단계면 null.
  String? get nextLabel => level == 5 ? null : names[level];

  /// 작성: 기존 개발팀
  /// 함수: hint
  /// 목적: 다음 단계까지 남은 권수 안내 문구를 만든다. 지금은 부르는 곳이 없다.
  String get hint => level == 5 ? '개굴이와 베프가 되었어요! 앞으로도 함께 읽어요.'
    : '$nextLabel까지 ${nextThreshold! - count}권 남았어요.';
}
