import 'package:flutter/material.dart';
import '../design/app_colors.dart';
import '../design/app_shapes.dart';

/// 작성: 2026-12-14 09:15 · 박건준
/// 수정: 2026-12-15 01:30 · 박건준
/// 클래스: PickChip
/// 목적: 고르기 칩 하나(반경 50, 테두리 `#A6A6A6`, 글씨 검정 14 regular).
///       고르면 선택된 칸 모양(연초록 `#46AF52` 7% 바탕 + 주색 1px 테두리)에
///       글씨는 주색 medium이다(피그마 글자값 표 "취향 분석 1", 15g).
///       가입 요즘 감정·성별·연령대와 오늘의 메뉴 재료가 같이 쓴다(15e).
///       `onTap`이 없으면 읽기 전용(오늘의 메뉴 결과의 고른 재료)이다.
///       크기는 피그마 배치값 표대로 높이 43·최소 폭 104(감정 칩)이고, 성별·
///       연령대는 높이 35·최소 폭 84를 넘긴다(15g).
/// 근거: 기획 — 피그마 수정안 2장 "선택된 칸", 3장 "취향 분석 1", D16
class PickChip extends StatelessWidget {
  /// 작성: 2026-12-14 09:15 · 박건준
  /// 수정: 2026-12-15 01:22 · 박건준
  /// 함수: PickChip
  /// 목적: 칩을 만든다.
  /// 인자: label — 칩 글
  ///       selected — 고른 칩이면 true
  ///       onTap — 누를 때. null이면 읽기 전용
  ///       small — 작은 칩(글씨 12, 안쪽 여백을 줄인다)이면 true
  ///       height — 칩 높이(기본 43, small이면 쓰지 않는다)
  ///       minWidth — 칩 최소 폭(기본 104, small이면 쓰지 않는다)
  const PickChip({super.key, required this.label, this.selected = false, this.onTap, this.small = false,
    this.height = 43, this.minWidth = 104});
  final String label;
  final bool selected, small;
  final double height, minWidth;
  final VoidCallback? onTap;

  /// 작성: 2026-12-14 09:15 · 박건준
  /// 수정: 2026-12-15 01:22 · 박건준
  /// 함수: build
  /// 목적: 둥근 테두리 칩을 그린다. 글이 길면 한 줄로 줄인다.
  @override
  Widget build(BuildContext context) => Semantics(selected: selected, button: onTap != null, child: Material(
    color: selected ? AppColors.selectedFill : Colors.white,
    shape: RoundedRectangleBorder(borderRadius: AppShapes.r50,
      side: BorderSide(color: selected ? AppColors.primary : AppColors.chipBorder)),
    child: InkWell(borderRadius: AppShapes.r50, onTap: onTap,
      child: ConstrainedBox(constraints: small ? const BoxConstraints()
          : BoxConstraints(minHeight: height, minWidth: minWidth),
        child: Padding(padding: small ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: small ? 12 : 14,
          fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
          color: selected ? AppColors.primary : AppColors.black))))))));
}
