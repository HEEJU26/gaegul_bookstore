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

/// 앱 실행 중 사용자별로 마지막 친밀도 카드 위치를 기억합니다.
/// 홈에서 처음 본 수를 기준으로 두어, 작성 후 마이페이지에 와도 걸어갑니다.
class FriendshipVisitMemory {
  FriendshipVisitMemory._();
  static final Map<String, int> _cardCounts = {};
  static void seed(String uid, int count) { _cardCounts.putIfAbsent(uid, () => count); }
  static int previousAndRemember(String uid, int count) {
    final previous = _cardCounts[uid] ?? count;
    _cardCounts[uid] = count;
    return previous;
  }
}
