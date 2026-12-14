import 'package:flutter/material.dart';

import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 2026-12-08 23:40 · 박건준
/// 변수: kakaoYellow
/// 목적: 카카오 로그인 버튼 바탕색.
/// 근거: 표준 — Kakao Developers 카카오 로그인 디자인 가이드(컨테이너 #FEE500,
///       심볼 검정, 레이블 검정 85%)
const kakaoYellow = Color(0xFFFEE500);

/// 작성: 2026-12-08 23:40 · 박건준
/// 클래스: KakaoSymbol
/// 목적: 카카오 말풍선 심볼. 그림 파일 대신 공식 리소스의 벡터 경로를 그대로
///       그려 어느 화면 밀도에서도 선명하다.
/// 근거: 인용 — Kakao Developers 리소스 다운로드 "카카오 로그인"
///       (`developers.kakao.com/tool/resource/login`, 미리보기
///       `login-simple-ko.svg`의 심볼 경로, 2026-12-08 받음)
class KakaoSymbol extends StatelessWidget {
  /// 작성: 2026-12-08 23:40 · 박건준
  /// 함수: KakaoSymbol
  /// 목적: 심볼을 만든다.
  /// 인자: size — 심볼 너비(논리 픽셀). 높이는 원본 비율을 따른다
  const KakaoSymbol({super.key, this.size = 18});
  final double size;

  /// 작성: 2026-12-08 23:40 · 박건준
  /// 함수: build
  /// 목적: 원본 비율(12.96×12.96) 칸에 심볼을 그린다.
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(
    size: Size(size, size * _KakaoSymbolPainter.height / _KakaoSymbolPainter.width),
    painter: const _KakaoSymbolPainter()));
}

/// 작성: 2026-12-08 23:40 · 박건준
/// 클래스: _KakaoSymbolPainter
/// 목적: 공식 SVG 경로(`m33.501 16.5225c…z`)를 옮겨 그린다. 원본 좌표에서
///       심볼 왼쪽 위(27.0225, 16.5225)를 원점으로 옮겼다.
class _KakaoSymbolPainter extends CustomPainter {
  /// 작성: 2026-12-08 23:40 · 박건준
  /// 함수: _KakaoSymbolPainter
  /// 목적: 그리기 도구를 만든다.
  const _KakaoSymbolPainter();

  /// 작성: 2026-12-08 23:40 · 박건준
  /// 변수: width, height
  /// 목적: 원본 심볼 크기(SVG 단위).
  static const width = 12.9571, height = 12.9555;

  /// 작성: 2026-12-08 23:40 · 박건준
  /// 함수: paint
  /// 목적: 칸 크기에 맞춰 늘린 뒤 심볼 경로를 칠한다.
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / width, size.height / height);
    final path = Path()
      ..moveTo(6.4785, 0)
      ..relativeCubicTo(-3.5788, 0, -6.4785, 2.4812, -6.4785, 5.5416)
      ..relativeCubicTo(0, 1.9671, 1.1994, 3.6955, 3.0067, 4.6782)
      ..relativeLineTo(-0.6111, 2.469)
      ..relativeCubicTo(-0.0227, 0.0737, -0.0049, 0.1527, 0.0438, 0.2071)
      ..relativeCubicTo(0.0356, 0.0386, 0.0842, 0.0596, 0.1312, 0.0596)
      ..relativeCubicTo(0.0406, 0, 0.0811, -0.014, 0.1151, -0.0439)
      ..relativeLineTo(2.6258, -1.9197)
      ..relativeCubicTo(0.3777, 0.0579, 0.7667, 0.0895, 1.1654, 0.0895)
      ..relativeCubicTo(3.5773, 0, 6.4786, -2.4813, 6.4786, -5.5416)
      // SVG `s`: 앞 곡선의 둘째 조절점을 끝점 기준으로 뒤집은 점이 첫 조절점
      ..relativeCubicTo(0, -3.0603, -2.8997, -5.5398, -6.477, -5.5398)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF000000));
  }

  /// 작성: 2026-12-08 23:40 · 박건준
  /// 함수: shouldRepaint
  /// 목적: 모양이 고정이라 다시 그리지 않는다.
  @override
  bool shouldRepaint(covariant _KakaoSymbolPainter oldDelegate) => false;
}

/// 작성: 2026-12-08 23:40 · 박건준
/// 클래스: SocialLoginButton
/// 목적: 간편 로그인 버튼 한 줄(왼쪽 로고 + 가운데 글). 반경 10, 테두리
///       `#DCDCDC`, 글씨 regular.
/// 근거: 기획 — 피그마 수정안 3장 "간편 로그인". 표준 — 카카오 로그인 디자인
///       가이드(노란 바탕·검정 심볼), Google 로그인 브랜딩 가이드(흰 바탕·
///       공식 "G" 로고)
class SocialLoginButton extends StatelessWidget {
  /// 작성: 2026-12-08 23:40 · 박건준
  /// 함수: SocialLoginButton
  /// 목적: 버튼을 만든다.
  /// 인자: label — 버튼 글
  ///       logo — 왼쪽 로고
  ///       background — 바탕색
  ///       onPressed — 누를 때. null이면 꺼진 버튼
  const SocialLoginButton({super.key, required this.label, required this.logo,
    required this.background, required this.onPressed});
  final String label;
  final Widget logo;
  final Color background;
  final VoidCallback? onPressed;

  /// 작성: 2026-12-08 23:40 · 박건준
  /// 수정: 2026-12-15 02:05 · 박건준
  /// 함수: build
  /// 목적: 높이 53·반경 9.5 버튼을 그린다(피그마 배치값 표 "간편 로그인",
  ///       15g). 꺼지면 흐리게 보인다.
  @override
  Widget build(BuildContext context) => Opacity(opacity: onPressed == null ? .6 : 1,
    child: Material(color: background, shape: const RoundedRectangleBorder(
        borderRadius: AppShapes.loginRadius, side: BorderSide(color: AppColors.buttonBorder)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onPressed, child: SizedBox(height: 53, child: Stack(children: [
        Positioned(left: 18, top: 0, bottom: 0, child: Center(child: logo)),
        Center(child: Text(label, style: const TextStyle(fontSize: 14,
          fontWeight: FontWeight.w400, color: Color(0xD9000000)))),
      ])))));
}
