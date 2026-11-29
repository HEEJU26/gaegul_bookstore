import 'package:flutter/material.dart';
import '../core/widgets/app_artwork.dart';
import '../core/design/app_colors.dart';

/// 작성: 기존 개발팀
/// 클래스: AppBottomBar
/// 목적: 앱 하단 탭(홈·기록 보관소·마이페이지). `LibraryShell`에서 한 번만
///       쓰므로 셸 안의 모든 화면에 함께 보인다.
class AppBottomBar extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: AppBottomBar
  /// 목적: 하단 탭을 만든다.
  /// 인자: selectedIndex — 선택된 탭(0 홈, 1 기록 보관소, 2 마이페이지)
  ///       onSelected — 탭을 누르면 그 탭 번호로 부른다
  const AppBottomBar({super.key, required this.selectedIndex,
    required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// 작성: 기존 개발팀
  /// 변수: _labels, _normal, _active
  /// 목적: 탭 순서대로 이름, 보통 아이콘 그림, 선택된 아이콘 그림.
  static const _labels = ['홈', '기록 보관소', '마이페이지'];
  // 보통 아이콘 그림
  static const _normal = [AppArtwork.home, AppArtwork.records, AppArtwork.myPage];
  static const _active = [ // 선택된 아이콘 그림
    AppArtwork.homeActive, AppArtwork.recordsActive, AppArtwork.myPageActive,
  ];

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 탭 세 개를 같은 너비로 그린다. 그림 파일이 없으면 기본 아이콘과
  ///       직접 그린 개굴이 얼굴(`_FrogIcon`)로 대신한다.
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(color: AppColors.background,
      border: Border(top: BorderSide(color: Color(0xFFE5DDCF)))),
    child: Material(color: Colors.transparent,
      child: SafeArea(top: false, child: Row(
        // 탭마다 아이콘·이름 한 칸
        children: List.generate(3, (index) {
          final selected = index == selectedIndex;
          final color = selected ? const Color(0xFF778653) : const Color(0xFF9B896D);
          final fallback = index == 2
            ? CustomPaint(size: const Size(36, 36), painter: _FrogIcon(color))
            : Icon(index == 0 ? Icons.home_outlined : Icons.menu_book_outlined,
                color: color, size: 36);
          // 화면 읽기 프로그램에는 탭 이름과 선택 여부를 알린다
          return Expanded(child: Semantics(
            label: _labels[index], button: true, selected: selected,
            onTap: () => onSelected(index),
            // 눌리는 영역. 화면 읽기 프로그램에는 위 Semantics만 알린다
            child: ExcludeSemantics(child: InkWell(
              key: ValueKey('main-tab-$index'),
              // → 로직 이동: LibraryShell._select()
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

/// 작성: 기존 개발팀
/// 클래스: _FrogIcon
/// 목적: 마이페이지 탭 그림이 없을 때 쓰는 개굴이 얼굴 아이콘.
class _FrogIcon extends CustomPainter {
  /// 작성: 기존 개발팀
  /// 함수: _FrogIcon
  /// 목적: 아이콘 그리개를 만든다.
  /// 인자: color — 테두리·눈 색(선택 여부에 따라 다름)
  const _FrogIcon(this.color);
  final Color color;

  /// 작성: 기존 개발팀
  /// 함수: paint
  /// 목적: 28×28 기준 좌표로 얼굴·눈·입을 그리고 실제 크기에 맞게 늘린다.
  /// 인자: canvas — 그릴 곳
  ///       size — 실제 아이콘 크기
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

  /// 작성: 기존 개발팀
  /// 함수: shouldRepaint
  /// 목적: 색이 바뀔 때만 다시 그린다.
  /// 인자: oldDelegate — 이전 그리개
  /// 반환: 색이 다르면 true
  @override
  bool shouldRepaint(covariant _FrogIcon oldDelegate) => oldDelegate.color != color;
}
