
import 'package:flutter/material.dart';

/// 작성: 기존 개발팀
/// 클래스: AppArtwork
/// 목적: 하단 탭·보관소에서 쓰는 그림 파일 경로 모음. 그림 파일 이름을
///       바꾸면 이 파일의 경로만 고친다.
class AppArtwork {
  /// 작성: 기존 개발팀
  /// 함수: AppArtwork._
  /// 목적: 경로 모음이라 객체를 만들지 못하게 막는다.
  AppArtwork._();

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:35 · 박건준
  /// 변수: home, calendar, records, myPage
  /// 목적: 하단 탭 기본 아이콘 그림(피그마 수정안 선 아이콘, 4배 크기). 12e까지
  ///       쓰던 `nav_*.png`는 `_lowres_backup/`에 있다.
  static const home = 'assets/images/figma_2026-12/tab_home@4x.png';
  // 독서일지 탭
  static const calendar = 'assets/images/figma_2026-12/tab_calendar@4x.png';
  // 기록 보관소 탭
  static const records = 'assets/images/figma_2026-12/tab_records@4x.png';
  // 마이페이지 탭(배경 잡티를 지우고 여백을 자름)
  static const myPage = 'assets/images/figma_2026-12/tab_my@4x.png';
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:35 · 박건준
  /// 변수: homeActive, myPageActive
  /// 목적: 선택된 탭 아이콘 그림(채운 모양). 독서일지·기록 보관소는 따로 그림이
  ///       없어 기본 선 아이콘을 주색으로 칠한다(`AppBottomBar`).
  static const homeActive = 'assets/images/figma_2026-12/tab_home_selected@4x.png';
  // 마이페이지 탭(선택)
  static const myPageActive = 'assets/images/figma_2026-12/tab_my_selected@4x.png';
  /// 작성: 기존 개발팀
  /// 변수: archiveFrog
  /// 목적: 기록 보관소에 쓰는 개굴이 그림. 지금은 파일이 없어 각 화면의
  ///       대체 그림이 보인다.
  static const archiveFrog = 'assets/images/archive_frog.png';
  /// 작성: 기존 개발팀
  /// 변수: readingFrog
  /// 목적: 책 읽는 개굴이 그림.
  static const readingFrog = 'assets/images/frog_reading.png';
  /// 작성: 2026-12-02 00:50 · 박건준
  /// 변수: appIcon, appIconFrog
  /// 목적: 앱 아이콘 그림(D안). `appIcon`은 연두 배경을 포함한 정사각형
  ///       (512px, 모서리는 화면에서 둥글게 자른다), `appIconFrog`는 배경 없이
  ///       책 읽는 개굴이만 있는 그림이다. 원본은 `assets/icon/`에 둔다.
  static const appIcon = 'assets/images/app_icon.png';
  static const appIconFrog = 'assets/images/app_icon_frog.png'; // 배경 없음
  /// 작성: 2026-12-09 11:35 · 박건준
  /// 변수: chatFrog, homeCardFrog, profileFrog, nicknameFrog
  /// 목적: 피그마 수정안 개굴이 그림.
  ///       - chatFrog: 말풍선 옆 대표 캐릭터(포즈 원본에서 3배로 자름)
  ///       - homeCardFrog: 홈 읽는 중 카드 위 개구리
  ///       - profileFrog: 마이페이지·내 정보 수정 기본 프로필
  ///       - nicknameFrog: 닉네임 화면 개구리 두 얼굴
  static const chatFrog = 'assets/images/figma_2026-12/chat_frog@3x.png';
  // 홈 카드
  static const homeCardFrog = 'assets/images/figma_2026-12/home_card_frog@4x.png';
  // 마이페이지 프로필
  static const profileFrog = 'assets/images/figma_2026-12/profile_frog@4x.png';
  // 닉네임 화면
  static const nicknameFrog = 'assets/images/figma_2026-12/nickname_frog_face@4x.png';
  /// 작성: 2026-12-09 11:35 · 박건준
  /// 변수: splashLogo, splashIllustration
  /// 목적: 시작 화면 개구리 두 얼굴(4배)과 방 그림(원본에서 배경을 비우고
  ///       3배 크기로 줄임).
  static const splashLogo = 'assets/images/figma_2026-12/splash_frog_logo@4x.png';
  // 방 그림
  static const splashIllustration = 'assets/images/figma_2026-12/splash_illustration@3x.png';
  /// 작성: 2026-12-15 08:03 · 박건준
  /// 변수: dailyCardFrog, signupEmotionFrog, signupResultFrog, homeRecommendFrog
  /// 목적: 피그마 SVG "대장개구리" 그림을 프레임에 쓰인 대로 잘라낸 개굴이
  ///       (15h, 지우거나 덮어쓰지 않는다).
  ///       - dailyCardFrog: 하루 카드 왼쪽 아래 수첩 든 개굴이(100×104)
  ///       - signupEmotionFrog: 감정 고르기 말풍선 옆 개굴이(68×69)
  ///       - signupResultFrog: 취향 결과 성향 카드의 책 읽는 개굴이(92×87)
  ///       - homeRecommendFrog: 홈 "도서 추천" 카드의 책 든 개굴이(37×39)
  static const dailyCardFrog = 'assets/images/figma_2026-12/daily_card_frog.png';
  // 감정 고르기
  static const signupEmotionFrog = 'assets/images/figma_2026-12/signup_emotion_frog.png';
  // 취향 결과
  static const signupResultFrog = 'assets/images/figma_2026-12/signup_result_frog.png';
  // 홈 도서 추천
  static const homeRecommendFrog = 'assets/images/figma_2026-12/home_recommend_frog.png';
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:35 · 박건준
/// 클래스: OptionalArtwork
/// 목적: 그림 경로 목록을 앞에서부터 시도해, 처음 읽히는 그림을 보여 준다.
///       모두 실패하면 `fallback`을 그린다. `color`를 주면 그림 모양을 그
///       색으로 칠하고, 없으면 원본 색을 그대로 둔다.
class OptionalArtwork extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: OptionalArtwork
  /// 목적: 대체 그림 위젯을 만든다.
  /// 인자: paths — 시도할 그림 경로(앞이 우선)
  ///       width — 그림 너비(논리 픽셀)
  ///       height — 그림 높이(논리 픽셀)
  ///       fallback — 모든 그림이 실패하면 그릴 위젯
  ///       color — 그림을 칠할 색. 없으면 원본 색
  ///       imageSize — 칸 가운데 그릴 그림 크기. 없으면 칸 크기
  const OptionalArtwork({super.key, required this.paths,
    required this.width, required this.height, required this.fallback,
    this.color, this.imageSize});

  final List<String> paths;
  final double width, height;
  final Widget fallback;
  final Color? color;
  final Size? imageSize;

  /// 작성: 기존 개발팀
  /// 함수: _image
  /// 목적: `index`번째 그림을 그리고, 실패하면 다음 그림을 시도한다.
  /// 인자: index — 시도할 경로 순번(0부터)
  /// 반환: 그림 위젯. 경로를 다 쓰면 `fallback`
  Widget _image(int index) {
    if (index >= paths.length) return fallback;
    return Image.asset(paths[index], width: imageSize?.width ?? width,
      height: imageSize?.height ?? height, color: color,
      colorBlendMode: color == null ? null : BlendMode.srcIn,
      fit: BoxFit.contain, excludeFromSemantics: true, gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => _image(index + 1));
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 정해진 크기 안에 첫 그림부터 시도해 그린다.
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width, height: height, child: Center(child: _image(0)));
}
