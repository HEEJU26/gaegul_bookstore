import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/widgets/book_cover.dart';
import '../../core/design/story_card_style.dart';
import 'story_details.dart';
import 'story_highlight.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/design/app_text.dart';

/// 작성: 기존 개발팀
/// 변수: storyHighlightColors
/// 목적: 형광펜 네 가지 색(연두·파랑·분홍·노랑).
const storyHighlightColors = [Color(0xFFEEF4CE), Color(0xFFDDE7FF),
  Color(0xFFF6D9DA), Color(0xFFFAFAC6)];

/// 작성: 기존 개발팀
/// 수정: 2026-12-15 02:00 · 박건준
/// 변수: storyDesignWidth, storyCardDesignWidth, storyPageMaxWidth
/// 목적: 카드 화면 크기 기준. 종이·글자·버튼을 함께 키우고 줄이며, 시스템
///       글자 크기 설정은 그대로 따른다. 카드 기준 너비 336은 화면 폭 402에서
///       종이가 피그마 353이 되게 한 값이다(15g).
const storyDesignWidth = 360.0; // 화면 기준 너비
const storyCardDesignWidth = 336.0; // 카드 기준 너비
const storyPageMaxWidth = 450.0; // 화면 최대 너비

/// 작성: 기존 개발팀
/// 함수: storyLayoutScale
/// 목적: 화면 너비로 카드 화면 배율을 계산한다.
/// 인자: width — 화면 너비
/// 반환: 0.85~1.25 배율
/// 식: 배율 = 너비 / 360
double storyLayoutScale(double width) =>
  ((width.isFinite && width > 0 ? width : storyDesignWidth) / storyDesignWidth)
    .clamp(.85, 1.25).toDouble();

/// 작성: 2026-12-15 00:15 · 박건준
/// 변수: storyFigmaWidth
/// 목적: 피그마 화면 프레임 폭. 카드 화면 글자는 이 폭에서 피그마 글자값 표의
///       크기가 되게 한다(15g).
const storyFigmaWidth = 402.0;

/// 작성: 2026-12-15 00:15 · 박건준
/// 함수: storyFigmaSize
/// 목적: 피그마 글자 크기를 카드 화면 배율에 맞춘 크기로 바꾼다. 화면 폭
///       402(배율 402/360)에서 피그마 값 그대로이고 폭에 따라 함께 커지고
///       줄어든다.
/// 인자: size — 피그마 글자 크기
///       scale — 카드 화면 배율(`storyLayoutScale` 또는 카드 배율)
/// 반환: 화면에 쓸 글자 크기
/// 식: 크기 = 피그마 크기 × 배율 × 360 ÷ 402
double storyFigmaSize(double size, double scale) => size * scale * storyDesignWidth / storyFigmaWidth;

/// 작성: 2026-12-15 00:15 · 박건준
/// 변수: _thoughtTitle, _thoughtLabel
/// 목적: 카드 "대화하면서 달라진 생각" 제목 `#444D39`과 칸 이름 `#7C7C7C`
///       (피그마 글자값 표 "이야기 8").
const _thoughtTitle = Color(0xFF444D39); // 달라진 생각 제목
const _thoughtLabel = Color(0xFF7C7C7C); // 달라진 생각 칸 이름

/// 작성: 기존 개발팀
/// 함수: storyBodySpans
/// 목적: 본문을 형광펜 구간으로 나눠 색을 입힌 글 조각을 만든다.
/// 인자: body — 본문
///       marks — 형광펜(시작 위치순)
/// 반환: 글 조각 목록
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

/// 작성: 기존 개발팀
/// 클래스: StoryCard
/// 목적: 이야기 카드. 미리보기, 기록 보관소, 이미지 내보내기가 함께 쓴다.
///       책 정보, 내 말, 본문(형광펜), 달라진 생각, 개굴이 한마디를 그린다.
class StoryCard extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:40 · 박건준
  /// 함수: StoryCard
  /// 목적: 카드를 만든다.
  /// 인자: bookTitle — 책 제목
  ///       author — 저자
  ///       body — 본문
  ///       storyId — 이야기 id(예전 기록의 그림·한마디 고르기에 쓴다)
  ///       coverUrl — 표지 주소
  ///       details — 카드 정보. 예전 기록이면 null(대화에서 내 말을 뽑는다)
  ///       messages — 대화 메시지
  ///       style — 보기 설정
  ///       highlights — 형광펜
  ///       bodyWidget — 본문 대신 그릴 위젯(형광펜 편집용). 없으면 기본 본문
  ///       cardCaption — 책 정보 아래 작은 글
  ///       showBook — 종이 위쪽에 책 정보를 그리면 true. 하루 카드 화면은 카드
  ///       위에 책 머리말을 따로 두어 false(이미지 저장·기록 보관소는 true)
  ///       showSource — 카드 아래 "🐸 개굴책방에서 나눈 이야기" 출처를 그리면
  ///       true. 화면에서는 빼고(15d) 이미지로 저장·공유하는 그림에만 넣는다
  const StoryCard({super.key, required this.bookTitle, required this.author,
    required this.body, required this.storyId,
    this.coverUrl = '', this.details, this.messages = const [],
    this.style = const StoryCardStyle(), this.highlights = const [], this.bodyWidget,
    this.cardCaption = '나의 이야기 카드', this.showBook = true, this.showSource = false});
  final String bookTitle, author, body, storyId, coverUrl;
  final String cardCaption;
  final bool showBook, showSource;
  final StoryDetails? details;
  final Iterable<dynamic> messages;
  final StoryCardStyle style;
  final List<StoryHighlight> highlights;
  final Widget? bodyWidget;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 02:00 · 박건준
  /// 함수: build
  /// 목적: 너비에 맞춰 배율을 정하고 카드 틀·종이·내용·새싹 장식을 그린다.
  ///       출처 줄은 `showSource`일 때만 그린다.
  @override Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final scale = bounds.hasBoundedWidth
      ? (bounds.maxWidth / storyCardDesignWidth).clamp(.85, 1.25).toDouble() : 1.0;
    final summary = details?.summary ?? storyConversationExcerpt(messages);
    final comment = details?.comment ?? legacyStoryComment(storyId);
    final frog = details?.frogAsset ?? storyFrogAssets[legacyStoryFrogIndex(storyId)];
    final hasThought = style.showChangedThought && details?.hasChangedThought == true;
    // `DefaultTextStyle`이 테마 글자 모양을 바꿔 끼우므로 글꼴을 함께 적는다
    // 본문 12 regular 검정(피그마 글자값 표 "이야기 8", 화면 폭 402 기준)
    final bodyStyle = TextStyle(fontFamily: AppText.fontFamily, fontSize: storyFigmaSize(12, scale), height: 1.5,
      color: AppColors.black);
    // 종이는 피그마 카드(353 r14.5 흰 바탕, 테두리 `#968A78`, 그림자 2·4·8·20%,
    // 배치값 표 "이야기 8")다. 크림 배경은 화면 바탕과 같아 틀이 보이지 않는다
    return Padding(padding: EdgeInsets.fromLTRB(4 * scale, 12 * scale, 4 * scale, 10 * scale),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(key: const ValueKey('story-card-frame'), width: double.infinity,
          padding: EdgeInsets.fromLTRB(7 * scale, 21 * scale, 7 * scale, 14 * scale),
          decoration: BoxDecoration(color: storyFrameColors[style.background],
            borderRadius: BorderRadius.circular(23 * scale)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // 흰 종이: 책 정보, 내 말, 본문, 달라진 생각, 개굴이 한마디
            Container(key: const ValueKey('story-card-paper'), width: double.infinity,
              padding: EdgeInsets.fromLTRB(20 * scale, 18 * scale, 20 * scale, 16 * scale),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13 * scale),
                border: Border.all(color: const Color(0xFF968A78)), boxShadow: AppShapes.storyCardShadow),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showBook) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    BookCover(title: bookTitle, url: coverUrl, width: 36 * scale),
                    SizedBox(width: 10 * scale),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(bookTitle, style: TextStyle(fontSize: 13.5 * scale, height: 1.4,
                        fontWeight: FontWeight.w700, color: AppColors.inkGreen)),
                      if (author.isNotEmpty) Padding(padding: EdgeInsets.only(top: 3 * scale),
                        child: Text(author, style: TextStyle(fontSize: 10 * scale, height: 1.4, color: AppColors.inkGreen))),
                      Padding(padding: EdgeInsets.only(top: 3 * scale), child: Text(cardCaption,
                        style: TextStyle(fontSize: 9 * scale, color: AppColors.mutedGreen, height: 1.4))),
                    ])),
                  ]),
                  if (showBook) Divider(height: 20 * scale, color: const Color(0xFFE8E5DD)),
                  // 내 말(사용자가 실제로 한 말의 요약)
                  if (summary.isNotEmpty) Container(
                    key: const ValueKey('story-my-words'),
                    margin: EdgeInsets.only(bottom: 10 * scale),
                    padding: EdgeInsets.only(left: 10 * scale),
                    decoration: BoxDecoration(border: Border(left: BorderSide(
                      color: const Color(0xFFB8868C), width: 2 * scale))),
                    child: Text(summary, style: TextStyle(fontSize: storyFigmaSize(12, scale), height: 1.5,
                      fontWeight: FontWeight.w500, color: AppColors.black))),
                  DefaultTextStyle(style: bodyStyle, child: bodyWidget ??
                    Text.rich(TextSpan(children: storyBodySpans(body, highlights)), style: bodyStyle)),
                  if (hasThought) Padding(padding: EdgeInsets.only(top: 12 * scale),
                    child: _ChangedThought(details!, scale: scale)),
                  // 종이 높이를 고정하지 않고 위 내용과의 간격만 둔다
                  if (style.showFrogComment) Padding(
                    padding: EdgeInsets.only(top: (hasThought ? 60 : 24) * scale),
                    child: Row(key: const ValueKey('story-frog-comment'), children: [
                      Container(width: 28 * scale, height: 28 * scale, padding: EdgeInsets.all(4 * scale),
                        decoration: BoxDecoration(color: const Color(0xFFE9E6D2), shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFDAD6C4), width: .6 * scale)),
                        child: Image.asset(frog, fit: BoxFit.contain, filterQuality: FilterQuality.high,
                          excludeFromSemantics: true, errorBuilder: (_, _, _) =>
                            Icon(Icons.eco_outlined, size: 20 * scale, color: AppColors.sage))),
                      SizedBox(width: 7 * scale), Flexible(child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 7 * scale),
                        decoration: BoxDecoration(color: const Color(0xFFF1F0EC),
                          borderRadius: BorderRadius.circular(20 * scale)),
                        child: Text(comment, style: TextStyle(fontSize: storyFigmaSize(8, scale),
                          height: 1.5, color: AppColors.black)))),
                    ])),
                ])),
            if (showSource) ...[
              SizedBox(height: 10 * scale),
              Text('🐸 개굴책방에서 나눈 이야기', key: const ValueKey('story-card-source'), textAlign: TextAlign.center,
                style: TextStyle(fontSize: 9 * scale, height: 1.4, color: AppColors.mutedGreen)),
            ],
          ])),
        // 카드 위 새싹 장식
        Positioned(top: -18 * scale, right: 26 * scale, width: 34 * scale, height: 34 * scale,
          child: const IgnorePointer(child: CustomPaint(painter: _SproutPainter()))),
      ]));
  });
}

/// 작성: 기존 개발팀
/// 클래스: _ChangedThought
/// 목적: 카드의 "대화하면서 달라진 생각" 영역(처음의 나 → 지금의 나).
class _ChangedThought extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: _ChangedThought
  /// 목적: 영역을 만든다.
  /// 인자: details — 카드 정보
  ///       scale — 카드 배율
  const _ChangedThought(this.details, {required this.scale});
  final StoryDetails details;
  final double scale;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 00:15 · 박건준
  /// 함수: _part
  /// 목적: 이름과 생각 한 칸을 그린다.
  /// 인자: label — 칸 이름
  ///       text — 생각
  Widget _part(String label, String text) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: storyFigmaSize(9, scale), fontWeight: FontWeight.w500,
        color: _thoughtLabel, height: 1.4)),
      Text(text, style: TextStyle(fontSize: storyFigmaSize(11, scale), color: AppColors.black, height: 1.4)),
    ]);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 02:00 · 박건준
  /// 함수: build
  /// 목적: 두 칸을 가로(→)로 놓고, 좁으면 세로(↓)로 쌓는다.
  @override Widget build(BuildContext context) => Container(
    key: const ValueKey('story-changed-thought'), width: double.infinity,
    // 309 r14.5 `#F3F2E8`, 테두리 `#C6C6C6`(피그마 배치값 표 "이야기 8", 15g)
    padding: EdgeInsets.all(11 * scale), decoration: BoxDecoration(
      color: const Color(0xFFF3F2E8), borderRadius: BorderRadius.circular(13 * scale),
      border: Border.all(color: const Color(0xFFC6C6C6))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('대화하면서 달라진 생각', style: TextStyle(fontSize: storyFigmaSize(11, scale),
        height: 1.5, fontWeight: FontWeight.w600, color: _thoughtTitle)),
      SizedBox(height: 7 * scale),
      LayoutBuilder(builder: (context, bounds) {
        final before = _part('처음의 나', details.thoughtBefore);
        final after = _part('지금의 나', details.thoughtAfter);
        if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(scale) < 150) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            before, Padding(padding: EdgeInsets.symmetric(vertical: 4 * scale),
              child: Icon(Icons.south, size: 14 * scale, color: AppColors.sage)), after]);
        }
        return Row(children: [Expanded(child: before),
          Padding(padding: EdgeInsets.symmetric(horizontal: 6 * scale),
            child: Icon(Icons.east, size: 13 * scale, color: AppColors.sage)), Expanded(child: after)]);
      }),
    ]));
}

/// 작성: 기존 개발팀
/// 클래스: _SproutPainter
/// 목적: 카드 위 새싹 장식을 직접 그린다.
class _SproutPainter extends CustomPainter {
  /// 작성: 기존 개발팀
  /// 함수: _SproutPainter
  /// 목적: 새싹 그리개를 만든다.
  const _SproutPainter();

  /// 작성: 기존 개발팀
  /// 함수: paint
  /// 목적: 34×34 기준 좌표로 줄기와 잎 두 장을 그리고 크기에 맞게 늘린다.
  /// 인자: canvas — 그릴 곳
  ///       size — 실제 크기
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

  /// 작성: 기존 개발팀
  /// 함수: shouldRepaint
  /// 목적: 모양이 바뀌지 않으므로 다시 그리지 않는다.
  /// 인자: oldDelegate — 이전 그리개
  @override bool shouldRepaint(covariant _SproutPainter oldDelegate) => false;
}
