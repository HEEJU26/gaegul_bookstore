import 'package:flutter/material.dart';

/// 작성: 2026-11-29 15:00 · 박건준
/// 클래스: AppColors
/// 목적: 앱 전체 색을 역할 이름으로 모은 곳. 화면 파일은 색 값을 직접 쓰지
///       않고 여기 이름을 쓴다.
///       - 같은 역할인데 파일마다 조금씩 다르던 값은 하나로 합쳤다
///       - 합치면 화면이 크게 달라지는 색은 따로 남겼다(`accentGreen`,
///         `sageLight`, `inkGreen` 등)
/// 근거: 피그마 확인값 — 배경 `#FAF6EF`, 주색 `#576B41`
///       (`docs/design/피그마_디자인_분석.md` 2장). 그 밖의 값은 기존 코드에서
///       가장 많이 쓰던 값이다. 합친 내역은 `docs/dev/reports/03_결과.md` 2장
abstract final class AppColors {
  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: background, surface
  /// 목적: 바탕 색. 화면 바탕과 그 위 카드 바탕.
  static const background = Color(0xFFFAF6EF); // 화면 바탕(피그마)
  static const surface = Color(0xFFFFFEFA); // 카드·입력 바탕

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: primary, primaryDeep, primarySoft, accentGreen, sage, sageLight
  /// 목적: 초록 계열. 주색은 주 버튼·읽는 중 카드에 쓴다.
  static const primary = Color(0xFF576B41); // 주색(피그마)
  static const primaryDeep = Color(0xFF3A5230); // 주색 위 진한 글자·눌린 상태
  static const primarySoft = Color(0xFFEEF3E2); // 고른 칩·연한 초록 바탕
  static const accentGreen = Color(0xFF5E7D45); // 대화·레시피 화면의 선명한 초록
  static const sage = Color(0xFF98AA7D); // 보조 초록(진행 막대·아이콘·새싹)
  static const sageLight = Color(0xFFA8BA7B); // 로그인·가입 확인 화면의 연두

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: ink, inkDeep, inkGreen, inkBrown, muted, mutedGreen
  /// 목적: 글자 색. 갈색 계열과 대화·이야기 화면의 초록빛 회색 계열이 있다.
  static const ink = Color(0xFF493D2D); // 기본 글자(홈·보관소·마이페이지)
  static const inkDeep = Color(0xFF3A332B); // 진한 글자(레시피·추천)
  static const inkGreen = Color(0xFF414237); // 대화·이야기 카드 글자
  static const inkBrown = Color(0xFF6B553F); // 밝은 갈색 글자(로그인·가입·창)
  static const muted = Color(0xFF8A7F6A); // 보조 글자(갈색 계열)
  static const mutedGreen = Color(0xFF8C8D7C); // 보조 글자(대화·이야기)

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: line, lineGreen
  /// 목적: 테두리·구분선 색.
  static const line = Color(0xFFE5DCCB); // 카드 테두리(갈색 계열)
  static const lineGreen = Color(0xFFDFDDD4); // 테두리(대화·추천)

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: danger, dangerText, shadow
  /// 목적: 위험 동작 색과 기본 그림자 색.
  static const danger = Color(0xFFE34B40); // 탈퇴 같은 위험 동작
  static const dangerText = Color(0xFFB45745); // 삭제·오류 글자
  static const shadow = Color(0x22000000); // 카드 그림자(검정 13%)
}
