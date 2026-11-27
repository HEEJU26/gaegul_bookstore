import 'package:flutter/material.dart';
import '../core/widgets/app_artwork.dart';

/// LibraryShell에서 한 번만 사용하므로 내부 모든 화면에 함께 적용됩니다.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({super.key, required this.selectedIndex,
    required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _labels = ['홈', '기록 보관소', '마이페이지'];
  static const _normal = [AppArtwork.home, AppArtwork.records, AppArtwork.myPage];
  static const _active = [
    AppArtwork.homeActive, AppArtwork.recordsActive, AppArtwork.myPageActive,
  ];

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(color: Color(0xFFF8F5ED),
      border: Border(top: BorderSide(color: Color(0xFFE5DDCF)))),
    child: Material(color: Colors.transparent,
      child: SafeArea(top: false, child: Row(
        children: List.generate(3, (index) {
          final selected = index == selectedIndex;
          final color = selected ? const Color(0xFF778653) : const Color(0xFF9B896D);
          final fallback = index == 2
            ? CustomPaint(size: const Size(36, 36), painter: _FrogIcon(color))
            : Icon(index == 0 ? Icons.home_outlined : Icons.menu_book_outlined,
                color: color, size: 36);
          return Expanded(child: Semantics(
            label: _labels[index], button: true, selected: selected,
            onTap: () => onSelected(index),
            child: ExcludeSemantics(child: InkWell(
              key: ValueKey('main-tab-$index'),
              onTap: () => onSelected(index),
              child: Padding(padding: const EdgeInsets.fromLTRB(4, 9, 4, 9),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Opacity(opacity: selected ? 1 : .78,
                    child: OptionalArtwork(
                      paths: [if (selected) _active[index], _normal[index]],
                      width: 28, height: 28, fallback: fallback)),
                  const SizedBox(height: 5),
                  Text(_labels[index], textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, height: 1.25, color: color,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                ])),
            )),
          ));
        }),
      )),
    ),
  );
}

class _FrogIcon extends CustomPainter {
  const _FrogIcon(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 28, size.height / 28);
    final outline = Paint()..color = color..style = PaintingStyle.stroke
      ..strokeWidth = 1.6..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final head = Path()..moveTo(5, 11)
      ..cubicTo(2, 4, 10, 2, 12, 8)
      ..quadraticBezierTo(14, 7, 16, 8)
      ..cubicTo(18, 2, 26, 4, 23, 11)
      ..cubicTo(30, 23, -2, 23, 5, 11)..close();
    canvas.drawPath(head, Paint()..color = const Color(0xFFF2EBD5));
    canvas.drawPath(head, outline);
    final eyes = Paint()..color = color;
    canvas.drawCircle(const Offset(9, 9), 1, eyes);
    canvas.drawCircle(const Offset(19, 9), 1, eyes);
    canvas.drawPath(Path()..moveTo(11, 15)..quadraticBezierTo(14, 18, 17, 15), outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FrogIcon oldDelegate) => oldDelegate.color != color;
}
