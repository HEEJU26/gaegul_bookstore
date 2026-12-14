import 'package:flutter/material.dart';
import 'app_colors.dart';

/// 작성: 2026-12-15 01:19 · 박건준
/// 클래스: DesignScale
/// 목적: 반응형 기준(15g). 피그마는 폭 402 한 장이라, 화면 폭에 맞춘 배율
///       `s`로 피그마 값을 늘리거나 줄여 여러 폰에서 같은 비율로 보이게 한다.
///       - 앱 전체는 `DesignScaleFrame`이 `s`배로 그린다. 그래서 화면 코드는
///         피그마 값(글자·여백·반경·그림 크기)을 그대로 쓰면 `피그마 값 × s`로
///         보인다. 화면마다 따로 배율을 계산하지 않는다
///       - 틀 밖에서 그리는 것(예: 테스트에서 따로 띄운 화면)이 배율을 알아야
///         하면 `scaleFor`·`dp`를 쓴다
/// 근거: 기획 — 15g 프롬프트 1장 "반응형 기준", 피그마 수정안 D19
abstract final class DesignScale {
  /// 작성: 2026-12-15 01:19 · 박건준
  /// 변수: figmaWidth, minScale, maxScale
  /// 목적: 배율 기준. 폭 402에서 1이고, 0.88(폭 약 354)~1.10(폭 약 442)
  ///       사이로 묶는다.
  static const figmaWidth = 402.0; // 피그마 화면 폭
  static const minScale = .88; // 가장 작은 배율
  static const maxScale = 1.10; // 가장 큰 배율(넓은 화면도 여기서 멈춘다)

  /// 작성: 2026-12-15 01:19 · 박건준
  /// 변수: maxTextScale
  /// 목적: 시스템 글자 크기 설정을 따르는 최대 배율. 그보다 크게 정해도
  ///       1.3배로 묶는다.
  static const maxTextScale = 1.3;

  /// 작성: 2026-12-15 01:19 · 박건준
  /// 변수: wideWidth, contentMaxWidth
  /// 목적: 넓은 화면(접는 폰 펼침·태블릿) 기준. 배율을 적용한 폭이 600
  ///       이상이면 내용을 폭 480으로 가운데 두고 바탕은 화면 전체에 깐다.
  static const wideWidth = 600.0; // 넓은 화면으로 보는 폭
  static const contentMaxWidth = 480.0; // 넓은 화면의 내용 최대 폭

  /// 작성: 2026-12-15 01:19 · 박건준
  /// 함수: scaleFor
  /// 목적: 화면 폭에 맞는 배율 `s`를 구한다.
  /// 인자: width — 화면 폭(논리 픽셀)
  /// 반환: 0.88~1.10 사이 배율
  /// 식: s = (폭 ÷ 402)를 0.88~1.10으로 묶은 값
  static double scaleFor(double width) => (width / figmaWidth).clamp(minScale, maxScale).toDouble();

  /// 작성: 2026-12-15 01:19 · 박건준
  /// 함수: dp
  /// 목적: 피그마 값을 배율에 맞춘 값으로 바꾼다. `DesignScaleFrame` 안의
  ///       화면은 틀이 한 번에 곱하므로 쓰지 않는다.
  /// 인자: value — 피그마 값
  ///       scale — 배율 `s`(`scaleFor`)
  /// 반환: 화면에 쓸 값
  static double dp(double value, double scale) => value * scale;
}

/// 작성: 2026-12-15 01:19 · 박건준
/// 클래스: DesignScaleFrame
/// 목적: 앱 전체를 반응형 기준대로 그리는 틀. `MaterialApp.builder`에서 한 번
///       감싼다.
///       - 화면 폭으로 배율 `s`를 구하고, 안쪽 화면에는 폭 `화면 폭 ÷ s`(폰
///         폭 354~442에서는 402)의 캔버스를 주어 `s`배로 그린다. 상태 표시줄
///         ·키보드 자리(`MediaQuery`의 여백)도 같은 배율로 나눈다
///       - 시스템 글자 크기는 1.3배까지만 따른다
///       - 안쪽 폭이 600 이상이면 내용을 폭 480으로 가운데 두고 양옆은 화면
///         바탕색으로 채운다
///       - 높이는 정하지 않는다. 짧은 폰은 각 화면의 바깥 스크롤이 맡는다
class DesignScaleFrame extends StatelessWidget {
  /// 작성: 2026-12-15 01:19 · 박건준
  /// 함수: DesignScaleFrame
  /// 목적: 틀을 만든다.
  /// 인자: child — 감쌀 앱 화면(`MaterialApp.builder`의 child)
  const DesignScaleFrame({super.key, required this.child});
  final Widget? child;

  /// 작성: 2026-12-15 01:19 · 박건준
  /// 함수: build
  /// 목적: 배율을 구해 안쪽 캔버스 크기와 `MediaQuery`를 바꾸고 `s`배로
  ///       늘려 그린다. `FittedBox`는 눌린 자리도 같은 배율로 바꿔 준다.
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final media = MediaQuery.of(context);
    final outer = bounds.biggest.isFinite ? bounds.biggest : media.size;
    if (outer.isEmpty) return child ?? const SizedBox.shrink();
    final scale = DesignScale.scaleFor(outer.width);
    final canvas = Size(outer.width / scale, outer.height / scale);
    final wide = canvas.width >= DesignScale.wideWidth;
    final contentWidth = wide ? DesignScale.contentMaxWidth : canvas.width;
    final inner = media.copyWith(
      size: Size(contentWidth, canvas.height),
      devicePixelRatio: media.devicePixelRatio * scale,
      padding: media.padding / scale,
      viewPadding: media.viewPadding / scale,
      viewInsets: media.viewInsets / scale,
      systemGestureInsets: media.systemGestureInsets / scale,
      textScaler: media.textScaler.clamp(maxScaleFactor: DesignScale.maxTextScale));
    Widget content = MediaQuery(data: inner, child: child ?? const SizedBox.shrink());
    if (wide) {
      content = ColoredBox(color: AppColors.background, child: Center(
        child: SizedBox(width: contentWidth, height: canvas.height, child: content)));
    }
    return FittedBox(fit: BoxFit.fill, alignment: Alignment.topLeft,
      child: SizedBox(width: canvas.width, height: canvas.height, child: content));
  });
}
