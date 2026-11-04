import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'bookmark_completion.dart';
import 'bookmark_shelf.dart';

/// 화면 높이마다 가구를 따로 늘리지 않고 방 전체에 같은 배율을 적용합니다.
class HomeRoomGeometry {
  HomeRoomGeometry(Size viewport)
    : scale = math.min(viewport.width / 390, viewport.height / 690),
      viewport = viewport;
  final Size viewport;
  final double scale;
  double get left => (viewport.width - 390 * scale) / 2;
  Rect place(double x, double y, double w, double h) =>
    Rect.fromLTWH(left + x * scale, y * scale, w * scale, h * scale);
  Rect get shelf => place(0, 227, 206, 272);
  Rect get window => place(112, 136, 180, 150);
  Rect get lamp => place(309, 151, 66, 99);
  Rect get table => place(278, 354, 112, 150);
  Rect get frog => place(62, 316, 267, 294);
  double get floorTop => 448 * scale;
  Offset get flightOrigin => Offset(left + 219 * scale, 396 * scale);
}

class HomeRoom extends StatelessWidget {
  const HomeRoom({super.key, required this.uid, required this.books,
    required this.ready, required this.queue, required this.active, required this.onOpen});
  final String? uid;
  final List<BookmarkCompletion> books;
  final bool ready, active;
  final BookmarkCompletionQueue queue;
  final ValueChanged<BookmarkCompletion> onOpen;

  Widget _art(String name, {Widget fallback = const SizedBox.shrink()}) =>
    Image.asset('assets/images/$name.png', fit: BoxFit.contain,
      filterQuality: FilterQuality.high, excludeFromSemantics: true,
      errorBuilder: (_, __, ___) => fallback);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final room = HomeRoomGeometry(bounds.biggest);
    return ClipRect(child: Stack(children: [
      const Positioned.fill(child: ColoredBox(color: Color(0xFFFAF7F0))),
      Positioned(left: 0, right: 0, top: room.floorTop, bottom: 0,
        child: Image.asset('assets/images/floor.png', fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => const CustomPaint(painter: _HomeFloor()))),
      Positioned.fromRect(rect: room.window, child: _art('window')),
      Positioned.fromRect(rect: room.lamp, child: _art('lamp')),
      Positioned.fill(child: BookmarkShelfView(uid: uid, books: books, queue: queue,
        ready: ready, active: active, onOpen: onOpen,
        shelfBounds: room.shelf, flightOrigin: room.flightOrigin,
        notificationTop: 110 * room.scale,
        foreground: Stack(children: [
          Positioned.fromRect(rect: room.table, child: _art('table')),
          Positioned.fromRect(rect: room.frog, child: _art('frog_reading',
            fallback: const Icon(Icons.auto_stories_outlined,
              size: 120, color: Color(0xFF96A77B)))),
        ]))),
    ]));
  });
}

/// floor.png가 없더라도 방의 바닥을 단색으로 비워 두지 않습니다.
class _HomeFloor extends CustomPainter {
  const _HomeFloor();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFDDC69F));
    final line = Paint()..color = const Color(0xFFA68A61).withValues(alpha: .44)
      ..strokeWidth = 1.2..style = PaintingStyle.stroke;
    final grain = Paint()..color = const Color(0xFFB6996D).withValues(alpha: .20)
      ..strokeWidth = 1.1..style = PaintingStyle.stroke;
    var y = 0.0;
    var row = 0;
    while (y < size.height) {
      final height = 24.0 + row * 3.2;
      final bottom = math.min(size.height, y + height);
      canvas.drawLine(Offset(0, bottom), Offset(size.width, bottom), line);
      final seam = size.width * (row.isEven ? .20 : .69);
      canvas.drawLine(Offset(seam + 5, y), Offset(seam - 3, bottom), line);
      for (var piece = 0; piece < 3; piece++) {
        final x = size.width * (.09 + piece * .31);
        final middle = y + height * (.45 + (piece % 2) * .14);
        canvas.drawPath(Path()..moveTo(x, middle)
          ..quadraticBezierTo(x + 30, middle - 4, x + 65, middle), grain);
      }
      y = bottom;
      row++;
    }
  }
  @override
  bool shouldRepaint(covariant _HomeFloor oldDelegate) => false;
}
