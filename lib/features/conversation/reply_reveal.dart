import 'dart:async';
import 'package:flutter/material.dart';

/// 작성: 기존 개발팀
/// 클래스: ReplyRevealController
/// 목적: 이미 받은 개굴이 답 전체를 화면에서만 글자 단위로 조금씩 보여 준다.
///       화면 State가 가지므로 키보드·입력창 때문에 다시 그려도 처음부터 다시
///       재생하지 않는다.
class ReplyRevealController extends ChangeNotifier {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 08:46 · 박건준
  /// 함수: ReplyRevealController
  /// 목적: 보여 주기 제어기를 만든다.
  /// 인자: characterDelay — 글자 하나당 시간. 기본 32ms
  ///       maximumDuration — 한 답을 다 보여 주는 최대 시간. 기본 3.5초
  /// 근거: 기획 — 12d "1,500자 설명 답도 전체 3~4초 안". 짧은 답(110자 미만)은
  ///       글자당 32ms 그대로, 긴 답은 3.5초에 맞춰 빨라진다
  ReplyRevealController({this.characterDelay = const Duration(milliseconds: 32),
    this.maximumDuration = const Duration(milliseconds: 3500)});
  final Duration characterDelay, maximumDuration;

  /// 글자를 늘려 가는 반복 시계
  Timer? _timer;

  /// 지금 보여 주는 답 id
  String? _messageId;

  /// 지금 보여 주는 답 전체
  String _text = '';

  /// 글자(한글·이모지 포함 사람이 보는 글자)마다 끝나는 위치
  List<int> _ends = const [];

  /// 지금 보이는 글자 수
  int _visible = 0;

  /// 움직임 줄이기 설정이면 true(바로 전체를 보여 준다)
  bool _reducedMotion = false;

  /// 작성: 기존 개발팀
  /// 함수: isRevealing
  /// 목적: 아직 보여 주는 중인지 알려 준다.
  bool get isRevealing => _visible < _ends.length;

  /// 작성: 기존 개발팀
  /// 함수: text
  /// 목적: 답 전체를 돌려준다.
  String get text => _text;

  /// 작성: 기존 개발팀
  /// 함수: visibleText
  /// 목적: 지금까지 보이는 부분을 돌려준다.
  String get visibleText => _visible == 0 ? '' : _text.substring(0, _ends[_visible - 1]);

  /// 작성: 기존 개발팀
  /// 함수: setReducedMotion
  /// 목적: 움직임 줄이기 설정을 반영한다. 켜지면 바로 전체를 보여 준다.
  /// 인자: value — 움직임 줄이기 설정
  void setReducedMotion(bool value) {
    _reducedMotion = value;
    if (value) finish();
  }

  /// 작성: 기존 개발팀
  /// 함수: show
  /// 목적: 새 답을 보여 주기 시작한다. 같은 답이면 다시 시작하지 않는다.
  /// 인자: id — 답 id
  ///       text — 답 전체
  ///       animate — 글자씩 보여 주면 true, 바로 전체면 false
  /// 식: 전체 시간 = min(글자 수 × `characterDelay`, `maximumDuration`),
  ///     16ms마다 보이는 글자 수 = 글자 수 × 흐른 시간 / 전체 시간
  void show({required String id, required String text, required bool animate}) {
    if (_messageId == id && _text == text) return;
    _timer?.cancel();
    _messageId = id;
    _text = text;
    var end = 0;
    // UTF-16 단위가 아니라 한글·이모지를 포함한 사람이 보는 글자 단위로 센다
    _ends = text.characters.map((character) {
      end += character.length;
      return end;
    }).toList(growable: false);
    _visible = animate && !_reducedMotion ? 0 : _ends.length;
    notifyListeners();
    if (!isRevealing) return;
    final micros = (characterDelay.inMicroseconds * _ends.length)
      .clamp(1, maximumDuration.inMicroseconds).toInt();
    const interval = Duration(milliseconds: 16);
    _timer = Timer.periodic(interval, (timer) {
      final count = (_ends.length * timer.tick * interval.inMicroseconds / micros)
        .floor().clamp(0, _ends.length).toInt();
      if (count == _visible) return;
      _visible = count;
      if (!isRevealing) {
        _timer?.cancel();
      }
      notifyListeners();
    });
  }

  /// 작성: 기존 개발팀
  /// 함수: finish
  /// 목적: 남은 부분을 바로 모두 보여 준다(누르면 전체 보기).
  void finish() {
    _timer?.cancel();
    if (!isRevealing) return;
    _visible = _ends.length;
    notifyListeners();
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 반복 시계를 멈춘다.
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// 작성: 기존 개발팀
/// 클래스: ReplyRevealText
/// 목적: 보여 주기 제어기의 글을 그린다. 누르면 전체를 바로 보여 주고, 화면
///       읽기에는 처음부터 전체 답을 알린다.
class ReplyRevealText extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: ReplyRevealText
  /// 목적: 글 위젯을 만든다.
  /// 인자: controller — 보여 주기 제어기
  ///       style — 글자 모양
  const ReplyRevealText({super.key, required this.controller, required this.style});
  final ReplyRevealController controller;
  final TextStyle style;

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 투명한 전체 글 위에 보이는 부분을 겹쳐 그린다.
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: controller,
    builder: (context, _) => Semantics(
      label: controller.text,
      hint: controller.isRevealing ? '누르면 답변 전체를 바로 볼 수 있어요' : null,
      onTap: controller.isRevealing ? controller.finish : null,
      child: GestureDetector(behavior: HitTestBehavior.opaque,
        onTap: controller.isRevealing ? controller.finish : null,
        child: ExcludeSemantics(child: Stack(children: [
          // 완성 문장 크기를 미리 잡아 줄바꿈과 말풍선 높이가 튀지 않게 한다
          Text(controller.text, style: style.copyWith(color: Colors.transparent)),
          Text(controller.visibleText, style: style),
        ])))));
}
