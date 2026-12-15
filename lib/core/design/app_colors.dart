import 'package:flutter/material.dart';

/// 작성: 2026-11-29 15:00 · 박건준
/// 수정: 2026-12-15 01:23 · 박건준
/// 클래스: AppColors
/// 목적: 앱 전체 색을 역할 이름으로 모은 곳. 화면 파일은 색 값을 직접 쓰지
///       않고 여기 이름을 쓴다.
///       - 같은 역할인데 파일마다 조금씩 다르던 값은 하나로 합쳤다
///       - 합치면 화면이 크게 달라지는 색은 따로 남겼다(`accentGreen`,
///         `sageLight`, `inkGreen` 등)
/// 근거: 피그마 확인값 — 배경 `#FAF6EF`, 주색 `#576B41`, 2026-12 수정안 값
///       (`docs/design/피그마_수정안_2026-12.md` 2·3장), 피그마 글자값 표
///       (`docs/design/피그마_글자값_2026-12.md`, 15g). 그 밖의 값은 기존
///       코드에서 가장 많이 쓰던 값이다. 합친 내역은
///       `docs/dev/reports/03_결과.md` 2장
abstract final class AppColors {
  /// 작성: 2026-11-29 15:00 · 박건준
  /// 수정: 2026-12-14 23:20 · 박건준
  /// 변수: background, surface
  /// 목적: 바탕 색. 화면 바탕과 그 위 카드 바탕. 카드 바탕은 15g에서 피그마
  ///       도형 색 `#FEFBF7`로 맞췄다(전 `#FFFEFA`).
  static const background = Color(0xFFFAF6EF); // 화면 바탕(피그마)
  static const surface = Color(0xFFFEFBF7); // 카드·입력 바탕(피그마)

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

  /// 작성: 2026-12-08 23:22 · 박건준
  /// 변수: black, charcoal, gray, grayLight, graySoft, grayDeep, skip,
  ///       progress, nicknameText
  /// 목적: 2026-12 수정안의 무채색 글자 색. 디자이너가 `ffffff`로 적은 검정
  ///       글자는 `black`이다.
  /// 근거: 기획 — 피그마 수정안 0·2·3장
  static const black = Color(0xFF000000); // 검정 글자(홈 인사·결과 글씨 등)
  static const charcoal = Color(0xFF2D2D2D); // 짙은 글자(로그인 제목)
  static const gray = Color(0xFF6C6C6C); // 회색 설명(로그인 아래)
  static const grayLight = Color(0xFF808080); // 회색 설명(책 검색 위)
  static const grayDeep = Color(0xFF5B5B5B); // 회색 설명(연구 보관)
  static const graySoft = Color(0xFF9A9A9A); // 입력 힌트·작은 안내
  static const skip = Color(0xFF898989); // "건너뛰기"
  static const progress = Color(0xFF2F2F2F); // 가입 진행선
  static const nicknameText = Color(0xFF374E33); // 닉네임 안내 글

  /// 작성: 2026-12-08 23:22 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 변수: chipBorder, bubbleBorder, cardBorder, buttonBorder,
  ///       selectedFill, pickFill
  ///       softButton, resultCard
  /// 목적: 2026-12 수정안의 칸·테두리 색. 고른 칸은 `selectedFill` 바탕에
  ///       `primary` 1px 테두리다.
  /// 근거: 기획 — 피그마 수정안 2·3장
  static const chipBorder = Color(0xFFA6A6A6); // 감정 칩·분야 칸 테두리
  static const bubbleBorder = Color(0xFF715C54); // 취향 분석 말풍선 테두리
  static const cardBorder = Color(0xFFCACACA); // 취향 결과 성향 카드 테두리
  static const buttonBorder = Color(0xFFDCDCDC); // 로그인 버튼·흰 칸 테두리
  static const selectedFill = Color(0x1246AF52); // 고른 칸 바탕(#46AF52 7%)
  static const pickFill = Color(0x0F46AF52); // 고른 고르기 칩·분야 칸 바탕(6%, 15h)
  static const softButton = Color(0xFF98AB78); // 가입 주 버튼(연한 주색)
  static const resultCard = Color(0xFFEBEFDE); // 취향 결과 성향 카드 바탕

  /// 작성: 2026-12-14 23:20 · 박건준
  /// 변수: tabText, tabIcon, tabActive
  /// 목적: 하단 탭 색. 고른 탭 글씨는 `primary`, 나머지 글씨는 `tabText`다.
  ///       `tabText`는 독서일지 요일 글씨에도 쓴다.
  /// 근거: 기획 — 피그마 글자값 표 "하단 탭"(10, 고른 탭 500 `#576B41`, 나머지
  ///       400 `#968A78`)과 부록 도형 색(아이콘 `#A38A6B`·`#6D824B`)
  static const tabText = Color(0xFF968A78); // 하단 탭 글씨·요일
  static const tabIcon = Color(0xFFA38A6B); // 하단 탭 선 아이콘(나무색)
  static const tabActive = Color(0xFF6D824B); // 고른 탭 아이콘

  /// 작성: 2026-12-14 23:20 · 박건준
  /// 변수: grayAuthor, graySegment, grayNote, grayLoading, grayCaption, chipInk
  /// 목적: 피그마 글자값 표에 여러 화면으로 나오는 회색 글자 색.
  /// 근거: 기획 — 피그마 글자값 표(15g)
  static const grayAuthor = Color(0xFF787878); // 저자·작은 보조 글(책 검색·대화·보관소)
  static const graySegment = Color(0xFF515151); // 고르지 않은 보관소 탭
  static const grayNote = Color(0xFF464646); // 입력 규칙 안내(닉네임)·고른 필터 칩
  static const grayLoading = Color(0xFF737373); // 막대형 로딩 안내
  static const grayCaption = Color(0xFF7B7B7B); // 이야기 카드 머리말 저자·칸 이름
  static const chipInk = Color(0xFF212121); // "N번째 이야기" 칩·보조 버튼 글씨

  /// 작성: 2026-12-15 01:23 · 박건준
  /// 변수: tileBorder, inputBorder, shelfLine, bubbleLine, sheetHandle
  /// 목적: 피그마 배치값 표에 여러 화면으로 나오는 테두리·손잡이 색(15g).
  /// 근거: 기획 — 피그마 배치값 표(`docs/design/피그마_배치값_2026-12.md`)
  static const tileBorder = Color(0xFFC7C7C7); // 약관 상자·시작 시트 칸·성격 바꾸기 칸
  static const inputBorder = Color(0xFF7F7F7F); // 닉네임·정보 수정 입력칸
  static const shelfLine = Color(0xFFBAB1A2); // 빈 책 칸·마이페이지 카드 테두리
  static const bubbleLine = Color(0xFFB9AC99); // 개굴이 말풍선·선택지·고르기 카드
  static const sheetHandle = Color(0xFFAFAFAF); // 아래 시트 손잡이

  /// 작성: 2026-12-15 01:23 · 박건준
  /// 변수: sand, avatarFill, avatarLine, chipGray, searchFill
  /// 목적: 피그마 배치값 표에 여러 화면으로 나오는 바탕 색(15g).
  /// 근거: 기획 — 피그마 배치값 표(`docs/design/피그마_배치값_2026-12.md`)
  static const sand = Color(0xFFE6E0D0); // 막대 바탕·보관소 탭 바탕·친밀도 선
  static const avatarFill = Color(0xFFE8DFCC); // 개굴이 동그라미 바탕
  static const avatarLine = Color(0xFF7E6B64); // 개굴이 동그라미 테두리
  static const chipGray = Color(0xFFEAEAEA); // "N번째 이야기" 칩 바탕
  static const searchFill = Color(0xFFECECEC); // 책 검색칸 바탕

  /// 작성: 2026-12-15 09:46 · 박건준
  /// 변수: settingLine
  /// 목적: 마이페이지 설정 줄·약관 및 정책 줄 사이 선 색(15i).
  /// 근거: 기획 — 피그마 배치값 표 "마이페이지-1"(선 `#E0E0E0`)
  static const settingLine = Color(0xFFE0E0E0);
}
