import 'package:flutter/material.dart';

import '../design/app_shapes.dart';
import '../design/app_text.dart';

/// 작성: 2026-12-15 16:09 · 박건준
/// 클래스: AppBarTitle
/// 목적: 화면 위 가운데 제목. 피그마 제목 글자 높이(y 71.0~83.7)에 맞게
///       글자만 위로 옮겨 그린다. 자리(앱 바 높이)는 그대로라 아래 내용은
///       움직이지 않는다(15k).
///       - 앱 바 안: `toolbarHeight`(기본 56)의 가운데에서
///         `AppShapes.appBarTitleCenter`까지 올린다(56이면 4.3, 54면 3.3)
///       - 앱 바가 아닌 머리말(탭 첫 화면): `lift`로 올릴 만큼을 직접 준다
/// 근거: 기획 — 15k 프롬프트 2장 "앱 바 제목 위치"
class AppBarTitle extends StatelessWidget {
  /// 작성: 2026-12-15 16:09 · 박건준
  /// 함수: AppBarTitle
  /// 목적: 제목을 만든다.
  /// 인자: text — 제목 글
  ///       style — 글자 모양(기본 `AppText.appBarTitle`)
  ///       toolbarHeight — 제목을 가운데 두는 칸 높이(앱 바 높이)
  ///       lift — 올릴 거리. 주면 toolbarHeight 대신 쓴다
  const AppBarTitle(this.text, {super.key, this.style = AppText.appBarTitle,
    this.toolbarHeight = kToolbarHeight, this.lift});

  final String text;
  final TextStyle style;
  final double toolbarHeight;
  final double? lift;

  /// 작성: 2026-12-15 16:09 · 박건준
  /// 함수: build
  /// 목적: 제목 글을 올릴 거리만큼 위로 옮겨 그린다.
  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, -(lift ?? toolbarHeight / 2 - AppShapes.appBarTitleCenter)),
    child: Text(text, style: style));
}
