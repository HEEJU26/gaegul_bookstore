import 'package:flutter/material.dart';
import 'app_colors.dart';

/// 작성: 2026-11-29 15:00 · 박건준
/// 클래스: AppShapes
/// 목적: 모서리 반경, 그림자, 주 버튼 모양을 모은 곳.
/// 근거: 피그마 확인값 — 주 버튼 높이 53, 반경 30, 그림자 y4·흐림5·검정 20%
///       (`docs/design/피그마_디자인_분석.md` 2장). 반경은 기존 코드에서 많이
///       쓰던 값(12·16·18·24·999)이다.
abstract final class AppShapes {
  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: radiusSmall, radiusMedium, radiusCard, radiusLarge, radiusPill
  /// 목적: 모서리 반경. `BorderRadius`로 바로 쓴다.
  static const radiusSmall = BorderRadius.all(Radius.circular(12)); // 작은 칩·썸네일
  static const radiusMedium = BorderRadius.all(Radius.circular(16)); // 입력창
  static const radiusCard = BorderRadius.all(Radius.circular(18)); // 카드
  static const radiusLarge = BorderRadius.all(Radius.circular(24)); // 큰 카드·시트
  static const radiusPill = BorderRadius.all(Radius.circular(999)); // 알약 모양

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: buttonHeight, buttonRadius
  /// 목적: 주 버튼 크기 값.
  static const buttonHeight = 53.0; // 주 버튼 높이(피그마)
  static const buttonRadius = BorderRadius.all(Radius.circular(30)); // 주 버튼 반경

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: buttonShadow
  /// 목적: 주 버튼 그림자. 아래로 4, 흐림 5, 검정 20%.
  static const buttonShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 4), blurRadius: 5),
  ];

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 함수: primaryButton
  /// 목적: 주 버튼 모양(높이 53, 반경 30)을 `ButtonStyle`로 돌려준다.
  ///       그림자는 `ButtonStyle`의 elevation 그림자와 모양이 달라
  ///       `buttonShadow`를 감싼 `DecoratedBox`로 따로 그린다.
  /// 인자: background — 버튼 바탕색. 기본은 주색
  ///       foreground — 글자·아이콘 색. 기본은 흰색
  /// 반환: `FilledButton.style` 등에 넣을 모양
  static ButtonStyle primaryButton({Color background = AppColors.primary,
      Color foreground = Colors.white}) => FilledButton.styleFrom(
    backgroundColor: background, foregroundColor: foreground,
    minimumSize: const Size.fromHeight(buttonHeight),
    shape: const RoundedRectangleBorder(borderRadius: buttonRadius),
    elevation: 0);
}
