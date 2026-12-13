import 'package:flutter/material.dart';
import '../design/app_colors.dart';

/// 작성: 2026-12-14 03:05 · 박건준
/// 변수: loadingTrackColor
/// 목적: 로딩 진행 막대 바탕색(옅은 베이지).
/// 근거: 기획 — 피그마 "이야기 9"·"취향분석 로딩중"(캡처 23·24)
const loadingTrackColor = Color(0xFFE6E3D6);

/// 작성: 2026-12-14 03:05 · 박건준
/// 변수: loadingFillColor
/// 목적: 로딩 진행 막대 채움색(연두).
/// 근거: 기획 — 피그마 "이야기 9"·"취향분석 로딩중"(캡처 23·24)
const loadingFillColor = Color(0xFFC9D5A6);

/// 작성: 2026-12-14 03:05 · 박건준
/// 클래스: LoadingProgressScene
/// 목적: 기다리는 동안 보이는 막대형 로딩 화면(15d). 가운데 두 줄 제목 →
///       가로 진행 막대 → 작은 회색 안내 순서이고 개굴이 그림은 없다.
///       이야기 정리 중(하루 카드·책 카드)과 가입 취향 분석 중이 같이 쓴다.
///       막대는 `value`가 바뀌면 지금 값에서 새 값까지 부드럽게 움직인다.
///       세로 위치는 부르는 쪽이 정한다(높이를 차지하지 않는 열이다).
/// 근거: 기획 — 피그마 수정안 D13(로딩 화면 막대형), 댓글 #31·#32
class LoadingProgressScene extends StatelessWidget {
  /// 작성: 2026-12-14 03:05 · 박건준
  /// 함수: LoadingProgressScene
  /// 목적: 막대형 로딩 화면을 만든다.
  /// 인자: title — 가운데 두 줄 제목
  ///       message — 막대 아래 안내(" · · ·"로 끝나는 글)
  ///       value — 막대 채움(0~1)
  ///       duration — 지금 값에서 `value`까지 움직이는 시간
  ///       curve — 움직임 곡선(천천히 차오르게 하려면 감속 곡선)
  ///       semanticsLabel — 화면 읽기에 알릴 글. null이면 안내 글
  ///       onEnd — 막대가 `value`까지 다 움직였을 때 부를 일
  const LoadingProgressScene({super.key, required this.title, required this.message, required this.value,
    this.duration = const Duration(milliseconds: 600), this.curve = Curves.easeInOut, this.semanticsLabel,
    this.onEnd});
  final String title, message;
  final double value;
  final Duration duration;
  final Curve curve;
  final String? semanticsLabel;
  final VoidCallback? onEnd;

  /// 작성: 2026-12-14 03:05 · 박건준
  /// 함수: build
  /// 목적: 제목·막대·안내를 가운데 정렬로 그린다. 안내는 바뀔 때마다 화면
  ///       읽기에 알린다(`liveRegion`).
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 32),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, height: 1.45,
        fontWeight: FontWeight.w600, color: AppColors.black)),
      const SizedBox(height: 72),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()), duration: duration, curve: curve, onEnd: onEnd,
        builder: (context, v, _) => ClipRRect(borderRadius: BorderRadius.circular(4), child: SizedBox(height: 8,
          child: LinearProgressIndicator(key: const ValueKey('loading-progress-bar'), value: v,
            backgroundColor: loadingTrackColor, color: loadingFillColor, minHeight: 8))))),
      const SizedBox(height: 16),
      Semantics(liveRegion: true, label: semanticsLabel ?? message, child: ExcludeSemantics(
        child: Text(message, key: const ValueKey('loading-progress-message'), textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.gray)))),
    ]));
}
