import 'dart:math' as math;
import 'package:flutter/material.dart';

const _paper = Color(0xFFF8F5ED);
const _green = Color(0xFF566B3F);
const _ink = Color(0xFF493D2D);

/// Shown only after the signed-in user's books subscription has loaded empty.
/// Registration and chat stay in the existing authenticated app flows.
class FirstBookHome extends StatelessWidget {
  const FirstBookHome({super.key, required this.name, required this.today,
    required this.onRegister, required this.onRecommend, required this.onChat,
    this.openingChat = false});

  final String name;
  final DateTime today;
  final VoidCallback onRegister, onRecommend, onChat;
  final bool openingChat;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final nickname = name.trim().isEmpty ? '독서 친구' : name.trim();
    return ColoredBox(color: _paper, child: LayoutBuilder(
      builder: (context, bounds) {
        final contentWidth = math.min(bounds.maxWidth, 440.0);
        final shelfWidth = math.min(230.0, (contentWidth - 40) * .68);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${today.month}월 ${today.day}일 ${weekdays[today.weekday - 1]}요일 · 개굴책방',
                style: const TextStyle(fontSize: 11, height: 1.4, color: _ink)),
              const SizedBox(height: 5),
              Text('$nickname님, 반가워!\n첫 책을 꽂아 볼까?',
                style: const TextStyle(fontSize: 24, height: 1.35,
                  fontWeight: FontWeight.w500, color: _ink)),
              const SizedBox(height: 20),
              Center(child: Semantics(label: '첫 책을 기다리는 빈 책장', image: true,
                child: ExcludeSemantics(child: SizedBox(
                  width: shelfWidth, height: shelfWidth * 1.2,
                  child: Stack(fit: StackFit.expand, children: [
                    Align(alignment: Alignment.topCenter, child: Image.asset(
                      'assets/images/frog_peek.png', width: shelfWidth * .46,
                      height: shelfWidth * .28, fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink())),
                    const CustomPaint(painter: _EmptyShelfPainter()),
                  ]),
                )))),
              const SizedBox(height: 4),
              Container(width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                decoration: BoxDecoration(color: _green,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: const [BoxShadow(color: Color(0x22566B3F),
                    blurRadius: 20, offset: Offset(0, 10))]),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('첫 칸에 꽂을 책은 뭐야?',
                    style: TextStyle(fontSize: 18, height: 1.3,
                      fontWeight: FontWeight.w800, color: Color(0xFFFCFAEF))),
                  const SizedBox(height: 6),
                  const Text('읽다 만 책이어도 괜찮아. 읽은 데까지만 이야기할게.',
                    style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFFF4F1D9))),
                  const SizedBox(height: 14),
                  SizedBox(width: double.infinity, child: FilledButton.icon(
                    onPressed: openingChat ? null : onRegister,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFAF7E5), foregroundColor: _green,
                      disabledBackgroundColor: const Color(0xFFE0E1CD),
                      minimumSize: const Size(0, 48), elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: const StadiumBorder()),
                    icon: const Icon(Icons.add, size: 19),
                    label: const Text('첫 책 꽂기', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  )),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(flex: 6, child: TextButton(
                  onPressed: openingChat ? null : onRecommend,
                  style: TextButton.styleFrom(foregroundColor: _green,
                    minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
                  child: const Text('읽을 책이 없어? 골라 줄게 ›', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, height: 1.5, fontWeight: FontWeight.w600)))),
                Container(width: 1, height: 12, color: const Color(0xFFE4DCCB)),
                Expanded(flex: 4, child: TextButton(
                  onPressed: openingChat ? null : onChat,
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFF8E7D66),
                    minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
                  child: Text(openingChat ? '대화 여는 중…' : '책 없이 이야기하기',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, height: 1.5,
                      decoration: TextDecoration.underline)))),
              ]),
              if (openingChat) Semantics(liveRegion: true,
                label: '개굴이와 대화를 준비하고 있어요',
                child: const LinearProgressIndicator(minHeight: 2, color: _green)),
            ]),
          )),
        );
      },
    ));
  }
}

/// Resolution-independent shelf matching the welcome screen reference.
class _EmptyShelfPainter extends CustomPainter {
  const _EmptyShelfPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 220, size.height / 264);
    final edge = Paint()..color = const Color(0xFF816D50)
      ..style = PaintingStyle.stroke..strokeWidth = 2.4;
    final outline = Path()
      ..moveTo(22, 260)..lineTo(22, 88)
      ..quadraticBezierTo(22, 50, 58, 50)
      ..lineTo(162, 50)..quadraticBezierTo(198, 50, 198, 88)
      ..lineTo(198, 260)..close();
    canvas.drawPath(outline, Paint()..color = const Color(0xFFDCCBA6));
    canvas.drawPath(outline, edge);
    final inside = RRect.fromRectAndRadius(
      const Rect.fromLTRB(35, 72, 185, 255), const Radius.circular(6));
    canvas.drawRRect(inside, Paint()..color = const Color(0xFFBDA47C));
    canvas.drawRRect(inside, edge..strokeWidth = 1.8);
    for (final y in [130.0, 191.0]) {
      final rail = Rect.fromLTWH(35, y, 150, 6);
      canvas.drawRect(rail, Paint()..color = const Color(0xFFDCCBA6));
      canvas.drawRect(rail, edge..strokeWidth = 1.4);
    }
    final ghost = Paint()..color = const Color(0xFFFBF8E9)
      ..style = PaintingStyle.stroke..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final ghostPath = Path()..addRRect(RRect.fromRectAndRadius(
      const Rect.fromLTWH(45, 84, 19, 44), const Radius.circular(2)));
    for (final metric in ghostPath.computeMetrics()) {
      for (var offset = 0.0; offset < metric.length; offset += 7) {
        canvas.drawPath(metric.extractPath(offset, math.min(offset + 3, metric.length)), ghost);
      }
    }
    canvas.drawLine(const Offset(48, 106), const Offset(61, 106), ghost);
    canvas.drawLine(const Offset(54.5, 99.5), const Offset(54.5, 112.5), ghost);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EmptyShelfPainter oldDelegate) => false;
}
