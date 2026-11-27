import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 작성: 기존 개발팀
/// 변수: _paper, _green, _ink
/// 목적: 첫 책 안내 화면 색.
const _paper = Color(0xFFF8F5ED); // 바탕
const _green = Color(0xFF566B3F); // 강조(카드·버튼)
const _ink = Color(0xFF493D2D); // 글자

/// 작성: 기존 개발팀
/// 클래스: FirstBookHome
/// 목적: 서재에 책이 하나도 없을 때의 홈. 빈 책장 그림과 첫 책 꽂기 버튼,
///       책 골라 주기·책 없이 이야기하기 링크를 보여 준다. 로그인한 사용자의
///       서재 구독이 빈 결과를 받은 뒤에만 보인다. 책 등록과 대화는 기존 화면
///       흐름을 그대로 쓴다.
class FirstBookHome extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: FirstBookHome
  /// 목적: 첫 책 안내 화면을 만든다.
  /// 인자: name — 닉네임. 비면 "독서 친구"
  ///       today — 오늘 날짜(인사말에 쓴다)
  ///       onRegister — 첫 책 꽂기를 누르면 부른다
  ///       onRecommend — "골라 줄게"를 누르면 부른다
  ///       onChat — "책 없이 이야기하기"를 누르면 부른다. 최종기획서에서 삭제
  ///       결정(03단계 제거 예정)
  ///       openingChat — 책 없는 대화를 여는 중이면 true(버튼을 막는다)
  const FirstBookHome({super.key, required this.name, required this.today,
    required this.onRegister, required this.onRecommend, required this.onChat,
    this.openingChat = false});

  final String name;
  final DateTime today;
  final VoidCallback onRegister, onRecommend, onChat;
  final bool openingChat;

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 날짜·인사말, 빈 책장 그림, 첫 책 꽂기 카드, 아래 링크 두 개를
  ///       그린다. 가로 폭은 400까지만 쓴다.
  @override
  Widget build(BuildContext context) {
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final nickname = name.trim().isEmpty ? '독서 친구' : name.trim();
    return ColoredBox(color: _paper, child: LayoutBuilder(
      builder: (context, bounds) {
        final contentWidth = math.min(bounds.maxWidth, 440.0);
        final shelfWidth = math.min(230.0, (contentWidth - 40) * .68);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${today.month}월 ${today.day}일 ${weekdays[today.weekday - 1]}요일 · 개굴책방',
                style: const TextStyle(fontSize: 11, height: 1.4, color: _ink)),
              const SizedBox(height: 5),
              Text('$nickname님, 반가워!\n첫 책을 꽂아 볼까?',
                style: const TextStyle(fontSize: 24, height: 1.35,
                  fontWeight: FontWeight.w500, color: _ink)),
              const SizedBox(height: 20),
              // 빈 책장 그림과 그 위로 고개를 내민 개굴이
              Center(child: Semantics(label: '첫 책을 기다리는 빈 책장', image: true,
                child: ExcludeSemantics(child: SizedBox(
                  width: shelfWidth, height: shelfWidth * 1.2,
                  child: Stack(fit: StackFit.expand, children: [
                    Align(alignment: Alignment.topCenter, child: Image.asset(
                      'assets/images/frog_peek.png', width: shelfWidth * .46,
                      height: shelfWidth * .28, fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox.shrink())),
                    const CustomPaint(painter: _EmptyShelfPainter()),
                  ]),
                )))),
              const SizedBox(height: 4),
              // 첫 책 꽂기 카드
              Container(width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                decoration: BoxDecoration(color: _green,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: const [BoxShadow(color: Color(0x22566B3F),
                    blurRadius: 20, offset: Offset(0, 10))]),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('첫 칸에 꽂을 책은 뭐야?',
                    style: TextStyle(fontSize: 18, height: 1.3,
                      fontWeight: FontWeight.w800, color: Color(0xFFFCFAEF))),
                  const SizedBox(height: 6),
                  const Text('읽다 만 책이어도 괜찮아. 읽은 데까지만 이야기할게.',
                    style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFFF4F1D9))),
                  const SizedBox(height: 14),
                  SizedBox(width: double.infinity, child: FilledButton.icon(
                    onPressed: openingChat ? null : onRegister,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFAF7E5), foregroundColor: _green,
                      disabledBackgroundColor: const Color(0xFFE0E1CD),
                      minimumSize: const Size(0, 48), elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: const StadiumBorder()),
                    icon: const Icon(Icons.add, size: 19),
                    label: const Text('첫 책 꽂기', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  )),
                ]),
              ),
              const SizedBox(height: 12),
              // 아래 링크: 책 골라 주기, 책 없이 이야기하기
              Row(children: [
                Expanded(flex: 6, child: TextButton(
                  onPressed: openingChat ? null : onRecommend,
                  style: TextButton.styleFrom(foregroundColor: _green,
                    minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
                  child: const Text('읽을 책이 없어? 골라 줄게 ›', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, height: 1.5, fontWeight: FontWeight.w600)))),
                Container(width: 1, height: 12, color: const Color(0xFFE4DCCB)),
                Expanded(flex: 4, child: TextButton(
                  onPressed: openingChat ? null : onChat,
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFF8E7D66),
                    minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
                  child: Text(openingChat ? '대화 여는 중…' : '책 없이 이야기하기',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, height: 1.5,
                      decoration: TextDecoration.underline)))),
              ]),
              if (openingChat) Semantics(liveRegion: true,
                label: '개굴이와 대화를 준비하고 있어요',
                child: const LinearProgressIndicator(minHeight: 2, color: _green)),
            ]),
          )),
        );
      },
    ));
  }
}

/// 작성: 기존 개발팀
/// 클래스: _EmptyShelfPainter
/// 목적: 빈 책장 그림을 해상도와 상관없이 직접 그린다. 환영 화면 시안의
///       책장 모양을 따른다.
class _EmptyShelfPainter extends CustomPainter {
  /// 작성: 기존 개발팀
  /// 함수: _EmptyShelfPainter
  /// 목적: 책장 그리개를 만든다.
  const _EmptyShelfPainter();

  /// 작성: 기존 개발팀
  /// 함수: paint
  /// 목적: 220×264 기준 좌표로 책장 틀, 안쪽, 선반 두 줄, 첫 칸의 점선 책과
  ///       + 표시를 그리고 실제 크기에 맞게 늘린다.
  /// 인자: canvas — 그릴 곳
  ///       size — 실제 크기
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 220, size.height / 264);
    final edge = Paint()..color = const Color(0xFF816D50)
      ..style = PaintingStyle.stroke..strokeWidth = 2.4;
    final outline = Path()
      ..moveTo(22, 260)..lineTo(22, 88)
      ..quadraticBezierTo(22, 50, 58, 50)
      ..lineTo(162, 50)..quadraticBezierTo(198, 50, 198, 88)
      ..lineTo(198, 260)..close();
    canvas.drawPath(outline, Paint()..color = const Color(0xFFDCCBA6));
    canvas.drawPath(outline, edge);
    final inside = RRect.fromRectAndRadius(
      const Rect.fromLTRB(35, 72, 185, 255), const Radius.circular(6));
    canvas.drawRRect(inside, Paint()..color = const Color(0xFFBDA47C));
    canvas.drawRRect(inside, edge..strokeWidth = 1.8);
    for (final y in [130.0, 191.0]) {
      final rail = Rect.fromLTWH(35, y, 150, 6);
      canvas.drawRect(rail, Paint()..color = const Color(0xFFDCCBA6));
      canvas.drawRect(rail, edge..strokeWidth = 1.4);
    }
    // 첫 칸에 꽂을 책 자리: 점선 테두리와 + 표시
    final ghost = Paint()..color = const Color(0xFFFBF8E9)
      ..style = PaintingStyle.stroke..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final ghostPath = Path()..addRRect(RRect.fromRectAndRadius(
      const Rect.fromLTWH(45, 84, 19, 44), const Radius.circular(2)));
    for (final metric in ghostPath.computeMetrics()) {
      for (var offset = 0.0; offset < metric.length; offset += 7) {
        canvas.drawPath(metric.extractPath(offset, math.min(offset + 3, metric.length)), ghost);
      }
    }
    canvas.drawLine(const Offset(48, 106), const Offset(61, 106), ghost);
    canvas.drawLine(const Offset(54.5, 99.5), const Offset(54.5, 112.5), ghost);
    canvas.restore();
  }

  /// 작성: 기존 개발팀
  /// 함수: shouldRepaint
  /// 목적: 모양이 바뀌지 않으므로 다시 그리지 않는다.
  /// 인자: oldDelegate — 이전 그리개
  /// 반환: 항상 false
  @override
  bool shouldRepaint(covariant _EmptyShelfPainter oldDelegate) => false;
}
