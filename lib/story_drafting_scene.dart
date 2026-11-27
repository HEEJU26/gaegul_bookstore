import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'story_details.dart';

const _paper = Color(0xFFF8F6F0);
const _ink = Color(0xFF42443D);
const _green = Color(0xFF7E9262);

/// The animation waits for real generation/storage; it does not use a fake
/// completion timer or advance the screen before the review is saved.
class StoryDraftingScene extends StatefulWidget {
  const StoryDraftingScene({super.key, required this.stage});
  final StoryDraftStage stage;
  @override State<StoryDraftingScene> createState() => _StoryDraftingSceneState();
}

class _StoryDraftingSceneState extends State<StoryDraftingScene> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1500));
  bool _reduced = false;

  @override void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) { _motion.stop(); _motion.value = 0; }
    else if (!_motion.isAnimating) { _motion.repeat(reverse: true); }
  }
  @override void dispose() { _motion.dispose(); super.dispose(); }

  @override Widget build(BuildContext context) => ColoredBox(color: _paper,
    child: LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: math.max(0.0, bounds.maxHeight - 52)),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedBuilder(animation: _motion,
              child: Image.asset('assets/images/frog_reading.png', width: 210, height: 226,
                fit: BoxFit.contain, excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox(width: 210, height: 226,
                  child: Icon(Icons.auto_stories, size: 100, color: _green))),
              builder: (context, frog) {
                final value = _reduced ? 0.0 : Curves.easeInOut.transform(_motion.value);
                return Transform.translate(offset: Offset(0, -7 * value),
                  child: Transform.rotate(angle: _reduced ? 0 : .025 * math.sin(value * math.pi * 2), child: frog));
              }),
            const SizedBox(height: 24),
            const Text('오늘 네가 한 말로\n이야기를 쓰는 중이야', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, height: 1.6, color: _ink)),
            const SizedBox(height: 24),
            Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
                border: Border.all(color: const Color(0xFFCCCBC4))),
              child: Column(children: [
                _step(StoryDraftStage.collecting, '대화에서 네가 한 말 고르기'),
                const SizedBox(height: 15),
                _step(StoryDraftStage.writing, '요약·독후감·한줄평 만들기'),
                const SizedBox(height: 15),
                _step(StoryDraftStage.saving, '완성한 이야기를 담아 두기'),
              ])),
          ]))),
      ),
    )));

  Widget _step(StoryDraftStage stage, String text) {
    final active = stage == widget.stage;
    final complete = stage.index < widget.stage.index;
    return Semantics(liveRegion: active, label: '$text, ${complete ? '완료' : active ? '진행 중' : '대기'}',
      child: ExcludeSemantics(child: Row(children: [
        SizedBox(width: 18, height: 18, child: complete
          ? const Icon(Icons.check_circle_rounded, size: 18, color: _green)
          : active ? _reduced ? const Icon(Icons.more_horiz, size: 18, color: _green)
            : const CircularProgressIndicator(strokeWidth: 2, color: _green)
          : const Icon(Icons.radio_button_unchecked, size: 18, color: Color(0xFFCECEC3))),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.5,
          color: active || complete ? _ink : const Color(0xFF9B9D92),
          fontWeight: active ? FontWeight.w600 : FontWeight.w400))),
      ])));
  }
}
