import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';

/// 작성: 2026-12-08 23:45 · 박건준
/// 클래스: WoodShelf
/// 목적: 나무 책장 틀(위가 둥근 바깥 틀, 안쪽 판, 위로 고개를 내민
///       `frog_peek`). 칸과 책은 `child`가 그린다. 기록 보관소 책장과 책이
///       없을 때의 홈 빈 책장이 같은 그림을 쓴다.
/// 근거: 기획 — 12e 프롬프트 3-3 "빈 나무 책장(기록 보관소 책장 그림을 다시
///       쓴다)"
class WoodShelf extends StatelessWidget {
  /// 작성: 2026-12-08 23:45 · 박건준
  /// 함수: WoodShelf
  /// 목적: 책장 틀을 만든다.
  /// 인자: child — 안쪽 판에 들어갈 칸들
  ///       frogWidth — 개굴이 그림 너비(높이는 너비의 0.57배)
  const WoodShelf({super.key, required this.child, this.frogWidth = 96});
  final Widget child;
  final double frogWidth;

  /// 작성: 2026-12-08 23:45 · 박건준
  /// 변수: frame, frameEdge, inner, innerEdge, rail
  /// 목적: 바깥 틀·안쪽 판·선반 띠 색(12c 이전 책장 그림과 같다).
  static const frame = Color(0xFFD6C2A0), frameEdge = Color(0xFF847357),
    inner = Color(0xFFB7A17C), innerEdge = Color(0xFF917C58), rail = Color(0xFFE3D1AF);

  /// 작성: 2026-12-08 23:45 · 박건준
  /// 함수: build
  /// 목적: 개굴이 그림을 위에 두고, 그 아래쪽 절반부터 틀을 겹쳐 그린다.
  @override
  Widget build(BuildContext context) {
    final frogHeight = frogWidth * 55 / 96;
    return Stack(children: [
      Positioned(top: 0, left: 0, right: 0, child: Align(alignment: Alignment.topCenter,
        child: Image.asset('assets/images/frog_peek.png', width: frogWidth, height: frogHeight,
          fit: BoxFit.contain, excludeFromSemantics: true))),
      Padding(padding: EdgeInsets.only(top: frogHeight * 46 / 55), child: Container(
        padding: const EdgeInsets.fromLTRB(11, 15, 11, 13),
        decoration: BoxDecoration(color: frame,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(40), bottom: Radius.circular(12)),
          border: Border.all(color: frameEdge, width: 2),
          boxShadow: const [BoxShadow(color: AppColors.shadow, blurRadius: 7, offset: Offset(0, 4))]),
        child: Container(clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: inner,
            border: Border.all(color: innerEdge, width: 1),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24), bottom: Radius.circular(4))),
          child: child),
      )),
    ]);
  }
}
