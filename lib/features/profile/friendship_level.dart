/// 마이페이지의 완독한 책 수로 계산합니다. 별도 레벨 문서를 쓰지 않습니다.
class FriendshipLevel {
  const FriendshipLevel._(this.count, this.level);
  static const thresholds = [0, 5, 15, 30, 50];
  static const names = ['첫 만남', '알아가는 사이', '친한 사이', '절친', '베프'];
  factory FriendshipLevel.fromCount(int value) {
    final count = value < 0 ? 0 : value;
    return FriendshipLevel._(count, thresholds.where((n) => count >= n).length);
  }
  final int count, level;
  String get label => names[level - 1];
  double get position => level <= 1 ? 0 : (level - 1) / 4;
  int? get nextThreshold => level == 5 ? null : thresholds[level];
  String? get nextLabel => level == 5 ? null : names[level];
  String get hint => level == 5 ? '개굴이와 베프가 되었어요! 앞으로도 함께 읽어요.'
    : '$nextLabel까지 ${nextThreshold! - count}권 남았어요.';
}
