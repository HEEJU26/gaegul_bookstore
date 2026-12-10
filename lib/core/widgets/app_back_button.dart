import 'package:flutter/material.dart';

/// 작성: 2026-12-10 15:02 · 박건준
/// 함수: appBackButton
/// 목적: 앱 바 뒤로 가기 버튼(<). 화면을 닫을 수 없으면(첫 화면·탭 화면)
///       null이라 아무것도 그리지 않는다. `Navigator.maybePop`이라 화면의
///       나가기 확인(`PopScope`)을 거친다.
/// 인자: context — 앱 바가 있는 화면의 context
/// 반환: `AppBar.leading`에 넣을 버튼, 닫을 수 없으면 null
/// 근거: 기획 — 피그마 수정안 캡처 10·13(뒤로 가기는 <). 15b
Widget? appBackButton(BuildContext context) => Navigator.canPop(context)
    ? IconButton(tooltip: '뒤로', icon: const Icon(Icons.chevron_left),
        onPressed: () => Navigator.maybePop(context))
    : null;
