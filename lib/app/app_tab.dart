import 'package:flutter/material.dart';
import '../core/widgets/app_artwork.dart';

/// 작성: 2026-11-29 15:05 · 박건준
/// 수정: 2026-12-09 11:35 · 박건준
/// 클래스: AppTab
/// 목적: 하단 탭 목록. 선언 순서가 화면 왼쪽부터의 탭 순서다. 탭을 더하거나
///       빼거나 순서를 바꿀 때는 이 목록만 고친다(`AppBottomBar`·`AppShell`이
///       이 목록을 따른다).
/// 근거: 결정(2026-11-27) — 하단 탭 4개(홈·달력·기록 보관소·마이페이지).
///       12c: 달력 탭 이름을 "독서일지"로(코드 이름 `calendar`는 그대로)
///       12f: 피그마 수정안 아이콘. 그림 크기는 피그마 크기(4배 그림 ÷ 4)
enum AppTab {
  home('홈', AppArtwork.home, AppArtwork.homeActive, Icons.home_outlined, Size(22.5, 23.5)),
  calendar('독서일지', AppArtwork.calendar, null, Icons.calendar_month_outlined, Size(22.5, 25)),
  records('기록 보관소', AppArtwork.records, null, Icons.menu_book_outlined, Size(27.5, 20)),
  myPage('마이페이지', AppArtwork.myPage, AppArtwork.myPageActive, null, Size(26, 19.5));

  /// 작성: 2026-11-29 15:05 · 박건준
  /// 함수: AppTab
  /// 목적: 탭 하나의 이름과 그림을 정한다.
  /// 인자: label — 탭 이름
  ///       artwork — 보통 그림 경로. 그림이 없으면 null
  ///       activeArtwork — 선택된 그림 경로. 없으면 null(보통 그림을 주색으로
  ///         칠한다)
  ///       icon — 그림 파일이 없을 때 쓸 기본 아이콘. null이면 개굴이 얼굴
  ///       artworkSize — 28×28 칸 가운데 그릴 그림 크기
  const AppTab(this.label, this.artwork, this.activeArtwork, this.icon, this.artworkSize);
  final String label;
  final String? artwork, activeArtwork;
  final IconData? icon;
  final Size artworkSize;
}
