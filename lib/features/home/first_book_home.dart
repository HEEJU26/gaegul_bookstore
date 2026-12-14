import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../archive/wood_shelf.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-08 23:55 · 박건준
/// 클래스: FirstBookHome
/// 목적: 서재에 책이 하나도 없을 때의 홈. 위에서 아래로 '개굴책방' 로고와
///       "○○님, 첫 책을 등록해 주세요!", 빈 나무 책장(첫 칸에 점선 책 자리),
///       초록 카드 "첫 칸에 꽂을 책은 뭔가요?" + [+ 책 등록하기], 도서 추천
///       링크. 로그인한 사용자의 서재 구독이 빈 결과를 받은 뒤에만 보인다.
///       가입의 첫 책 단계를 12e에서 빼고 이 화면이 대신한다.
///       기준 화면(360×740)에서는 스크롤 없이 다 보이고, 높이가 모자라면 책장만
///       작아진 뒤 바깥 스크롤 하나로 움직인다(트리 모양은 같다).
/// 근거: 기획 — 피그마 수정안 D3·4장 "홈(책 없음)"(캡처 09 오른쪽)
class FirstBookHome extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-08 23:55 · 박건준
  /// 함수: FirstBookHome
  /// 목적: 첫 책 안내 화면을 만든다.
  /// 인자: name — 닉네임. 비면 "독서 친구"
  ///       onRegister — [+ 책 등록하기]를 누르면 부른다
  ///       onRecommend — "추천해드릴게요"를 누르면 부른다(도서 추천 시트)
  const FirstBookHome({super.key, required this.name, required this.onRegister,
    required this.onRecommend});

  final String name;
  final VoidCallback onRegister, onRecommend;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 03:05 · 박건준
  /// 함수: build
  /// 목적: 로고·인사말, 빈 책장, 첫 책 카드, 추천 링크를 그린다. 가로 폭은
  ///       400까지만 쓴다.
  /// 식: 책장 칸 높이 = clamp((화면 높이 − 나머지 약 460) ÷ 3 − 18, 34, 62).
  ///     나머지는 15g에서 글자를 피그마 값으로 키워 435에서 460으로 늘렸다
  @override
  Widget build(BuildContext context) {
    final nickname = name.trim().isEmpty ? '독서 친구' : name.trim();
    return ColoredBox(color: AppColors.background, child: LayoutBuilder(
      builder: (context, bounds) {
        final row = ((bounds.maxHeight - 540) / 3 - 18).clamp(34.0, 62.0);
        return SingleChildScrollView(
          key: const ValueKey('first-book-scroll'),
          padding: const EdgeInsets.fromLTRB(15, 12, 15, 14),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // 글은 화면 왼쪽 21(카드는 15)에서 시작한다(피그마 배치값 표 "첫 책 꽂기")
              const Padding(padding: EdgeInsets.only(left: 6), child: Text('개굴책방', style: TextStyle(fontSize: 20,
                height: 1.4, fontWeight: FontWeight.w600, color: AppColors.primary))),
              const SizedBox(height: 30),
              // 닉네임만 20 굵게, 나머지는 18 medium(피그마 글자값 표 "첫 책 꽂기")
              Padding(padding: const EdgeInsets.only(left: 6), child: Text.rich(TextSpan(children: [
                TextSpan(text: nickname, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const TextSpan(text: '님,\n첫 책을 등록해 주세요!'),
              ]), style: const TextStyle(fontSize: 18, height: 1.45,
                  fontWeight: FontWeight.w500, color: AppColors.black))),
              const SizedBox(height: 40),
              // 빈 나무 책장(기록 보관소와 같은 틀)
              Center(child: Semantics(label: '첫 책을 기다리는 빈 책장', image: true,
                child: ExcludeSemantics(child: SizedBox(
                  width: math.min(204.0, row * 3.3 + 20),
                  child: WoodShelf(frogWidth: row * 1.45, child: Column(mainAxisSize: MainAxisSize.min,
                    children: [for (var i = 0; i < 3; i++) _compartment(row, first: i == 0, last: i == 2)])))))),
              const SizedBox(height: 30),
              // 첫 책 카드(373×185, 반경 30, 그림자 3·3·5·15%)
              Container(
                padding: const EdgeInsets.fromLTRB(30, 30, 30, 18),
                decoration: const BoxDecoration(color: AppColors.primary,
                  borderRadius: BorderRadius.all(Radius.circular(30)), boxShadow: AppShapes.readingCardShadow),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('첫 칸에 꽂을 책은 뭔가요?',
                    style: TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w600, color: Colors.white)),
                  const SizedBox(height: 6),
                  const Text('읽다 만 책이어도 괜찮아요!\n읽은 데까지만 이야기해요.',
                    style: TextStyle(fontSize: 11, height: 1.5, color: Colors.white)),
                  const SizedBox(height: 20),
                  // 책 등록 버튼(312×49, 반경 24.5, 바탕 #FAF6EF, 그림자 0·4·5·25%)
                  DecoratedBox(decoration: const BoxDecoration(borderRadius: AppShapes.radiusPill,
                    boxShadow: AppShapes.talkButtonShadow),
                  child: SizedBox(width: double.infinity, child: FilledButton(
                    key: const ValueKey('first-book-register'), onPressed: onRegister,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.background, foregroundColor: AppColors.black,
                      minimumSize: const Size(0, 49), elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      shape: const StadiumBorder()),
                    child: const Text('+ 책 등록하기', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ))),
                ]),
              ),
              const SizedBox(height: 12),
              // 아래 링크: 도서 추천 시트
              Center(child: TextButton(
                key: const ValueKey('first-book-recommend'), onPressed: onRecommend,
                style: TextButton.styleFrom(foregroundColor: AppColors.black,
                  minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 4)),
                child: const Text('읽고 있는 책이 없나요? 추천해드릴게요 ›', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, height: 1.5, fontWeight: FontWeight.w500)))),
            ]),
          )),
        );
      },
    ));
  }

  /// 작성: 2026-12-08 23:55 · 박건준
  /// 함수: _compartment
  /// 목적: 빈 책장 한 칸. 아래에 선반 띠를 깔고, 첫 칸에는 점선 책 자리와 +
  ///       표시를 그린다.
  /// 인자: height — 칸 안쪽 높이
  ///       first — 첫 칸이면 true
  ///       last — 마지막 칸이면 true(선반 띠 없음)
  Widget _compartment(double height, {required bool first, required bool last}) => Container(
    width: double.infinity, height: height + 12 + (last ? 0 : 7),
    padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
    decoration: last ? null
      : const BoxDecoration(border: Border(bottom: BorderSide(color: WoodShelf.rail, width: 7))),
    alignment: Alignment.bottomLeft,
    child: first ? CustomPaint(size: Size(height * .45, height * .95), painter: const _GhostBookPainter()) : null,
  );
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-08 23:55 · 박건준
/// 클래스: _GhostBookPainter
/// 목적: 첫 칸에 꽂을 책 자리(점선 테두리와 + 표시)를 크기와 상관없이 그린다.
///       12e 전에는 빈 책장 전체를 직접 그렸고, 지금은 이 자리만 남았다.
class _GhostBookPainter extends CustomPainter {
  /// 작성: 기존 개발팀
  /// 함수: _GhostBookPainter
  /// 목적: 그리개를 만든다.
  const _GhostBookPainter();

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-08 23:55 · 박건준
  /// 함수: paint
  /// 목적: 크림색 점선 둥근 사각형과 가운데 + 표시를 그린다.
  /// 인자: canvas — 그릴 곳
  ///       size — 실제 크기
  @override
  void paint(Canvas canvas, Size size) {
    final ghost = Paint()..color = const Color(0xFFFBF8E9)
      ..style = PaintingStyle.stroke..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final path = Path()..addRRect(RRect.fromRectAndRadius(
      Offset.zero & size, const Radius.circular(2)));
    for (final metric in path.computeMetrics()) {
      for (var offset = 0.0; offset < metric.length; offset += 6) {
        canvas.drawPath(metric.extractPath(offset, math.min(offset + 3, metric.length)), ghost);
      }
    }
    final c = size.center(Offset.zero);
    final arm = size.width * .32;
    canvas.drawLine(c - Offset(arm, 0), c + Offset(arm, 0), ghost);
    canvas.drawLine(c - Offset(0, arm), c + Offset(0, arm), ghost);
  }

  /// 작성: 기존 개발팀
  /// 함수: shouldRepaint
  /// 목적: 모양이 바뀌지 않으므로 다시 그리지 않는다.
  /// 인자: oldDelegate — 이전 그리개
  /// 반환: 항상 false
  @override
  bool shouldRepaint(covariant _GhostBookPainter oldDelegate) => false;
}
