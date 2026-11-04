
import 'package:flutter/material.dart';

/// PNG 이름을 바꾸려면 이 파일의 경로만 수정하세요.
class AppArtwork {
  AppArtwork._();

  static const home = 'assets/images/nav_home.png';
  static const records = 'assets/images/nav_records.png';
  static const myPage = 'assets/images/nav_my.png';
  // 선택된 모양이 따로 있을 때만 추가하는 선택 사항입니다.
  static const homeActive = 'assets/images/nav_home_active.png';
  static const recordsActive = 'assets/images/nav_records_active.png';
  static const myPageActive = 'assets/images/nav_my_active.png';
  static const archiveFrog = 'assets/images/archive_frog.png';
  static const readingFrog = 'assets/images/frog_reading.png';
}

/// 선택 PNG → 기본 PNG → 기본 그림 순서로 표시합니다.
/// 원본 PNG의 색을 덮어쓰지 않습니다.
class OptionalArtwork extends StatelessWidget {
  const OptionalArtwork({super.key, required this.paths,
    required this.width, required this.height, required this.fallback});

  final List<String> paths;
  final double width, height;
  final Widget fallback;

  Widget _image(int index) {
    if (index >= paths.length) return fallback;
    return Image.asset(paths[index], width: width, height: height,
      fit: BoxFit.contain, excludeFromSemantics: true, gaplessPlayback: true,
      errorBuilder: (_, __, ___) => _image(index + 1));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width, height: height, child: _image(0));
}
