import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/widgets/book_cover.dart';
import '../../core/design/story_card_style.dart';
import 'story_details.dart';
import 'story_highlight.dart';

const storyBackground = Color(0xFFF8F6F0);
const storyInk = Color(0xFF414237);
const storyMuted = Color(0xFF8C8D7C);
const storyGreen = Color(0xFF9FAE82);
const storyHighlightColors = [Color(0xFFEEF4CE), Color(0xFFDDE7FF),
  Color(0xFFF6D9DA), Color(0xFFFAFAC6)];
const storyFrameColors = [Color(0xFFF3F0E7), Color(0xFFE7EDD9), Color(0xFFF1E5E8)];

// Scale paper, typography and controls together; keep system text scaling.
const storyDesignWidth = 360.0;
const storyCardDesignWidth = 280.0;
const storyPageMaxWidth = 450.0;
double storyLayoutScale(double width) =>
  ((width.isFinite && width > 0 ? width : storyDesignWidth) / storyDesignWidth)
    .clamp(.85, 1.25).toDouble();

List<TextSpan> storyBodySpans(String body, List<StoryHighlight> marks) {
  final spans = <TextSpan>[];
  var at = 0;
  for (final mark in marks) {
    if (mark.start > at) spans.add(TextSpan(text: body.substring(at, mark.start)));
    spans.add(TextSpan(text: body.substring(mark.start, mark.end),
      style: TextStyle(backgroundColor: storyHighlightColors[mark.color])));
    at = mark.end;
  }
  if (at < body.length) spans.add(TextSpan(text: body.substring(at)));
  return spans;
}

/// Shared by the preview, archive and full-resolution PNG export.
class StoryCard extends StatelessWidget {
  const StoryCard({super.key, required this.bookTitle, required this.author,
    required this.title, required this.body, required this.storyId,
    this.coverUrl = '', this.details, this.messages = const [],
    this.style = const StoryCardStyle(), this.highlights = const [], this.bodyWidget,
    this.cardCaption = '나의 이야기 카드'});
  final String bookTitle, author, title, body, storyId, coverUrl;
  final String cardCaption;
  final StoryDetails? details;
  final Iterable<dynamic> messages;
  final StoryCardStyle style;
  final List<StoryHighlight> highlights;
  final Widget? bodyWidget;

  @override Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final scale = bounds.hasBoundedWidth
      ? (bounds.maxWidth / storyCardDesignWidth).clamp(.85, 1.25).toDouble() : 1.0;
    final summary = details?.summary ?? storyConversationExcerpt(messages);
    final comment = details?.comment ?? legacyStoryComment(storyId);
    final frog = details?.frogAsset ?? storyFrogAssets[legacyStoryFrogIndex(storyId)];
    final hasThought = style.showChangedThought && details?.hasChangedThought == true;
    final bodyStyle = TextStyle(fontSize: 11 * scale, height: 1.5, color: storyInk);
    return Padding(padding: EdgeInsets.fromLTRB(10 * scale, 12 * scale, 10 * scale, 10 * scale),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(key: const ValueKey('story-card-frame'), width: double.infinity,
          padding: EdgeInsets.fromLTRB(15 * scale, 21 * scale, 15 * scale, 14 * scale),
          decoration: BoxDecoration(color: storyFrameColors[style.background],
            borderRadius: BorderRadius.circular(23 * scale), boxShadow: [
              BoxShadow(color: const Color(0x17625845), blurRadius: 15 * scale,
                offset: Offset(0, 5 * scale))]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(key: const ValueKey('story-card-paper'), width: double.infinity,
              padding: EdgeInsets.all(13 * scale),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16 * scale),
                border: Border.all(color: const Color(0xFF8D8A7E), width: .8 * scale)),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    BookCover(title: bookTitle, url: coverUrl, width: 36 * scale),
                    SizedBox(width: 10 * scale),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(bookTitle, style: TextStyle(fontSize: 13.5 * scale, height: 1.4,
                        fontWeight: FontWeight.w700, color: storyInk)),
                      if (author.isNotEmpty) Padding(padding: EdgeInsets.only(top: 3 * scale),
                        child: Text(author, style: TextStyle(fontSize: 10 * scale, height: 1.4, color: storyInk))),
                      Padding(padding: EdgeInsets.only(top: 3 * scale), child: Text(cardCaption,
                        style: TextStyle(fontSize: 9 * scale, color: storyMuted, height: 1.4))),
                    ])),
                  ]),
                  Divider(height: 20 * scale, color: const Color(0xFFE8E5DD)),
                  if (summary.isNotEmpty) Container(
                    key: const ValueKey('story-my-words'),
                    margin: EdgeInsets.only(bottom: 10 * scale),
                    padding: EdgeInsets.only(left: 10 * scale),
                    decoration: BoxDecoration(border: Border(left: BorderSide(
                      color: const Color(0xFFB8868C), width: 2 * scale))),
                    child: Text(summary, style: TextStyle(fontSize: 13 * scale, height: 1.5, color: storyInk))),
                  DefaultTextStyle(style: bodyStyle, child: bodyWidget ??
                    Text.rich(TextSpan(children: storyBodySpans(body, highlights)), style: bodyStyle)),
                  if (hasThought) Padding(padding: EdgeInsets.only(top: 12 * scale),
                    child: _ChangedThought(details!, scale: scale)),
                  // Bounded spacing instead of a fixed-height empty paper.
                  if (style.showFrogComment) Padding(
                    padding: EdgeInsets.only(top: (hasThought ? 60 : 24) * scale),
                    child: Row(key: const ValueKey('story-frog-comment'), children: [
                      Container(width: 28 * scale, height: 28 * scale, padding: EdgeInsets.all(4 * scale),
                        decoration: BoxDecoration(color: const Color(0xFFE9E6D2), shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFDAD6C4), width: .6 * scale)),
                        child: Image.asset(frog, fit: BoxFit.contain, filterQuality: FilterQuality.high,
                          excludeFromSemantics: true, errorBuilder: (_, _, _) =>
                            Icon(Icons.eco_outlined, size: 20 * scale, color: storyGreen))),
                      SizedBox(width: 7 * scale), Flexible(child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 7 * scale),
                        decoration: BoxDecoration(color: const Color(0xFFF1F0EC),
                          borderRadius: BorderRadius.circular(20 * scale)),
                        child: Text(comment, style: TextStyle(fontSize: 9 * scale,
                          height: 1.5, color: storyInk)))),
                    ])),
                ])),
            SizedBox(height: 10 * scale),
            Text('🐸 개굴책방에서 나눈 이야기', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9 * scale, height: 1.4, color: storyMuted)),
          ])),
        Positioned(top: -18 * scale, right: 26 * scale, width: 34 * scale, height: 34 * scale,
          child: const IgnorePointer(child: CustomPaint(painter: _SproutPainter()))),
      ]));
  });
}

class _ChangedThought extends StatelessWidget {
  const _ChangedThought(this.details, {required this.scale});
  final StoryDetails details;
  final double scale;
  Widget _part(String label, String text) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 8.5 * scale, color: storyMuted, height: 1.4)),
      Text(text, style: TextStyle(fontSize: 10 * scale, color: storyInk, height: 1.4)),
    ]);
  @override Widget build(BuildContext context) => Container(
    key: const ValueKey('story-changed-thought'), width: double.infinity,
    padding: EdgeInsets.all(9 * scale), decoration: BoxDecoration(
      color: const Color(0xFFF1F3E6), borderRadius: BorderRadius.circular(10 * scale),
      border: Border.all(color: const Color(0xFFD8DCC8))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('대화하면서 달라진 생각', style: TextStyle(fontSize: 9 * scale,
        height: 1.5, fontWeight: FontWeight.w700, color: const Color(0xFF82905A))),
      SizedBox(height: 7 * scale),
      LayoutBuilder(builder: (context, bounds) {
        final before = _part('처음의 나', details.thoughtBefore);
        final after = _part('지금의 나', details.thoughtAfter);
        if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(scale) < 150) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            before, Padding(padding: EdgeInsets.symmetric(vertical: 4 * scale),
              child: Icon(Icons.south, size: 14 * scale, color: storyGreen)), after]);
        }
        return Row(children: [Expanded(child: before),
          Padding(padding: EdgeInsets.symmetric(horizontal: 6 * scale),
            child: Icon(Icons.east, size: 13 * scale, color: storyGreen)), Expanded(child: after)]);
      }),
    ]));
}

class _SproutPainter extends CustomPainter {
  const _SproutPainter();
  @override void paint(Canvas canvas, Size size) {
    canvas.save(); canvas.scale(math.min(size.width / 34, size.height / 34));
    final line = Paint()..color = const Color(0xFF7C9155)
      ..strokeWidth = 1.5..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..moveTo(17, 34)..lineTo(17, 14), line);
    final left = Path()..moveTo(17, 17)..cubicTo(3, 17, 2, 4, 4, 3)
      ..cubicTo(13, 2, 19, 10, 17, 17)..close();
    final right = Path()..moveTo(17, 17)..cubicTo(19, 7, 30, 5, 32, 6)
      ..cubicTo(31, 15, 23, 19, 17, 17)..close();
    for (final path in [left, right]) {
      canvas.drawPath(path, Paint()..color = const Color(0xFFA9BE80));
      canvas.drawPath(path, line);
    }
    canvas.restore();
  }
  @override bool shouldRepaint(covariant _SproutPainter oldDelegate) => false;
}
