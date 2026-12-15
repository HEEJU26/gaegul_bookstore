import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/store/flow_screens_test.dart' as flow;

/// 작성: 2026-12-15 02:04 · 박건준
/// 수정: 2026-12-15 15:36 · 박건준
/// 함수: main
/// 목적: 주요 화면 20장면(가입 감정·관심 분야·성별·연령대·취향 결과, 홈, 시작
///       시트(새 이야기 고름), 책 화면, 개굴이 고르기, 대화(하단 탭), 키보드가
///       올라온 대화(키보드 300, 15j), 하루
///       카드 위·아래, 독서일지 달력·시트·그날 이야기, 기록 보관소 두 탭,
///       마이페이지, 내 정보 수정, 약관 및 정책(15i), 취향 저격, 오늘의
///       메뉴)을 폰 폭 5가지 × 높이 2가지와 넓은 화면(폭 800)에서, 글자 배율 1.0·1.3으로 띄워
///       넘침이 없는지 확인한다. 넓은 화면은 앱 내용 폭이 480 이하인지도 본다. 화면은 화면
///       모음(`tool/store/flow_screens_test.dart`)과 같은 예시 데이터로
///       띄우고 그림은 쓰지 않는다(15g).
/// 근거: 기획 — 15g 프롬프트 1장 "반응형 기준"·3장 "반응형 테스트", 15h
///       프롬프트 5장(탭 있는 대화, 새 하루 카드, 시작 시트, 연령대 한 줄 4개),
///       15j 프롬프트 3장(키보드 300)
void main() {
  const scenes = {
    '7 요즘 감정', '8 관심 분야', '9 성별·연령대', '11 취향 결과', '3 책을 꽂은 홈',
    '1 오늘은 어떤 이야기를 할까요', '2 책 화면', '3 개굴이 고르기', '6 대화', '13 키보드 올라옴', '3 내 정보 수정',
    '10 하루 카드', '11 하루 카드 아래쪽([이야기 수정하기] [이야기 저장하기])',
    '1·2·3 달력, 여러 권 읽은 날 시트, 그날 이야기', '1 책장', '2 이야기', '1·2 마이페이지', '4 약관 및 정책',
    '2·3·4·5 취향 저격 불러오는 중, 취향 저격과 추천 이유', '6·7·8·9 오늘의 메뉴 고르기·로딩·결과·결과 아래쪽',
  };
  final sizes = [
    for (final width in [360.0, 393.0, 402.0, 412.0, 430.0])
      for (final height in [640.0, 874.0]) Size(width, height),
    const Size(800, 874),
  ];
  for (final size in sizes) {
    for (final text in [1.0, 1.3]) {
      group('${size.width.toInt()}×${size.height.toInt()} 글자 $text', () => flow.registerFlowScreens(
        flow.FlowConfig(size: size, textScale: text, outRoot: null, only: scenes)));
    }
  }
}
