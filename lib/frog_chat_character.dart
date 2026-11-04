import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'frog_pose_controller.dart';
import 'reply_reveal.dart';

class FrogChatCharacter extends StatefulWidget {
  const FrogChatCharacter({super.key, required this.replyId, this.poses,
    this.reveal, this.thinking = false});
  final String replyId;
  final FrogPoseController? poses;
  final ReplyRevealController? reveal;
  final bool thinking;

  @override
  State<FrogChatCharacter> createState() => _FrogChatCharacterState();
}

class _FrogChatCharacterState extends State<FrogChatCharacter> {
  final _localPoses = FrogPoseController();
  AssetBundle? _bundle;
  List<String>? _available;
  FrogAppearance? _appearance;
  FrogPoseController get _poses => widget.poses ?? _localPoses;

  @override
  void initState() {
    super.initState();
    _appearance = _poses.existingForReply(widget.replyId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (identical(_bundle, bundle)) return;
    _bundle = bundle;
    _loadAssets(bundle);
  }

  Future<void> _loadAssets(AssetBundle bundle) async {
    List<String> assets;
    try {
      assets = (await AssetManifest.loadFromAssetBundle(bundle)).listAssets();
    } catch (_) {
      assets = const [];
    }
    if (!mounted || !identical(bundle, _bundle)) return;
    setState(() {
      _available = assets;
      _poses.useAvailableAssets(assets);
      _appearance = _poses.forReply(widget.replyId);
    });
  }

  @override
  void didUpdateWidget(covariant FrogChatCharacter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.replyId != widget.replyId || oldWidget.poses != widget.poses) {
      _appearance = _poses.existingForReply(widget.replyId);
      final available = _available;
      if (available != null) {
        _poses.useAvailableAssets(available);
        _appearance = _poses.forReply(widget.replyId);
      }
    }
  }

  Widget _picture(String asset) => Image.asset(asset,
    fit: BoxFit.contain, filterQuality: FilterQuality.high,
    excludeFromSemantics: true,
    errorBuilder: (_, __, ___) => asset != 'assets/images/frog_reading.png'
      ? _picture('assets/images/frog_reading.png')
      : const CustomPaint(painter: _SmallFrogPainter()));

  @override
  Widget build(BuildContext context) {
    final pose = _appearance;
    final reduced = MediaQuery.disableAnimationsOf(context);
    // 그림 목록을 읽은 뒤 이 답변의 모습을 한 번만 선택합니다.
    final accent = pose?.accent ?? 0;
    final character = Semantics(image: true, label: '이야기를 듣는 개굴이',
      child: AnimatedSwitcher(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 260),
        child: SizedBox.expand(key: ValueKey(pose == null ? 'loading'
          : '${pose.asset}/${pose.accent}'),
          child: Stack(fit: StackFit.expand, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              child: Transform.rotate(angle: [-.025, .025, -.012, .012][accent],
                alignment: Alignment.bottomCenter,
                child: _picture(pose?.asset ?? 'assets/images/frog_reading.png'))),
            Positioned(top: 15, right: 9,
              child: Icon([Icons.favorite_rounded, Icons.auto_awesome_rounded,
                Icons.music_note_rounded, Icons.eco_rounded][accent],
                size: 19, color: [const Color(0xFFDBAFA2), const Color(0xFFDBBF75),
                  const Color(0xFF9CAF83), const Color(0xFFA7B67D)][accent])),
          ]))));
    final reveal = widget.reveal;
    if (reveal == null) return character;
    return AnimatedBuilder(animation: reveal, child: character,
      builder: (_, child) => SpeakingFrog(
        speaking: !widget.thinking && reveal.isRevealing, child: child!));
  }
}

/// 기본 PNG도 없는 경우에만 보이는 작은 개구리입니다.
class _SmallFrogPainter extends CustomPainter {
  const _SmallFrogPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 160, size.height / 170);
    canvas.save();
    canvas.translate((size.width - 160 * scale) / 2, (size.height - 170 * scale) / 2);
    canvas.scale(scale);
    final line = Paint()..color = const Color(0xFF696B44)
      ..style = PaintingStyle.stroke..strokeWidth = 2.5;
    void oval(Rect rect, Color color) {
      canvas.drawOval(rect, Paint()..color = color);
      canvas.drawOval(rect, line);
    }
    const green = Color(0xFFCBD49A);
    oval(const Rect.fromLTWH(42, 88, 78, 68), green);
    oval(const Rect.fromLTWH(22, 37, 116, 79), green);
    oval(const Rect.fromLTWH(35, 16, 43, 48), green);
    oval(const Rect.fromLTWH(82, 16, 43, 48), green);
    for (final x in [56.0, 104.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 42), width: 10, height: 16),
        Paint()..color = const Color(0xFF595F38));
    }
    canvas.drawArc(const Rect.fromLTWH(65, 65, 30, 18), 0, math.pi, false, line);
    for (final x in [38.0, 121.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 75), width: 19, height: 9),
        Paint()..color = const Color(0xFFE4B8A6));
    }
    final book = RRect.fromRectAndRadius(const Rect.fromLTWH(45, 104, 70, 45),
      const Radius.circular(4));
    canvas.drawRRect(book, Paint()..color = const Color(0xFF809164));
    canvas.drawRRect(book, line);
    canvas.drawLine(const Offset(80, 106), const Offset(80, 145), line);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _SmallFrogPainter oldDelegate) => false;
}
