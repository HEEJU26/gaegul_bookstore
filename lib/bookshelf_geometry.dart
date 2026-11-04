import 'package:flutter/painting.dart';

/// 책장 PNG 전체 크기에 대한 내부 칸의 상대 위치입니다.
/// 그림과 책 모두 실제 contain 표시 영역을 사용하므로 기기 비율이 달라도 함께 이동합니다.
class BookshelfGeometry {
  BookshelfGeometry._();
  static const capacity = 12;
  static const columns = 4;
  static const fallbackSize = Size(400, 520);
  static const openings = [
    Rect.fromLTRB(.205, .337, .765, .497),
    Rect.fromLTRB(.205, .535, .765, .695),
    Rect.fromLTRB(.205, .733, .765, .893),
  ];

  static Rect picture(Rect bounds, Size source) => Alignment.center.inscribe(
    applyBoxFit(BoxFit.contain, source, bounds.size).destination, bounds);

  static Rect opening(Rect picture, int row) {
    final normalized = openings[row];
    return Rect.fromLTRB(picture.left + normalized.left * picture.width,
      picture.top + normalized.top * picture.height,
      picture.left + normalized.right * picture.width,
      picture.top + normalized.bottom * picture.height);
  }

  static Rect slot(Rect picture, int index) {
    assert(index >= 0 && index < capacity);
    final inside = opening(picture, index ~/ columns);
    final gap = inside.width * .07;
    final width = (inside.width - gap * (columns + 1)) / columns;
    final height = inside.height * .88;
    return Rect.fromLTWH(inside.left + gap + (index % columns) * (width + gap),
      inside.bottom - height - picture.height * .003, width, height);
  }
}
