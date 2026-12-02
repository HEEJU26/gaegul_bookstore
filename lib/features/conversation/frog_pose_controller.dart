import 'dart:math';

/// 작성: 기존 개발팀
/// 클래스: FrogAppearance
/// 목적: 개굴이 답 하나의 모습(그림·강조색 번호). 한 번 정하면 키보드·다시
///       시도·화면 다시 그리기와 상관없이 유지된다.
class FrogAppearance {
  /// 작성: 기존 개발팀
  /// 함수: FrogAppearance
  /// 목적: 모습 값을 만든다.
  /// 인자: asset — 개굴이 그림 경로
  ///       accent — 강조색 번호(0~3)
  const FrogAppearance({required this.asset, required this.accent});
  final String asset;
  final int accent;
}

/// 작성: 기존 개발팀
/// 클래스: FrogPoseController
/// 목적: 개굴이 답마다 그림을 무작위로 고른다. 직전 답과 같은 그림·강조색은
///       피하고, 같은 답은 늘 같은 모습을 돌려준다.
class FrogPoseController {
  /// 작성: 기존 개발팀
  /// 함수: FrogPoseController
  /// 목적: 고르개를 만든다.
  /// 인자: random — 난수 생성기. 테스트에서 바꿔 넣을 때만 넘긴다
  FrogPoseController({Random? random}) : _random = random ?? Random();
  final Random _random;

  /// 답 id별로 이미 정한 모습
  final Map<String, FrogAppearance> _seen = {};

  /// 고를 수 있는 그림. 앱에 실제로 든 그림으로 `useAvailableAssets`가 바꾼다
  List<String> _assets = const ['assets/images/frog_reading.png'];

  /// 직전에 정한 모습
  FrogAppearance? _last;

  /// 작성: 기존 개발팀
  /// 변수: candidateAssets
  /// 목적: 고를 후보 그림 목록. 이 중 실제 앱에 들어 있는 그림만 쓴다.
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

  /// 작성: 기존 개발팀
  /// 함수: existingForReply
  /// 목적: 이미 정한 답의 모습을 돌려준다.
  /// 인자: id — 답 id
  /// 반환: 모습. 아직 정하지 않았으면 null
  FrogAppearance? existingForReply(String id) => _seen[id];

  /// 작성: 기존 개발팀
  /// 함수: useAvailableAssets
  /// 목적: 앱에 든 그림 목록으로 고를 그림을 정한다. 번호 붙은
  ///       `frog_chat_NN.png`가 있으면 그것만 쓰고, 하나도 없으면
  ///       `frog_reading.png`를 쓴다.
  /// 인자: available — 앱에 든 에셋 경로
  void useAvailableAssets(Iterable<String> available) {
    final present = available.toSet();
    final found = candidateAssets.where(present.contains).toList();
    final numbered = found.where((path) => path.contains('/frog_chat_')).toList();
    _assets = numbered.isNotEmpty ? numbered
      : found.isEmpty ? const ['assets/images/frog_reading.png'] : found;
  }

  /// 작성: 기존 개발팀
  /// 함수: forReply
  /// 목적: 답 하나의 모습을 정한다. 이미 정했으면 그대로 돌려준다.
  /// 인자: id — 답 id
  /// 반환: 모습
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
