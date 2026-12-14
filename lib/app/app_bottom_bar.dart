import 'package:flutter/material.dart';
import '../core/widgets/app_artwork.dart';
import '../core/design/app_colors.dart';
import 'app_tab.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:05 · 박건준
/// 클래스: AppBottomBar
/// 목적: 앱 하단 탭. 탭 목록은 `AppTab`을 따른다. `AppShell`에서 한 번만
///       쓰므로 셸 안의 모든 화면에 함께 보인다.
class AppBottomBar extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:05 · 박건준
  /// 함수: AppBottomBar
  /// 목적: 하단 탭을 만든다.
  /// 인자: selected — 선택된 탭
  ///       onSelected — 탭을 누르면 그 탭으로 부른다
  const AppBottomBar({super.key, required this.selected,
    required this.onSelected});

  final AppTab selected;
  final ValueChanged<AppTab> onSelected;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:55 · 박건준
  /// 함수: build
  /// 목적: `AppTab` 목록의 탭을 같은 너비로 그린다. 아이콘 칸은 모두 28×28이다.
  ///       선택 그림이 없는 탭(독서일지·기록 보관소)은 선택되면 기본 선
  ///       아이콘을 주색(#6D824B)으로 칠한다. 그림 파일이 없으면 같은 크기의
  ///       기본 아이콘이나 직접 그린 개굴이 얼굴(`_FrogIcon`)로 대신한다.
  ///       탭 이름은 10이고 고른 탭은 주색 medium, 나머지는 `#968A78`
  ///       regular다(피그마 글자값 표 "하단 탭", 15g). 바탕·위쪽 선·위 여백은
  ///       피그마 배치값 표(바탕 `#FEFBF7`, 안쪽 그림자 아래 1·검정 20%)를
  ///       따른다.
  @override
  Widget build(BuildContext context) => DecoratedBox(
    // 바탕 #FEFBF7, 위쪽 안쪽 그림자(아래 1·흐림 0·검정 20%)는 1 굵기 선으로
    decoration: const BoxDecoration(color: AppColors.surface,
      border: Border(top: BorderSide(color: Color(0x33000000)))),
    child: Material(color: Colors.transparent,
      child: SafeArea(top: false, child: Row(
        // 탭마다 아이콘·이름 한 칸
        children: AppTab.values.map((tab) {
          final selected = tab == this.selected;
          // 아이콘색: 선택은 진한 초록, 아니면 나무색 선 아이콘(피그마 도형 색)
          final color = selected ? AppColors.tabActive : AppColors.tabIcon;
          // 글씨색: 선택은 주색, 아니면 탭 글씨 갈색(피그마 글자값 표)
          final textColor = selected ? AppColors.primary : AppColors.tabText;
          final tint = selected && tab.activeArtwork == null;
          // 그림을 못 읽을 때만 쓰는 기본 아이콘. 그림 칸(28)과 같은 크기다
          final fallback = tab.icon == null
            ? CustomPaint(size: const Size(28, 28), painter: _FrogIcon(color))
            : Icon(tab.icon, color: color, size: 28);
          // 화면 읽기 프로그램에는 탭 이름과 선택 여부를 알린다
          return Expanded(child: Semantics(
            label: tab.label, button: true, selected: selected,
            onTap: () => onSelected(tab),
            // 눌리는 영역. 화면 읽기 프로그램에는 위 Semantics만 알린다
            child: ExcludeSemantics(child: InkWell(
              key: ValueKey('main-tab-${tab.name}'),
              // → 로직 이동: AppShell._select()
              onTap: () => onSelected(tab),
              child: Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 9),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  OptionalArtwork(
                    paths: [
                      if (selected && tab.activeArtwork != null) tab.activeArtwork!,
                      if (tab.artwork != null) tab.artwork!,
                    ],
                    width: 28, height: 28, imageSize: tab.artworkSize,
                    color: tint ? color : null, fallback: fallback),
                  const SizedBox(height: 5),
                  Text(tab.label, textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, height: 1.25, color: textColor,
                      fontWeight: selected ? FontWeight.w500 : FontWeight.w400)),
                ])),
            )),
          ));
        }).toList(),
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
