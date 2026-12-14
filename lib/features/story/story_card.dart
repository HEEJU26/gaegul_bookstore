import 'package:flutter/material.dart';
import '../../core/widgets/app_artwork.dart';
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
/// 수정: 2026-12-15 01:46 · 박건준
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

/// 작성: 2026-12-15 08:04 · 박건준
/// 변수: _bubbleFill
/// 목적: 카드 아래 개굴이 말풍선 바탕 `#EDEDED`(피그마 "이야기 8" 그림에서
///       잰 값, 15h).
const _bubbleFill = Color(0xFFEDEDED);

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
  /// 수정: 2026-12-15 08:04 · 박건준
  /// 함수: build
  /// 목적: 너비에 맞춰 배율을 정하고 카드 틀·종이·내용을 그린다(피그마
  ///       "이야기 8", 15h).
  ///       - 종이 353 r14.5 흰 바탕, 테두리 `#968A78`, 그림자 2·4·8·20%
  ///       - 개굴이 한 마디는 종이 왼쪽 아래에 걸친 큰 개굴이(100×104,
  ///         종이 아래로 41.5)와 그 오른쪽 말풍선(`#EDEDED`, 글 8)이다
  ///       - 출처 줄은 `showSource`일 때만 그린다. 이미지(출처 있음)에서는
  ///         개굴이를 틀 안쪽 왼쪽에 붙여 잘리지 않게 한다
  @override Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final scale = bounds.hasBoundedWidth
      ? (bounds.maxWidth / storyCardDesignWidth).clamp(.85, 1.25).toDouble() : 1.0;
    double f(double v) => storyFigmaSize(v, scale); // 피그마 402 단위 값
    final summary = details?.summary ?? storyConversationExcerpt(messages);
    final comment = details?.comment ?? legacyStoryComment(storyId);
    final hasThought = style.showChangedThought && details?.hasChangedThought == true;
    // 개굴이 한 마디를 그리면 true
    final hasComment = style.showFrogComment && comment.isNotEmpty;
    // `DefaultTextStyle`이 테마 글자 모양을 바꿔 끼우므로 글꼴을 함께 적는다
    // 본문 12 regular 검정(피그마 글자값 표 "이야기 8", 화면 폭 402 기준)
    final bodyStyle = TextStyle(fontFamily: AppText.fontFamily, fontSize: f(12), height: 1.5,
      color: AppColors.black);
    // 크림 배경은 화면 바탕과 같아 틀이 보이지 않는다
    return Padding(padding: EdgeInsets.all(f(4)),
      child: Stack(clipBehavior: Clip.none, children: [
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(key: const ValueKey('story-card-frame'), padding: EdgeInsets.all(f(7)),
            decoration: BoxDecoration(color: storyFrameColors[style.background],
              borderRadius: BorderRadius.circular(f(21))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // 흰 종이: 책 정보, 내 말, 본문, 달라진 생각, 개굴이 말풍선
              Container(key: const ValueKey('story-card-paper'), width: double.infinity,
                padding: EdgeInsets.fromLTRB(f(22), f(20.5), f(22), f(hasComment ? 23.5 : 20)),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(f(14.5)),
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
                          child: Text(author, style: TextStyle(fontSize: 10 * scale, height: 1.4,
                            color: AppColors.inkGreen))),
                        Padding(padding: EdgeInsets.only(top: 3 * scale), child: Text(cardCaption,
                          style: TextStyle(fontSize: 9 * scale, color: AppColors.mutedGreen, height: 1.4))),
                      ])),
                    ]),
                    if (showBook) Divider(height: 20 * scale, color: const Color(0xFFE8E5DD)),
                    // 내 말(사용자가 실제로 한 말의 요약): 왼쪽 선 x 51, 글 x 64
                    if (summary.isNotEmpty) Container(
                      key: const ValueKey('story-my-words'),
                      margin: EdgeInsets.fromLTRB(f(3), 0, f(3), f(22)),
                      padding: EdgeInsets.only(left: f(11)),
                      decoration: BoxDecoration(border: Border(left: BorderSide(
                        color: const Color(0xFFB8868C), width: f(2)))),
                      child: Text(summary, style: TextStyle(fontSize: f(12), height: 1.5,
                        fontWeight: FontWeight.w500, color: AppColors.black))),
                    // 본문 글 x 52(종이 안쪽에서 3 더 들어간다)
                    Padding(padding: EdgeInsets.symmetric(horizontal: f(3)),
                      child: DefaultTextStyle(style: bodyStyle, child: bodyWidget ??
                        Text.rich(TextSpan(children: storyBodySpans(body, highlights)), style: bodyStyle))),
                    if (hasThought) Padding(padding: EdgeInsets.only(top: f(24)),
                      child: _ChangedThought(details!, scale: scale)),
                    // 말풍선: 개굴이 오른쪽(x 108), 글 8(피그마 x 120)
                    if (hasComment) Padding(key: const ValueKey('story-frog-comment'),
                      padding: EdgeInsets.only(top: f(hasThought ? 32.5 : 24), left: f(59.5)),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: f(12), vertical: f(5.5)),
                        decoration: BoxDecoration(color: _bubbleFill, borderRadius: BorderRadius.circular(f(11.5))),
                        child: Text(comment, style: TextStyle(fontSize: f(8), height: 1.5, color: AppColors.black)))),
                  ])),
              if (showSource) ...[
                SizedBox(height: 10 * scale),
                Text('🐸 개굴책방에서 나눈 이야기', key: const ValueKey('story-card-source'), textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9 * scale, height: 1.4, color: AppColors.mutedGreen)),
              ],
            ])),
          // 개굴이가 종이 아래로 나간 만큼(41.5) 자리를 둔다
          if (hasComment) SizedBox(height: f(34.5)),
        ]),
        // 수첩 든 개굴이: 종이 왼쪽 아래 모서리에 걸친다(피그마 @(-2,751))
        if (hasComment) Positioned(left: showSource ? 0 : f(-19.5), bottom: 0,
          child: IgnorePointer(child: Image.asset(AppArtwork.dailyCardFrog, key: const ValueKey('story-card-frog'),
            width: f(100), height: f(104), fit: BoxFit.contain, filterQuality: FilterQuality.high,
            excludeFromSemantics: true, errorBuilder: (_, _, _) => SizedBox(width: f(100), height: f(104))))),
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
  /// 수정: 2026-12-15 08:04 · 박건준
  /// 함수: _part
  /// 목적: 이름(9 medium `#7C7C7C`)과 생각(11 regular) 한 칸을 그린다.
  /// 인자: label — 칸 이름
  ///       text — 생각
  Widget _part(String label, String text) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: storyFigmaSize(9, scale), fontWeight: FontWeight.w500,
        color: _thoughtLabel, height: 1.4)),
      SizedBox(height: storyFigmaSize(4, scale)),
      Text(text, style: TextStyle(fontSize: storyFigmaSize(11, scale), color: AppColors.black, height: 1.4)),
    ]);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 08:04 · 박건준
  /// 함수: build
  /// 목적: 309 r14.5 `#F3F2E8`, 테두리 `#C6C6C6`, 최소 높이 103 상자에 제목과
  ///       두 칸(처음의 나 x 64 ▸ 지금의 나 x 214)을 그린다. 좁으면 세로(↓)로
  ///       쌓는다(피그마 "이야기 8", 15h).
  @override Widget build(BuildContext context) {
    double f(double v) => storyFigmaSize(v, scale); // 피그마 402 단위 값
    return Container(
      key: const ValueKey('story-changed-thought'), width: double.infinity,
      constraints: BoxConstraints(minHeight: f(103)),
      padding: EdgeInsets.fromLTRB(f(14.5), f(11), f(14.5), f(12)), decoration: BoxDecoration(
        color: const Color(0xFFF3F2E8), borderRadius: BorderRadius.circular(f(14.5)),
        border: Border.all(color: const Color(0xFFC6C6C6))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('대화하면서 달라진 생각', style: TextStyle(fontSize: f(11),
          height: 1.5, fontWeight: FontWeight.w600, color: _thoughtTitle)),
        SizedBox(height: f(9)),
        LayoutBuilder(builder: (context, bounds) {
          final before = _part('처음의 나', details.thoughtBefore);
          final after = _part('지금의 나', details.thoughtAfter);
          if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(scale) < 150) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              before, Padding(padding: EdgeInsets.symmetric(vertical: f(4)),
                child: Icon(Icons.south, size: f(14), color: AppColors.black)), after]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: before),
            SizedBox(width: f(21), child: Padding(padding: EdgeInsets.only(top: f(12)),
              child: Icon(Icons.arrow_right, size: f(16), color: AppColors.black))),
            Expanded(child: after)]);
        }),
      ]));
  }
}
