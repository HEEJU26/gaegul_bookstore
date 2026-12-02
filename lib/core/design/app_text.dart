import 'package:flutter/material.dart';

/// 작성: 2026-11-29 15:00 · 박건준
/// 클래스: AppText
/// 목적: 글꼴 이름과 자주 쓰는 글자 스타일(제목·본문·보조·버튼)을 모은 곳.
///       색은 넣지 않는다. 화면이 `copyWith(color: ...)`로 정한다.
/// 근거: 결정(2026-11-27) — 글꼴은 지금 앱 글꼴(기기 기본)을 그대로 쓴다.
///       크기·굵기는 기존 코드에서 많이 쓰던 값이다(본문 13·12·11,
///       굵기 w700).
abstract final class AppText {
  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: fontFamily
  /// 목적: 앱 글꼴 이름. null이면 기기 기본 글꼴이다. 글꼴을 바꿀 때는
  ///       이 값과 `pubspec.yaml`의 `fonts`만 고친다.
  static const String? fontFamily = null;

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
