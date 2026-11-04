import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 서버의 완성된 답변을 화면에서만 조금씩 보여 줍니다.
/// 화면 State가 소유하므로 키보드·입력창 재빌드로 처음부터 재생되지 않습니다.
class ReplyRevealController extends ChangeNotifier {
  ReplyRevealController({this.characterDelay = const Duration(milliseconds: 32),
    this.maximumDuration = const Duration(seconds: 5)});
  final Duration characterDelay, maximumDuration;
  Timer? _timer;
  String? _messageId;
  String _text = '';
  List<int> _ends = const [];
  int _visible = 0;
  bool _reducedMotion = false;
  bool get isRevealing => _visible < _ends.length;
  String get text => _text;
  String get visibleText => _visible == 0 ? '' : _text.substring(0, _ends[_visible - 1]);

  void setReducedMotion(bool value) {
    _reducedMotion = value;
    if (value) finish();
  }

  void show({required String id, required String text, required bool animate}) {
    if (_messageId == id && _text == text) return;
    _timer?.cancel();
    _messageId = id;
    _text = text;
    var end = 0;
    // UTF-16 코드 단위 대신 한글·이모지를 포함한 사용자 인식 문자 단위.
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

  void finish() {
    _timer?.cancel();
    if (!isRevealing) return;
    _visible = _ends.length;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class ReplyRevealText extends StatelessWidget {
  const ReplyRevealText({super.key, required this.controller, required this.style});
  final ReplyRevealController controller;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: controller,
    builder: (context, _) => Semantics(
      label: controller.text,
      hint: controller.isRevealing ? '누르면 답변 전체를 바로 볼 수 있어요' : null,
      onTap: controller.isRevealing ? controller.finish : null,
      child: GestureDetector(behavior: HitTestBehavior.opaque,
        onTap: controller.isRevealing ? controller.finish : null,
        child: ExcludeSemantics(child: Stack(children: [
          // 완성 문장 크기를 미리 확보하여 줄바꿈과 말풍선 높이가 튀지 않게 합니다.
          Text(controller.text, style: style.copyWith(color: Colors.transparent)),
          Text(controller.visibleText, style: style),
        ])))));
}

class SpeakingFrog extends StatefulWidget {
  const SpeakingFrog({super.key, required this.speaking, required this.child});
  final bool speaking;
  final Widget child;
  @override
  State<SpeakingFrog> createState() => _SpeakingFrogState();
}

class _SpeakingFrogState extends State<SpeakingFrog> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 420));
  bool _reduced = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _sync();
  }
  @override
  void didUpdateWidget(covariant SpeakingFrog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speaking != widget.speaking) _sync();
  }
  void _sync() {
    if (widget.speaking && !_reduced) {
      if (!_motion.isAnimating) _motion.repeat(reverse: true);
    } else {
      _motion.stop();
      _motion.value = 0;
    }
  }
  @override
  void dispose() { _motion.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: _motion,
    child: widget.child, builder: (_, child) => Transform.translate(
      offset: Offset(0, -3 * Curves.easeInOut.transform(_motion.value)),
      child: child));
}
