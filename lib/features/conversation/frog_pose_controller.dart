import 'dart:math';

/// 한 답변의 모습은 키보드·재시도·화면 재빌드와 관계없이 유지됩니다.
class FrogAppearance {
  const FrogAppearance({required this.asset, required this.accent});
  final String asset;
  final int accent;
}

class FrogPoseController {
  FrogPoseController({Random? random}) : _random = random ?? Random();
  final Random _random;
  final Map<String, FrogAppearance> _seen = {};
  List<String> _assets = const ['assets/images/frog_reading.png'];
  FrogAppearance? _last;

  // 이 목록에 있는 파일 중 실제 앱에 포함된 그림만 무작위로 고릅니다.
  static const candidateAssets = [
    'assets/images/frog_reading.png',
    'assets/images/frog_happy.png',
    'assets/images/frog_thinking.png',
    'assets/images/frog_listening.png',
    'assets/images/frog_surprised.png',
    'assets/images/frog_cheering.png',
    'assets/images/frog_chat_01.png',
    'assets/images/frog_chat_02.png',
    'assets/images/frog_chat_03.png',
    'assets/images/frog_chat_04.png',
    'assets/images/frog_chat_05.png',
    'assets/images/frog_chat_06.png',
    'assets/images/frog_chat_07.png',
    'assets/images/frog_chat_08.png',
    'assets/images/frog_chat_09.png',
  ];

  FrogAppearance? existingForReply(String id) => _seen[id];

  void useAvailableAssets(Iterable<String> available) {
    final present = available.toSet();
    final found = candidateAssets.where(present.contains).toList();
    final numbered = found.where((path) => path.contains('/frog_chat_')).toList();
    _assets = numbered.isNotEmpty ? numbered
      : found.isEmpty ? const ['assets/images/frog_reading.png'] : found;
  }

  FrogAppearance forReply(String id) {
    final existing = _seen[id];
    if (existing != null) return existing;
    final choices = _assets.length > 1
        ? _assets.where((asset) => asset != _last?.asset).toList()
        : _assets;
    final accents = [0, 1, 2, 3].where((n) => n != _last?.accent).toList();
    final next = FrogAppearance(
      asset: choices[_random.nextInt(choices.length)],
      accent: accents[_random.nextInt(accents.length)],
    );
    _seen[id] = next;
    _last = next;
    return next;
  }
}
