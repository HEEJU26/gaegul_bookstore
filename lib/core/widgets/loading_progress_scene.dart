import 'package:flutter/material.dart';
import '../design/app_colors.dart';

/// 작성: 2026-12-14 03:05 · 박건준
/// 수정: 2026-12-15 01:47 · 박건준
/// 변수: loadingTrackColor
/// 목적: 로딩 진행 막대 바탕색(옅은 베이지).
/// 근거: 기획 — 피그마 "이야기 9"·"취향분석 로딩중"(캡처 23·24), 배치값 표
///       `#E6E0D0`(15g)
const loadingTrackColor = AppColors.sand;

/// 작성: 2026-12-14 03:05 · 박건준
/// 수정: 2026-12-15 01:47 · 박건준
/// 변수: loadingFillColor
/// 목적: 로딩 진행 막대 채움색(연두).
/// 근거: 기획 — 피그마 "이야기 9"·"취향분석 로딩중"(캡처 23·24), 배치값 표
///       `#C8D3A6`(15g)
const loadingFillColor = Color(0xFFC8D3A6);

/// 작성: 2026-12-14 03:05 · 박건준
/// 수정: 2026-12-14 09:10 · 박건준
/// 클래스: LoadingProgressScene
/// 목적: 기다리는 동안 보이는 막대형 로딩 화면(15d). 가운데 두 줄 제목 →
///       가로 진행 막대 → 작은 회색 안내 순서이고 개굴이 그림은 없다.
///       이야기 정리 중(하루 카드·책 카드)과 가입 취향 분석 중, 오늘의 메뉴·
///       취향 저격 목록·대화 준비(15e)가 같이 쓴다.
///       - 막대는 `value`가 바뀌면 지금 값에서 새 값까지 부드럽게 움직인다
///       - 단계 정보가 없는 기다림은 `LoadingProgressScene.waiting`(천천히
///         90%까지, 끝나면 끝까지 채운 뒤 `onFinished`)
///       - `compact`는 화면 일부(목록 자리)에 넣는 작은 꼴이다. 제목 없이
///         막대와 안내만 둘 수 있다
///       세로 위치는 부르는 쪽이 정한다(높이를 차지하지 않는 열이다).
/// 근거: 기획 — 피그마 수정안 D13(로딩 화면 막대형)·D16, 댓글 #31·#32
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
  ///       compact — 화면 일부에 넣는 작은 꼴이면 true(15e)
  const LoadingProgressScene({super.key, required this.title, required this.message, required this.value,
    this.duration = const Duration(milliseconds: 600), this.curve = Curves.easeInOut, this.semanticsLabel,
    this.onEnd, this.compact = false});

  /// 작성: 2026-12-14 09:10 · 박건준
  /// 함수: LoadingProgressScene.waiting
  /// 목적: 단계 정보 없이 결과를 기다리는 로딩을 만든다. 막대는 60초 동안
  ///       점점 느리게 90%까지 차고, `done`이 되면 0.4초에 끝까지 채운 뒤
  ///       `onFinished`를 부른다(가입 취향 분석·오늘의 메뉴·취향 저격 목록·
  ///       대화 준비).
  /// 인자: title — 가운데 제목(compact면 빈 글이어도 된다)
  ///       message — 막대 아래 안내
  ///       done — 결과가 왔으면 true
  ///       onFinished — 끝까지 채운 뒤 부를 일(결과를 보인다)
  ///       compact — 화면 일부에 넣는 작은 꼴이면 true
  ///       semanticsLabel — 화면 읽기에 알릴 글. null이면 안내 글
  const LoadingProgressScene.waiting({super.key, required this.title, required this.message, required bool done,
    VoidCallback? onFinished, this.compact = false, this.semanticsLabel})
    : value = done ? 1 : .9,
      duration = done ? const Duration(milliseconds: 400) : const Duration(seconds: 60),
      curve = done ? Curves.easeOut : Curves.easeOutCubic,
      onEnd = done ? onFinished : null;

  final String title, message;
  final double value;
  final Duration duration;
  final Curve curve;
  final String? semanticsLabel;
  final VoidCallback? onEnd;
  final bool compact;

  /// 작성: 2026-12-14 03:05 · 박건준
  /// 수정: 2026-12-15 01:47 · 박건준
  /// 함수: build
  /// 목적: 제목·막대·안내를 가운데 정렬로 그린다. 안내는 바뀔 때마다 화면
  ///       읽기에 알린다(`liveRegion`). compact면 위아래 여백을 두고 제목
  ///       (있으면 15)과 막대 사이를 좁힌다. 글자 값은 피그마 글자값 표
  ///       "취향분석 로딩중"·"이야기 9"(제목 24 medium 검정, 안내 14 medium
  ///       `#737373`, 15g)다. 막대는 265×13 r6.5(배치값 표 "이야기 9", 작은
  ///       꼴은 높이 8)다.
  @override
  Widget build(BuildContext context) => Padding(padding: compact
      ? const EdgeInsets.symmetric(horizontal: 8, vertical: 32) : const EdgeInsets.symmetric(horizontal: 32),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (title.isNotEmpty) ...[
        Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: compact ? 15 : 24, height: 1.45,
          fontWeight: FontWeight.w500, color: AppColors.black)),
        SizedBox(height: compact ? 18 : 72),
      ],
      Padding(padding: EdgeInsets.symmetric(horizontal: compact ? 24 : 36.5), child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()), duration: duration, curve: curve, onEnd: onEnd,
        builder: (context, v, _) => ClipRRect(borderRadius: BorderRadius.circular(compact ? 4 : 6.5),
          child: SizedBox(height: compact ? 8 : 13,
          child: LinearProgressIndicator(key: const ValueKey('loading-progress-bar'), value: v,
            backgroundColor: loadingTrackColor, color: loadingFillColor, minHeight: compact ? 8 : 13))))),
      const SizedBox(height: 16),
      Semantics(liveRegion: true, label: semanticsLabel ?? message, child: ExcludeSemantics(
        child: Text(message, key: const ValueKey('loading-progress-message'), textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.grayLoading)))),
    ]));
}
