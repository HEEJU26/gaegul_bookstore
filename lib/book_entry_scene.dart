import 'dart:math' as math;
import 'package:flutter/material.dart';

const entryPaper = Color(0xFFFAF7F0);
const entrySage = Color(0xFF99AA7D);
const entryInk = Color(0xFF645B4E);

Widget entryArt(String name, {bool frog = false}) => Image.asset(
  'assets/images/$name.png', fit: BoxFit.contain,
  filterQuality: FilterQuality.high, excludeFromSemantics: true,
  errorBuilder: (_, __, ___) => frog
    ? const Icon(Icons.auto_stories_outlined, size: 72, color: entrySage)
    : const SizedBox.shrink());

/// All furniture uses a single reference canvas, so PNG proportions are kept.
class BookConversationIntro extends StatelessWidget {
  const BookConversationIntro({super.key, required this.title,
    required this.completed, required this.busy, required this.onStart,
    required this.onLater, this.error});
  final String title;
  final bool completed, busy;
  final String? error;
  final VoidCallback onStart, onLater;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final sceneHeight = math.max(570.0, bounds.maxHeight);
    return SingleChildScrollView(child: SizedBox(height: sceneHeight,
      child: Stack(children: [
        Positioned.fill(child: _InvitationRoom()),
        Positioned(left: 30, right: 30, top: 12,
          child: Text(title, textAlign: TextAlign.center, maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: entrySage))),
        Positioned(left: 44, right: 44, top: sceneHeight * .17,
          child: Semantics(liveRegion: true, child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 23),
            decoration: BoxDecoration(color: entryPaper,
              border: Border.all(color: const Color(0xFFA99D8E)),
              borderRadius: BorderRadius.circular(36)),
            child: Text(completed ? '다 읽은 책이네!\n나랑 이야기해 볼래?' : '책은 다 읽었어?\n그럼 나랑 이야기해 볼래?',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, height: 1.45, color: entryInk))))),
        Positioned(left: 24, right: 24, bottom: 10,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (error != null) Container(width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: entryPaper, borderRadius: BorderRadius.circular(12)),
              child: Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12))),
            SizedBox(width: double.infinity, child: FilledButton(
              onPressed: busy ? null : onStart,
              style: FilledButton.styleFrom(backgroundColor: entrySage,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
              child: Text(busy ? '이야기 준비 중…' : '응, 좋아! 같이 이야기할래'))),
            TextButton(onPressed: busy ? null : onLater,
              style: TextButton.styleFrom(foregroundColor: entryInk),
              child: const Text('아니, 다음에 할래')),
            const Text('책 정보와 대화는 Gemini로 전송되며 내 계정에 저장돼요.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: entryInk)),
          ])),
      ])));
  });
}

class _InvitationRoom extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final scale = math.min(bounds.maxWidth / 390, bounds.maxHeight / 650);
    final left = (bounds.maxWidth - 390 * scale) / 2;
    Widget art(String name, double x, double y, double w, double h, {bool frog = false}) =>
      Positioned(left: left + x * scale, top: y * scale,
        width: w * scale, height: h * scale, child: entryArt(name, frog: frog));
    return Stack(children: [
      const Positioned.fill(child: ColoredBox(color: entryPaper)),
      Positioned(left: 0, right: 0, top: 375 * scale, bottom: 0,
        child: Image.asset('assets/images/floor.png', fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => const CustomPaint(painter: _EntryFloor()))),
      art('window', 108, 78, 180, 150),
      art('lamp', 318, 93, 67, 103),
      art('bookshelf', 2, 207, 194, 268),
      art('table', 277, 308, 112, 148),
      art('frog_reading', 76, 286, 232, 240, frog: true),
    ]);
  });
}

class _EntryFloor extends CustomPainter {
  const _EntryFloor();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFDDC59F));
    final pen = Paint()..color = const Color(0xFFBDA47F)..strokeWidth = 1;
    var row = 0;
    for (var y = 0.0; y < size.height; y += 38, row++) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
      final x = size.width * (row.isEven ? .3 : .7);
      canvas.drawLine(Offset(x, y), Offset(x, math.min(y + 38, size.height)), pen);
    }
  }
  @override
  bool shouldRepaint(covariant _EntryFloor oldDelegate) => false;
}
