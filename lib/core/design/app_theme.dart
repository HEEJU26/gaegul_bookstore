import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_shapes.dart';
import 'app_text.dart';

/// 작성: 2026-11-29 15:00 · 박건준
/// 클래스: AppTheme
/// 목적: `AppColors`·`AppText`·`AppShapes` 값을 묶은 앱 테마.
///       `main.dart`의 `BookApp`이 쓴다.
abstract final class AppTheme {
  /// 작성: 2026-11-29 15:00 · 박건준
  /// 수정: 2026-12-15 03:30 · 박건준
  /// 함수: light
  /// 목적: 밝은 테마를 만든다.
  ///       - 바탕: `AppColors.background`
  ///       - 색 묶음: 주색에서 만든 Material 3 색. 바탕은 `background`
  ///       - 글자: 기존 앱처럼 `inkBrown`
  ///       - 입력창: 흰 바탕, 반경 16
  ///       - 기본 뒤로 가기 그림: <(`Icons.chevron_left`). `leading`을 정하지
  ///         않은 화면(라이선스 화면 등)도 Android 기본 ← 대신 <를 쓴다(15b)
  ///       - 앱 바 제목: `AppText.appBarTitle`(15 medium 주색, 15g)
  ///       - 아래 시트 손잡이: 70×4 `#AFAFAF`(피그마 배치값 표, 15g)
  /// 반환: `MaterialApp.theme`에 넣을 테마
  static ThemeData light() => ThemeData(
    useMaterial3: true,
    fontFamily: AppText.fontFamily,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      surface: AppColors.background,
    ),
    textTheme: ThemeData.light().textTheme.apply(
      fontFamily: AppText.fontFamily,
      bodyColor: AppColors.inkBrown,
      displayColor: AppColors.inkBrown,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.inkBrown,
      titleTextStyle: AppText.appBarTitle,
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (context) => const Icon(Icons.chevron_left),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      dragHandleColor: AppColors.sheetHandle,
      dragHandleSize: Size(70, 4),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: AppShapes.radiusMedium),
    ),
  );
}
