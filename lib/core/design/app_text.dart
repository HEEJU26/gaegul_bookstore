import 'package:flutter/material.dart';

/// 작성: 2026-11-29 15:00 · 박건준
/// 수정: 2026-12-08 23:20 · 박건준
/// 클래스: AppText
/// 목적: 글꼴 이름과 자주 쓰는 글자 스타일(제목·본문·보조·버튼)을 모은 곳.
///       색은 넣지 않는다. 화면이 `copyWith(color: ...)`로 정한다.
/// 근거: 기획 — 피그마 수정안 D1(2026-12-08). 본문은 Pretendard(400·500·
///       600·700), 스플래시 로고만 Gaegu. 크기는 기존 코드에서 많이 쓰던
///       값이다(본문 13·12·11)
abstract final class AppText {
  /// 작성: 2026-11-29 15:00 · 박건준
  /// 수정: 2026-12-08 23:20 · 박건준
  /// 변수: fontFamily
  /// 목적: 앱 본문 글꼴 이름. `pubspec.yaml`의 `fonts`에 등록한 이름과 같다.
  ///       테마(`AppTheme.light`)가 이 값을 쓰므로 화면의 `TextStyle`은 글꼴을
  ///       따로 정하지 않는다.
  static const String fontFamily = 'Pretendard';

  /// 작성: 2026-12-08 23:20 · 박건준
  /// 변수: logoFontFamily
  /// 목적: 스플래시 로고 '개굴책방' 글꼴 이름(손글씨 Gaegu).
  /// 근거: 기획 — 피그마 수정안 D1, 3장 "스플래시"
  static const String logoFontFamily = 'Gaegu';

  /// 작성: 2026-12-08 23:20 · 박건준
  /// 변수: licenseAssets
  /// 목적: 앱 라이선스 화면에 등록할 글꼴 라이선스(OFL) 파일. 글꼴 이름 →
  ///       에셋 경로.
  /// 근거: 표준 — SIL Open Font License 1.1, 글꼴과 함께 라이선스를 배포한다
  static const licenseAssets = {
    'Pretendard': 'assets/fonts/pretendard/OFL.txt',
    'Gaegu': 'assets/fonts/gaegu/OFL.txt',
  };

  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: title, subtitle, body, small, caption, button
  /// 목적: 자주 쓰는 글자 스타일.
  static const title = TextStyle(fontFamily: fontFamily, fontSize: 18,
    fontWeight: FontWeight.w700, height: 1.3); // 화면 제목·인사말
  static const subtitle = TextStyle(fontFamily: fontFamily, fontSize: 15,
    fontWeight: FontWeight.w700, height: 1.4); // 카드 제목
  static const body = TextStyle(fontFamily: fontFamily, fontSize: 13,
    height: 1.5); // 본문
  static const small = TextStyle(fontFamily: fontFamily, fontSize: 12,
    height: 1.5); // 작은 본문·안내
  static const caption = TextStyle(fontFamily: fontFamily, fontSize: 11,
    height: 1.4); // 보조 글자·날짜
  static const button = TextStyle(fontFamily: fontFamily, fontSize: 15,
    fontWeight: FontWeight.w700); // 주 버튼 글자
}
