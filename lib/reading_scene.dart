import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'frog_chat_character.dart';
import 'frog_pose_controller.dart';
import 'reply_reveal.dart';

const _wall = Color(0xFFFAF7EF);
const _ink = Color(0xFF6B553F);
const _sage = Color(0xFF98AA7D);

/// 입력창은 키보드 위에 유지하고, 작은 화면의 그림 영역만 스크롤합니다.
class ReadingChatLayout extends StatelessWidget {
  const ReadingChatLayout({super.key, required this.bookTitle,
    required this.reply, required this.composer, this.thinking = false,
    this.finished = false, this.reveal, this.replyId, this.poses});
  final String bookTitle, reply;
  final String? replyId;
  final Widget composer;
  final bool thinking, finished;
  final ReplyRevealController? reveal;
  final FrogPoseController? poses;

  @override
  Widget build(BuildContext context) => ColoredBox(color: _wall,
    child: LayoutBuilder(builder: (context, bounds) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final input = DecoratedBox(decoration: const BoxDecoration(color: _wall),
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 9, 16, 12),
          child: composer));
      final stage = _ChatStage(bookTitle: bookTitle, reply: reply,
        thinking: thinking, reveal: reveal, replyId: replyId ?? reply, poses: poses);
      // 아주 낮은 화면에서 기능과 버튼을 스크롤 할 수 있습니다.
      if (bounds.maxHeight < 155 * scale + 100) {  // 배경 조절 화면 규칙
        // 화면 배경부터 백그라운드까지 조절하기
        // 개구리 클릭 했을때 어떤
        return SingleChildScrollView(child: Column(children: [
          SizedBox(height: 340, child: stage), input]));
      }
      return Column(children: [Expanded(child: stage), input]);
    }));
}

class _ChatStage extends StatelessWidget {
  const _ChatStage({required this.bookTitle, required this.reply,
    required this.replyId, required this.thinking, this.reveal, this.poses});
  final String bookTitle, reply, replyId;
  final bool thinking;
  final ReplyRevealController? reveal;
  final FrogPoseController? poses;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final width = math.min(520.0, bounds.maxWidth);
    final text = thinking ? '음… 네 이야기를 생각하고 있어.' : reply;
    final scaler = MediaQuery.textScalerOf(context);
    const style = TextStyle(fontSize: 14, color: _ink, height: 1.75);
    final measure = TextPainter(text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context), textScaler: scaler)
      ..layout(maxWidth: math.max(40.0, width - 116));
    final bubbleHeight = (measure.height + 46).clamp(98.0, 188.0).toDouble();
    measure.dispose(); //chat oinrotnfo
    //fjnal top maht.max 14.0 bounds.maxHehhtp frof. img
    final top = math.max(14.0, (bounds.maxHeight - 380) * .22);
    final bubbleTop = top + scaler.scale(11) * 1.5 + 16;
    final frogHeight = math.min(250.0, width * .62);
    final frogTop = bubbleTop + bubbleHeight + 16;
    final height = math.max(bounds.maxHeight, frogTop + frogHeight + 25);
    final floorTop = frogTop + frogHeight * .54;
    return SingleChildScrollView(
      key: const ValueKey('chat-scene-scroll'),
      child: SizedBox(height: height, child: Stack(children: [
        Positioned(left: 0, right: 0, top: floorTop, bottom: 0,
          child: const CustomPaint(painter: _WoodFloor())),
        Center(child: SizedBox(width: width, height: height, child: Stack(children: [
          Positioned(top: top, left: 28, right: 28,
            child: Text(bookTitle, maxLines: 1, overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _sage, fontSize: 11, height: 1.5))),
          Positioned(top: bubbleTop, left: 40, right: 40, height: bubbleHeight,
            child: ReadingSpeechBubble(text: text,
              reveal: thinking ? null : reveal)),
          Positioned(top: frogTop, left: (width - frogHeight) / 2,
            width: frogHeight, height: frogHeight,
            child: FrogChatCharacter(replyId: replyId, poses: poses,
              reveal: reveal, thinking: thinking)),
        ]))),
      ])));
  });
}

/// 세 가지 기존 기능과 입력 상태를 같은 카드 안에 둡니다.
class ReadingChatComposer extends StatelessWidget {
  const ReadingChatComposer({super.key, required this.controller,
    required this.enabled, required this.canChat, required this.canCreateReview,
    required this.onSend, required this.onDifferentQuestion,
    required this.onCreateReview, required this.onDirectWrite});
  final TextEditingController controller;
  final bool enabled, canChat, canCreateReview;
  final VoidCallback onSend, onDifferentQuestion, onCreateReview, onDirectWrite;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 5, 6, 3),
    decoration: BoxDecoration(color: const Color(0xFFFFFEF9),
      borderRadius: BorderRadius.circular(19),
      border: Border.all(color: const Color(0xFFE2D7C0)),
      boxShadow: const [BoxShadow(color: Color(0x086B553F), blurRadius: 8,
        offset: Offset(0, 2))]),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: TextField(key: const ValueKey('chat-answer'),
          controller: controller, enabled: enabled && canChat,
          minLines: 1, maxLines: 2, maxLength: 1500,
          style: const TextStyle(fontSize: 13, color: _ink, height: 1.6),
          decoration: const InputDecoration(hintText: '개굴이에게 답장하기',
            counterText: '', isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: InputBorder.none, enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none, disabledBorder: InputBorder.none,
            fillColor: Colors.transparent, filled: true))),
        ValueListenableBuilder<TextEditingValue>(valueListenable: controller,
          builder: (_, value, __) => IconButton(
            key: const ValueKey('chat-send'),
            onPressed: enabled && canChat && value.text.trim().isNotEmpty ? onSend : null,
            tooltip: '답변 보내기',
            icon: const Icon(Icons.send_rounded, size: 21), color: _sage)),
      ]),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 10),
        child: Divider(height: 1, color: Color(0xFFF0EBDD))),
      Wrap(alignment: WrapAlignment.center, children: [
        TextButton(onPressed: enabled && canChat ? onDifferentQuestion : null,
          child: const Text('다른 질문', style: TextStyle(fontSize: 11))),
        TextButton(onPressed: enabled && canCreateReview ? onCreateReview : null,
          child: const Text('독후감 만들기', style: TextStyle(fontSize: 11))),
        TextButton(onPressed: enabled ? onDirectWrite : null,
          child: const Text('직접 작성', style: TextStyle(fontSize: 11))),
      ]),
    ]));
}

class ReadingSpeechBubble extends StatelessWidget {
  const ReadingSpeechBubble({super.key, required this.text, this.reveal});
  final String text;
  final ReplyRevealController? reveal;
  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true,
    child: CustomPaint(painter: const _SpeechBubblePainter(),
      child: Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 26),
        child: SingleChildScrollView(key: ValueKey(text),
          child: reveal == null
            ? Text(text, style: const TextStyle(fontSize: 14, color: _ink, height: 1.75))
            : ReplyRevealText(controller: reveal!,
                style: const TextStyle(fontSize: 14, color: _ink, height: 1.75))))));
}

/// 독후감 생성 요청을 기다리는 동안 보여 주는 책상 장면입니다.
class ReadingDraftScene extends StatelessWidget {
  const ReadingDraftScene({super.key});
  @override
  Widget build(BuildContext context) => ColoredBox(color: _wall,
    child: LayoutBuilder(builder: (context, bounds) {
      final width = math.min(420.0, bounds.maxWidth);
      final height = math.max(400.0, bounds.maxHeight);
      final deskHeight = math.min(290.0, width * .75);
      return SingleChildScrollView(child: SizedBox(height: height,
        child: Stack(children: [
          Positioned(top: height * .55, left: 0, right: 0, bottom: 0,
            child: const CustomPaint(painter: _WoodFloor())),
          Align(alignment: const Alignment(0, -.65),
            child: SizedBox(width: width * .74, height: 132,
              child: const ReadingSpeechBubble(
                text: '좋은 이야기를 나눴구나!\n네 생각을 한 편의 이야기로 정리하고 있어.'))),
          Positioned(top: height * .40, left: (bounds.maxWidth - deskHeight) / 2,
            width: deskHeight, height: deskHeight,
            child: Image.asset('assets/images/writing_desk.png', fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) => const CustomPaint(painter: _WritingDeskPainter()))),
        ])));
    }));
}

class _SpeechBubblePainter extends CustomPainter {
  const _SpeechBubblePainter();
  @override
  void paint(Canvas canvas, Size size) {
    const r = 18.0;
    final w = size.width, h = size.height - 12, mid = size.width * .25;
    final path = Path()
      ..moveTo(r, 0)..lineTo(w - r, 0)..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - r)..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(mid + 9, h)..lineTo(mid, h + 11)..lineTo(mid - 1, h)
      ..lineTo(r, h)..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)..quadraticBezierTo(0, 0, r, 0)..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawPath(path, Paint()..color = const Color(0xFFBAAE98)
      ..style = PaintingStyle.stroke..strokeWidth = .8);
  }
  @override
  bool shouldRepaint(covariant _SpeechBubblePainter oldDelegate) => false;
}

class _WoodFloor extends CustomPainter {
  const _WoodFloor();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE0CAAA));
    final line = Paint()..color = const Color(0xFFC6AC87)..strokeWidth = .65;
    const row = 32.0;
    for (var y = 0.0; y < size.height; y += row) {
      final index = (y / row).floor();
      if (index.isEven) canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, math.min(row, size.height - y)),
        Paint()..color = const Color(0xFFE6D0AF));
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      for (var x = index.isEven ? 50.0 : 138.0; x < size.width; x += 170) {
        canvas.drawLine(Offset(x, y), Offset(x, math.min(y + row, size.height)), line);
      }
      for (var x = 18.0 + (index % 3) * 16; x < size.width; x += 98) {
        canvas.drawLine(Offset(x, y + 15), Offset(x + 38, y + 15),
          Paint()..color = const Color(0x297F694C)..strokeWidth = .55);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _WoodFloor oldDelegate) => false;
}

class _WritingDeskPainter extends CustomPainter {
  const _WritingDeskPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / 200, size.height / 200);
    canvas.save();
    canvas.translate((size.width - 200 * s) / 2, (size.height - 200 * s) / 2);
    canvas.scale(s);
    final line = Paint()..color = const Color(0xFF887750)
      ..style = PaintingStyle.stroke..strokeWidth = 2.5;
    void box(Rect rect, Color color, double radius) {
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      canvas.drawRRect(shape, Paint()..color = color);
      canvas.drawRRect(shape, line);
    }
    for (final x in [29.0, 159.0]) {
      box(Rect.fromLTWH(x, 75, 11, 81), const Color(0xFFCBB080), 4);
    }
    box(const Rect.fromLTWH(15, 45, 168, 41), const Color(0xFFE0CAA0), 13);
    box(const Rect.fromLTWH(41, 51, 50, 22), const Color(0xFFFFF8DF), 4);
    box(const Rect.fromLTWH(123, 31, 24, 27), const Color(0xFFF3E6C9), 6);
    canvas.drawLine(const Offset(130, 40), const Offset(135, 16), line);
    canvas.drawLine(const Offset(139, 39), const Offset(148, 21), line);
    for (final x in [93.0, 133.0]) {
      box(Rect.fromLTWH(x, 125, 9, 52), const Color(0xFFCBB080), 3);
    }
    box(const Rect.fromLTWH(81, 91, 73, 52), const Color(0xFFC6D29D), 16);
    canvas.drawLine(const Offset(135, 142), const Offset(142, 173), line);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _WritingDeskPainter oldDelegate) => false;
}
