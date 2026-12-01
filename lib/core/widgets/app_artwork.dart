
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
  /// 수정: 2026-12-02 01:14 · 박건준
  /// 변수: home, calendar, records, myPage
  /// 목적: 하단 탭 기본 아이콘 그림. 네 그림 모두 192×192 정사각형이고 둘레
  ///       여백이 비슷하다(12c에서 대표가 다시 맞춤).
  static const home = 'assets/images/nav_home.png';
  static const calendar = 'assets/images/nav_calendar.png'; // 독서일지 탭
  static const records = 'assets/images/nav_records.png'; // 기록 보관소 탭
  static const myPage = 'assets/images/nav_my.png'; // 마이페이지 탭
  /// 작성: 기존 개발팀
  /// 변수: homeActive, recordsActive, myPageActive
  /// 목적: 선택된 탭 아이콘 그림. 따로 둘 때만 넣는 선택 파일이다. 지금은
  ///       파일이 없어 기본 아이콘을 쓴다.
  static const homeActive = 'assets/images/nav_home_active.png';
  // 기록 보관소 탭(선택)
  static const recordsActive = 'assets/images/nav_records_active.png';
  static const myPageActive = 'assets/images/nav_my_active.png'; // 마이페이지 탭(선택)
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
}

/// 작성: 기존 개발팀
/// 클래스: OptionalArtwork
/// 목적: 그림 경로 목록을 앞에서부터 시도해, 처음 읽히는 그림을 보여 준다.
///       모두 실패하면 `fallback`을 그린다. 원본 그림의 색을 덮어쓰지 않는다.
class OptionalArtwork extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: OptionalArtwork
  /// 목적: 대체 그림 위젯을 만든다.
  /// 인자: paths — 시도할 그림 경로(앞이 우선)
  ///       width — 그림 너비(논리 픽셀)
  ///       height — 그림 높이(논리 픽셀)
  ///       fallback — 모든 그림이 실패하면 그릴 위젯
  const OptionalArtwork({super.key, required this.paths,
    required this.width, required this.height, required this.fallback});

  final List<String> paths;
  final double width, height;
  final Widget fallback;

  /// 작성: 기존 개발팀
  /// 함수: _image
  /// 목적: `index`번째 그림을 그리고, 실패하면 다음 그림을 시도한다.
  /// 인자: index — 시도할 경로 순번(0부터)
  /// 반환: 그림 위젯. 경로를 다 쓰면 `fallback`
  Widget _image(int index) {
    if (index >= paths.length) return fallback;
    return Image.asset(paths[index], width: width, height: height,
      fit: BoxFit.contain, excludeFromSemantics: true, gaplessPlayback: true,
      errorBuilder: (_, _, _) => _image(index + 1));
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 정해진 크기 안에 첫 그림부터 시도해 그린다.
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width, height: height, child: _image(0));
}
