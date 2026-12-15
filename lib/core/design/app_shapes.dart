import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text.dart';

/// 작성: 2026-11-29 15:00 · 박건준
/// 수정: 2026-12-09 11:39 · 박건준
/// 클래스: AppShapes
/// 목적: 모서리 반경, 그림자, 주 버튼 모양을 모은 곳.
/// 근거: 피그마 확인값 — 주 버튼 높이 53, 반경 30, 그림자 y4·흐림5·검정 20%
///       (03단계 피그마 분석). 2026-12 수정안 반경 10·15·20·40·50과 그림자
///       세 가지(`docs/design/피그마_수정안_2026-12.md` 2·3장). 그 밖의
///       반경은 기존 코드에서 많이 쓰던 값(12·16·18·24·999)이다.
abstract final class AppShapes {
  /// 작성: 2026-11-29 15:00 · 박건준
  /// 변수: radiusSmall, radiusMedium, radiusCard, radiusLarge, radiusPill
  /// 목적: 모서리 반경. `BorderRadius`로 바로 쓴다.
  static const radiusSmall = BorderRadius.all(Radius.circular(12)); // 작은 칩·썸네일
  static const radiusMedium = BorderRadius.all(Radius.circular(16)); // 입력창
  static const radiusCard = BorderRadius.all(Radius.circular(18)); // 카드
  static const radiusLarge = BorderRadius.all(Radius.circular(24)); // 큰 카드·시트
  static const radiusPill = BorderRadius.all(Radius.circular(999)); // 알약 모양

  /// 작성: 2026-12-08 23:22 · 박건준
  /// 변수: r10, r15, r20, r40, r50
  /// 목적: 2026-12 수정안 반경. 숫자가 피그마 값이다.
  /// 근거: 기획 — 피그마 수정안 3·4·8장
  static const r10 = BorderRadius.all(Radius.circular(10)); // 로그인 버튼·분야 칸
  static const r15 = BorderRadius.all(Radius.circular(15)); // 가입·정보 수정 버튼
  static const r20 = BorderRadius.all(Radius.circular(20)); // 읽는 중 카드
  static const r40 = BorderRadius.all(Radius.circular(40)); // 닉네임 입력칸
  static const r50 = BorderRadius.all(Radius.circular(50)); // 감정·성별 칩

  /// 작성: 2026-12-08 23:22 · 박건준
  /// 변수: softShadow
  /// 목적: 돋보기 버튼·도서 추천 버튼 그림자(아래 2, 흐림 4, 검정 15%).
  /// 근거: 기획 — 피그마 수정안 2장
  static const softShadow = [
    BoxShadow(color: Color(0x26000000), offset: Offset(0, 2), blurRadius: 4),
  ];

  /// 작성: 2026-12-08 23:22 · 박건준
  /// 변수: bookShadow
  /// 목적: 선반 위 책 그림자(오른쪽 3, 아래 2, 흐림 6, 검정 20%).
  /// 근거: 기획 — 피그마 수정안 3장 "취향 결과"
  static const bookShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(3, 2), blurRadius: 6),
  ];

  /// 작성: 2026-12-08 23:22 · 박건준
  /// 변수: shelfShadow
  /// 목적: 흰 선반 그림자(아래 7, 흐림 5, 검정 20%).
  /// 근거: 기획 — 피그마 수정안 3장 "취향 결과"
  static const shelfShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 7), blurRadius: 5),
  ];

  /// 작성: 2026-12-15 16:09 · 박건준
  /// 변수: appBarTitleCenter
  /// 목적: 앱 바 제목 글줄의 세로 가운데가 상태 표시줄 아래에서 떨어진 거리.
  ///       피그마 제목 글자는 모든 화면에서 y 71.0~83.7(상태 표시줄 54)이라
  ///       글줄 가운데가 54 + 23.7이다. `AppBarTitle`이 앱 바 높이에 따라
  ///       제목을 이 높이로 올린다(15k).
  /// 근거: 기획 — 15k 프롬프트 2장 "앱 바 제목 위치"
  static const appBarTitleCenter = 23.7;

  /// 작성: 2026-12-15 01:21 · 박건준
  /// 변수: mainButtonHeight
  /// 목적: 피그마 주 버튼(349×56, 반경 15, `#98AB78`) 높이. 가입·책 등록·
  ///       이야기·정보 수정의 아래 버튼이 모두 이 모양이다.
  /// 근거: 기획 — 피그마 배치값 표 "Rectangle 931"·"Rectangle 3"(15g)
  static const mainButtonHeight = 56.0;

  /// 작성: 2026-12-15 01:21 · 박건준
  /// 변수: coverRadius, shelfCoverRadius, loginRadius, tileRadius, panelRadius
  /// 목적: 피그마 배치값 표에 자주 나오는 반경(15g). 숫자가 피그마 값이다.
  /// 근거: 기획 — 피그마 배치값 표(`docs/design/피그마_배치값_2026-12.md`)
  static const coverRadius = BorderRadius.all(Radius.circular(3)); // 표지
  // 책장·시트 표지
  static const shelfCoverRadius = BorderRadius.all(Radius.circular(5));
  // 로그인 버튼·분야 칸
  static const loginRadius = BorderRadius.all(Radius.circular(9.5));
  // 카드·칸·이야기 카드
  static const tileRadius = BorderRadius.all(Radius.circular(14.5));
  // 마이페이지 카드·입력칸
  static const panelRadius = BorderRadius.all(Radius.circular(19.5));

  /// 작성: 2026-12-15 01:21 · 박건준
  /// 변수: readingCardShadow, talkButtonShadow, coverShadow, shelfCoverShadow
  /// 목적: 피그마 배치값 표의 그림자 중 홈·표지 것(X·Y·흐림·검정 불투명도, 15g).
  /// 근거: 기획 — 피그마 배치값 표의 "그림자 영역" 줄
  // 읽는 중 카드(3·3·5·15%)
  static const readingCardShadow = [
    BoxShadow(color: Color(0x26000000), offset: Offset(3, 3), blurRadius: 5),
  ];
  // 개굴이와 이야기하기 버튼(0·4·5·25%)
  static const talkButtonShadow = [
    BoxShadow(color: Color(0x40000000), offset: Offset(0, 4), blurRadius: 5),
  ];
  // 시작 시트·대화 머리 표지(2·4·6·20%)
  static const coverShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(2, 4), blurRadius: 6),
  ];
  // 홈 책장 표지(1·3·8·20%)
  static const shelfCoverShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(1, 3), blurRadius: 8),
  ];

  /// 작성: 2026-12-15 01:21 · 박건준
  /// 변수: liftShadow, chipShadow, toneCardShadow, storyCardShadow
  /// 목적: 피그마 배치값 표의 그림자 중 상자·칩·카드 것(15g).
  /// 근거: 기획 — 피그마 배치값 표의 "그림자 영역" 줄
  // 취향 결과 상자·시트 표지(0·3·5·20%)
  static const liftShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 3), blurRadius: 5),
  ];
  // 도서 추천 버튼·책 칩·보관소 표지(0·2·4·20%)
  static const chipShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(0, 2), blurRadius: 4),
  ];
  // 개굴이 고르기 카드(0·4·8·15%)
  static const toneCardShadow = [
    BoxShadow(color: Color(0x26000000), offset: Offset(0, 4), blurRadius: 8),
  ];
  // 하루 카드(2·4·8·20%)
  static const storyCardShadow = [
    BoxShadow(color: Color(0x33000000), offset: Offset(2, 4), blurRadius: 8),
  ];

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

  /// 작성: 2026-12-09 11:39 · 박건준
  /// 수정: 2026-12-15 01:21 · 박건준
  /// 함수: softButton
  /// 목적: 가입·이야기 화면의 연한 주색 버튼 모양(높이 56, 반경 15, 흰 글씨
  ///       16 medium. 15g에서 피그마 값 표대로 글씨 15→16, 높이 50→56). 막힌
  ///       상태는 바탕을 반투명으로 둔다.
  /// 반환: `FilledButton.style` 등에 넣을 모양
  /// 근거: 기획 — 피그마 수정안 2장, 캡처 15·16 "개굴이랑 이야기하기"
  static ButtonStyle softButton() => FilledButton.styleFrom(
    backgroundColor: AppColors.softButton, foregroundColor: Colors.white,
    disabledBackgroundColor: AppColors.softButton.withValues(alpha: .5),
    disabledForegroundColor: Colors.white, minimumSize: const Size.fromHeight(mainButtonHeight),
    shape: const RoundedRectangleBorder(borderRadius: r15), elevation: 0,
    textStyle: const TextStyle(fontFamily: AppText.fontFamily, fontSize: 16, fontWeight: FontWeight.w500));
}
