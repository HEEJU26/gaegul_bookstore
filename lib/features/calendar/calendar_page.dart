import 'package:flutter/material.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';

/// 작성: 2026-11-29 15:05 · 박건준
/// 클래스: CalendarPage
/// 목적: 달력 탭. 지금은 기록이 쌓일 자리를 알리는 빈 화면만 있다.
/// 근거: 결정(2026-11-27) — 달력은 피그마에 디자인이 없어 디자인 기초 값으로
///       빈 상태만 만든다. 달력 내용은 10단계에서 만든다
/// 미구현: 날짜별 기록 표시(10단계)
class CalendarPage extends StatelessWidget {
  /// 작성: 2026-11-29 15:05 · 박건준
  /// 함수: CalendarPage
  /// 목적: 달력 탭 화면을 만든다.
  const CalendarPage({super.key});

  /// 작성: 2026-11-29 15:05 · 박건준
  /// 함수: build
  /// 목적: 화면 제목과 가운데 개굴이 그림·안내 문구를 그린다. 그림 파일이
  ///       없으면 아이콘으로 대신한다.
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
        child: Text('달력', style: AppText.title.copyWith(color: AppColors.ink))),
      Expanded(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/images/frog_reading.png', width: 140, height: 140,
            fit: BoxFit.contain, excludeFromSemantics: true,
            errorBuilder: (_, _, _) =>
              const Icon(Icons.pets_outlined, size: 72, color: AppColors.sage)),
          const SizedBox(height: 20),
          Text('아직 쌓인 기록이 없어', textAlign: TextAlign.center,
            style: AppText.subtitle.copyWith(color: AppColors.ink)),
          const SizedBox(height: 8),
          Text('오늘 읽은 책을 개굴이와 이야기하면 여기에 기록이 쌓여.',
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: AppColors.muted)),
        ]),
      ))),
    ])),
  );
}
