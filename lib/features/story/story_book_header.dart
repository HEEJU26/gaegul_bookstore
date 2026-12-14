import 'package:flutter/material.dart';
import '../../core/design/app_colors.dart';
import '../../core/widgets/book_cover.dart';

/// 작성: 2026-12-09 11:39 · 박건준
/// 함수: storyOrdinal
/// 목적: 이야기 순서를 한글 서수로 쓴다. 1~10은 "첫 번째"~"열 번째", 11부터는
///       "11번째"다.
/// 인자: n — 순서(1부터)
/// 반환: 서수 문구. 0 이하면 "첫 번째"
/// 근거: 기획 — 피그마 수정안 D8 "두 번째 이야기"
String storyOrdinal(int n) {
  const words = ['첫', '두', '세', '네', '다섯', '여섯', '일곱', '여덟', '아홉', '열'];
  if (n <= 1) return '첫 번째';
  return n <= 10 ? '${words[n - 1]} 번째' : '$n번째';
}

/// 작성: 2026-12-09 11:39 · 박건준
/// 수정: 2026-12-15 01:39 · 박건준
/// 클래스: StoryChip
/// 목적: "읽는 중 · 이야기 N", "두 번째 이야기" 같은 작은 알약 칩(연한 초록
///       바탕, 책 아이콘). 크기·바탕·그림자는 피그마 배치값 표(15g)대로
///       시작 시트·책 화면 120×22 `#EBEFDE`·그림자 0·2·4·20%, 책 머리말
///       107×22 `#EAEAEA`, 독서일지 시트 71×19 `#EBEFDE`다.
class StoryChip extends StatelessWidget {
  /// 작성: 2026-12-09 11:39 · 박건준
  /// 수정: 2026-12-15 01:39 · 박건준
  /// 함수: StoryChip
  /// 목적: 칩을 만든다.
  /// 인자: text — 칩 문구
  ///       icon — 앞 아이콘. 없으면 글만
  ///       style — 글자 모양. 기본은 11 regular 검정(시작 시트·책 화면, 피그마
  ///       글자값 표 "이야기 1·2", 15g)
  ///       fill — 바탕색. 기본 `#EBEFDE`
  ///       shadow — 그림자. 기본 없음
  ///       minWidth — 최소 폭. 기본 0
  ///       height — 높이. 기본 22
  const StoryChip(this.text, {super.key, this.icon = Icons.menu_book_outlined, this.style = defaultStyle,
    this.fill = AppColors.resultCard, this.shadow, this.minWidth = 0, this.height = 22});
  final String text;
  final IconData? icon;
  final TextStyle style;
  final Color fill;
  final List<BoxShadow>? shadow;
  final double minWidth, height;

  /// 작성: 2026-12-15 00:05 · 박건준
  /// 변수: defaultStyle, headerStyle
  /// 목적: 칩 글자 모양. `headerStyle`은 책 머리말의 "N번째 이야기"(9 medium
  ///       `#212121`)다.
  /// 근거: 기획 — 피그마 글자값 표 "이야기 1·2"(11/400 검정), "이야기 3·8"
  ///       (9/500 #212121)
  // 시작 시트·책 화면
  static const defaultStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: AppColors.black);
  // 책 머리말
  static const headerStyle = TextStyle(fontSize: 9, fontWeight: FontWeight.w500, color: AppColors.chipInk);

  /// 작성: 2026-12-09 11:39 · 박건준
  /// 수정: 2026-12-15 01:39 · 박건준
  /// 함수: build
  /// 목적: 아이콘과 문구를 알약 안에 그린다.
  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minWidth: minWidth, minHeight: height),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(height / 2), boxShadow: shadow),
    child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (icon != null) ...[Icon(icon, size: 12, color: AppColors.inkGreen), const SizedBox(width: 4)],
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
    ]),
  );
}

/// 작성: 2026-12-09 11:39 · 박건준
/// 클래스: StoryBookHeader
/// 목적: 이야기 화면 위의 책 머리말. 사각형 카드 없이 표지 + 제목·저자 +
///       칩을 둔다(대화 화면·이야기 카드·독서일지 카드).
///       - chipOnTop false: 제목·저자 아래 칩(대화 화면, 캡처 17)
///       - chipOnTop true: 칩 아래 제목·저자(이야기 카드·독서일지, 캡처 13·20)
/// 근거: 기획 — 피그마 수정안 5·6장, D8
class StoryBookHeader extends StatelessWidget {
  /// 작성: 2026-12-09 11:39 · 박건준
  /// 함수: StoryBookHeader
  /// 목적: 머리말을 만든다.
  /// 인자: title — 책 제목
  ///       author — 저자
  ///       coverUrl — 표지 주소
  ///       chip — 칩 문구. 비면 칩을 그리지 않는다
  ///       coverWidth — 표지 너비. 키보드가 올라오면 줄인다
  ///       chipOnTop — 칩을 제목 위에 두면 true
  const StoryBookHeader({super.key, required this.title, required this.author, required this.coverUrl,
    this.chip = '', this.coverWidth = 70, this.chipOnTop = false});
  final String title, author, coverUrl, chip;
  final double coverWidth;
  final bool chipOnTop;

  /// 작성: 2026-12-09 11:39 · 박건준
  /// 수정: 2026-12-15 08:39 · 박건준
  /// 함수: build
  /// 목적: 표지와 글(제목·저자·칩)을 가로로 그린다. 간격은 피그마 배치값 표
  ///       "이야기 3"·"이야기 8"(표지와 글 사이 25·27, 저자와 칩 사이 17, 칩과
  ///       제목 사이 18, 칩 `#EAEAEA`, 15g)을 따른다. 칩이 위인 머리말(이야기
  ///       카드·그날 이야기)은 칩·제목·저자 묶음을 표지 위쪽에 맞추고 칩은
  ///       최소 116×22다(피그마 표지 y 135 = 칩 y 135, 15h).
  @override
  Widget build(BuildContext context) {
    final small = coverWidth < 50; // 줄인 머리말(키보드가 올라왔을 때)
    final chipWidget = chip.isEmpty ? null : StoryChip(chip, style: StoryChip.headerStyle,
      fill: AppColors.chipGray, minWidth: small ? 0 : chipOnTop ? 116 : 107);
    return Row(crossAxisAlignment: chipOnTop && !small ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
      BookCover(title: title, url: coverUrl, width: coverWidth),
      SizedBox(width: small ? 12 : chipOnTop ? 27 : 25),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (chipOnTop && chipWidget != null) ...[chipWidget, SizedBox(height: small ? 4 : 18)],
        // 제목·저자: 대화 화면 18 semibold·12 `#787878`, 카드 20 semibold·11
        // `#7B7B7B`(피그마 글자값 표 "이야기 3"·"이야기 8", 15g)
        Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: small ? 14 : chipOnTop ? 20 : 18, fontWeight: FontWeight.w600,
              color: AppColors.black)),
        if (author.isNotEmpty) ...[
          SizedBox(height: small || chipOnTop ? 4 : 10),
          Text(author, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: chipOnTop ? 11 : 12,
                color: chipOnTop ? AppColors.grayCaption : AppColors.grayAuthor)),
        ],
        if (!chipOnTop && chipWidget != null) ...[SizedBox(height: small ? 4 : 17), chipWidget],
        // 대화 머리말 글 묶음은 표지 가운데보다 9 위(피그마 제목 위 끝이 표지 위
        // 15, 칩 아래 끝이 표지 아래 22)
        if (!chipOnTop && !small) const SizedBox(height: 18),
      ])),
    ]);
  }
}
