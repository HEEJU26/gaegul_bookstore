import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/design/app_text.dart';
import '../../core/widgets/loading_progress_scene.dart';
import '../library/kakao_book_api.dart';
import 'recommendation_api.dart';

/// 작성: 2026-12-14 04:30 · 박건준
/// 변수: recommendationMuted
/// 목적: 추천 화면 보조 글자 색(취향 저격과 같은 값).
const recommendationMuted = Color(0xFF98958C);

/// 작성: 기존 개발팀
/// 수정: 2026-12-15 01:56 · 박건준
/// 함수: recommendationTag
/// 목적: 대표 추천 카드의 작은 표시 칩 하나(#주제·특별판·전에 추천했던 책).
///       15d에 취향 저격 화면에서 꺼내 레시피 결과와 같이 쓴다. 글씨는 8
///       검정, 바탕 `#EBEFDE`, 최소 42×17 알약(가입 취향 결과 태그와 같은 역할
///       값, 15g).
/// 인자: label — 표시 글
Widget recommendationTag(String label) => Container(constraints: const BoxConstraints(minWidth: 42, minHeight: 17),
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
  decoration: BoxDecoration(color: AppColors.resultCard, borderRadius: BorderRadius.circular(8.5)),
  child: Center(widthFactor: 1, heightFactor: 1,
    child: Text(label, style: const TextStyle(fontSize: 8, color: AppColors.black))));

/// 작성: 2026-12-14 09:25 · 박건준
/// 수정: 2026-12-15 00:45 · 박건준
/// 클래스: RecommendationHeading
/// 목적: 추천 화면 맨 위 머리 안내. 왼쪽 두 줄 글("○○님"은 주색 15
///       semibold, 나머지 검정 15 medium. 피그마 글자값 표 "취향분석 - 책
///       추천"의 "○○님을 위한 추천 리스트"와 같은 값, 15g), 오른쪽 작은 개굴이
///       그림. 취향 저격("…이 등록한 책을 기반으로…")과 오늘의 메뉴(고르기·
///       결과)가 같이 쓴다(15e D16).
/// 근거: 기획 — 피그마 수정안 캡처 21 오른쪽, D16
class RecommendationHeading extends StatelessWidget {
  /// 작성: 2026-12-14 09:25 · 박건준
  /// 함수: RecommendationHeading
  /// 목적: 머리 안내를 만든다.
  /// 인자: name — 사용자 이름(닉네임). 뒤에 "님"을 붙여 주색으로 쓴다
  ///       text — 이름 뒤 글(줄바꿈 포함)
  ///       art — 오른쪽 개굴이 그림(약 64×78)
  const RecommendationHeading({super.key, required this.name, required this.text, required this.art});
  final String name, text;
  final Widget art;

  /// 작성: 2026-12-14 09:25 · 박건준
  /// 수정: 2026-12-15 00:45 · 박건준
  /// 함수: build
  /// 목적: 글과 그림을 아래 줄을 맞춰 한 줄에 놓는다.
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
    Expanded(child: Padding(padding: const EdgeInsets.only(left: 4, bottom: 12), child: Text.rich(TextSpan(children: [
      TextSpan(text: '$name님', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
      TextSpan(text: text),
    ]), style: const TextStyle(fontSize: 15, height: 1.45, fontWeight: FontWeight.w500, color: AppColors.black)))),
    art,
  ]);
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-14 20:45 · 박건준
/// 클래스: RecommendationFeaturedCard
/// 목적: 대표 추천 한 권 카드(흰 카드, 표지·제목·저자·추천 이유·태그 줄·
///       [책 등록하기]). 태그 줄은 책 주제(#희망) 뒤에 특별판·전에 추천했던
///       책이고, 다 없으면 줄이 없다. 책이 없으면 `emptyText`를 가운데 쓴다.
///       불러오는 중(`placeholder`)에는 글 없이 같은 자리에 옅은 회색 칸만
///       그린다(로딩 표시는 아래 막대 하나, 15f).
///       15d에 취향 저격 화면에서 꺼내 AI 도서 레시피 결과와 같이 쓴다(D15).
/// 근거: 기획 — 피그마 수정안 캡처 21 오른쪽, 15d D15
class RecommendationFeaturedCard extends StatelessWidget {
  /// 작성: 2026-12-14 04:30 · 박건준
  /// 수정: 2026-12-14 20:45 · 박건준
  /// 함수: RecommendationFeaturedCard
  /// 목적: 대표 카드를 만든다.
  /// 인자: item — 대표 추천 책. null이면 `emptyText`(또는 자리 표시)
  ///       emptyText — 책이 없을 때 쓸 안내
  ///       placeholder — 불러오는 중이면 true(책이 없을 때 글 없는 자리 표시)
  ///       registered — 이미 책장에 있으면 true(버튼 "✓ 책장에 있어요")
  ///       registering — 등록하는 중이면 true
  ///       onOpen — 표지·제목을 누르면(추천 이유 시트)
  ///       onRegister — [책 등록하기]. null이면 버튼을 막는다
  const RecommendationFeaturedCard({super.key, required this.item, this.emptyText = '',
    this.placeholder = false, this.registered = false, this.registering = false, this.onOpen, this.onRegister});
  final RecommendedBook? item;
  final String emptyText;
  final bool placeholder, registered, registering;
  final VoidCallback? onOpen, onRegister;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:56 · 박건준
  /// 함수: build
  /// 목적: 카드를 그린다. 바탕·반경·그림자·안쪽 여백은 가입 취향 결과 대표
  ///       책 카드(`#FEFBF7` r14.5, 그림자 0·3·5·20%, 피그마 배치값 표
  ///       "취향분석 - 책 추천")와 같은 역할 값이다(15g).
  @override
  Widget build(BuildContext context) {
    final item = this.item;
    return Container(key: const ValueKey('recommend-featured'), constraints: const BoxConstraints(minHeight: 150),
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
      decoration: const BoxDecoration(color: AppColors.surface,
        borderRadius: AppShapes.tileRadius, boxShadow: AppShapes.liftShadow),
      child: item == null && placeholder ? const _FeaturedPlaceholder()
        : item == null ? Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 22),
        child: Text(emptyText, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, height: 1.65, color: AppColors.primary))))
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            InkWell(onTap: onOpen, child: RecommendationCover(book: item.book, width: 70, height: 104)),
            const SizedBox(width: 18),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // 제목 13 medium, 저자 9 #787878, 이유 9 검정(가입 취향 결과 대표책과
              // 같은 역할 값, 15g)
              InkWell(onTap: onOpen, child: Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.35, color: AppColors.black))),
              const SizedBox(height: 3),
              Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9, color: AppColors.grayAuthor)),
              const SizedBox(height: 8),
              Text(item.reason, maxLines: 3, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9, height: 1.45, color: AppColors.black)),
              // 태그 줄: 책 주제(#희망) 뒤에 특별판·전에 추천했던 책. 다 없으면 줄이 없다
              if (item.tags.isNotEmpty || item.editionLabel != null || item.seenBefore) ...[
                const SizedBox(height: 9),
                Wrap(key: const ValueKey('recommend-featured-tags'), spacing: 5, runSpacing: 4, children: [
                  for (final t in item.tags) recommendationTag('#$t'),
                  if (item.editionLabel != null) recommendationTag(item.editionLabel!),
                  if (item.seenBefore) recommendationTag('전에 추천했던 책'),
                ]),
              ],
            ])),
          ]),
          const SizedBox(height: 16),
          FilledButton(key: const ValueKey('recommend-featured-register'),
            onPressed: registered || registering ? null : onRegister,
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white,
              disabledBackgroundColor: AppColors.primarySoft, disabledForegroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(42), shape: const StadiumBorder(),
              textStyle: const TextStyle(fontFamily: AppText.fontFamily, fontSize: 14, fontWeight: FontWeight.w600)),
            child: Text(registered ? '✓ 책장에 있어요' : registering ? '등록하는 중…' : '책 등록하기')),
        ]));
  }
}

/// 작성: 2026-12-14 20:45 · 박건준
/// 클래스: _FeaturedPlaceholder
/// 목적: 대표 카드 자리 표시(15f). 표지·제목·저자·이유 두 줄·버튼 자리를
///       옅은 회색 칸으로 그려, 결과가 와도 카드 높이가 크게 바뀌지 않는다.
///       글과 움직임은 없다(로딩 표시는 아래 막대 하나).
class _FeaturedPlaceholder extends StatelessWidget {
  /// 작성: 2026-12-14 20:45 · 박건준
  /// 함수: _FeaturedPlaceholder
  /// 목적: 자리 표시를 만든다.
  const _FeaturedPlaceholder();

  /// 작성: 2026-12-14 20:45 · 박건준
  /// 함수: build
  /// 목적: 회색 칸들을 그린다.
  @override
  Widget build(BuildContext context) {
    final fill = loadingTrackColor.withValues(alpha: .55);
    Widget bar(double width, double height) => FractionallySizedBox(alignment: Alignment.centerLeft,
      widthFactor: width, child: Container(height: height,
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(height / 2))));
    return Semantics(key: const ValueKey('recommend-featured-placeholder'), label: '대표 추천 자리',
      child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 70, height: 104,
            decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 18),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 4),
            bar(.6, 14),
            const SizedBox(height: 8),
            bar(.35, 10),
            const SizedBox(height: 14),
            bar(1, 9),
            const SizedBox(height: 7),
            bar(.75, 9),
          ])),
        ]),
        const SizedBox(height: 16),
        Container(height: 42, decoration: ShapeDecoration(color: fill, shape: const StadiumBorder())),
      ])));
  }
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-14 04:30 · 박건준
/// 클래스: RecommendationGrid
/// 목적: 추천 책 격자(좁으면 2열, 아니면 3열): 표지·제목·저자와 특별판·전에
///       추천했던 책·책장에 있음 표시. 누르면 `onOpen`(추천 이유 시트).
///       15d에 취향 저격 화면에서 꺼내 레시피 결과와 같이 쓴다(D15).
class RecommendationGrid extends StatelessWidget {
  /// 작성: 2026-12-14 04:30 · 박건준
  /// 함수: RecommendationGrid
  /// 목적: 격자를 만든다.
  /// 인자: items — 추천 책
  ///       onOpen — 책을 누르면
  ///       registered — 책장에 있는 책이면 true를 돌려준다. 없으면 표시 없음
  const RecommendationGrid({super.key, required this.items, required this.onOpen, this.registered});
  final List<RecommendedBook> items;
  final ValueChanged<RecommendedBook> onOpen;
  final bool Function(RecommendedBook item)? registered;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 00:45 · 박건준
  /// 함수: build
  /// 목적: 너비로 열 수와 표지 크기를 정해 격자를 그린다.
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final columns = constraints.maxWidth < 260 ? 2 : 3;
    final width = (constraints.maxWidth - (columns - 1) * 16) / columns;
    final coverWidth = math.min(92.0, width);
    final coverHeight = coverWidth * 1.48;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero,
      itemCount: items.length, gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns, crossAxisSpacing: 16, mainAxisSpacing: 24,
        mainAxisExtent: coverHeight + 95 * scale),
      itemBuilder: (_, index) {
        final item = items[index];
        return Semantics(button: true, label: '${item.book.title}, ${item.book.author}, 추천 이유 보기',
          child: InkWell(key: ValueKey('recommend-book-${item.bookKey}'), onTap: () => onOpen(item),
            borderRadius: BorderRadius.circular(5),
            child: Align(alignment: Alignment.topCenter, child: SizedBox(width: coverWidth,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RecommendationCover(book: item.book, width: coverWidth, height: coverHeight),
                const SizedBox(height: 14),
                Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, height: 1.35, fontWeight: FontWeight.w400, color: AppColors.black)),
                const SizedBox(height: 5),
                Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, height: 1.3, color: AppColors.grayAuthor)),
                if (item.editionLabel != null) Padding(padding: const EdgeInsets.only(top: 5),
                  child: Text(item.editionLabel!, key: ValueKey('recommend-edition-${item.bookKey}'),
                    style: const TextStyle(fontSize: 9, color: AppColors.primary))),
                if (item.seenBefore) const Padding(padding: EdgeInsets.only(top: 5),
                  child: Text('전에 추천했던 책', style: TextStyle(fontSize: 9, color: recommendationMuted))),
                if (registered?.call(item) ?? false) const Padding(padding: EdgeInsets.only(top: 5),
                  child: Text('✓ 책장에 있음', style: TextStyle(fontSize: 9, color: AppColors.primary))),
              ])))));
      });
  });
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-14 04:30 · 박건준
/// 클래스: RecommendationCover
/// 목적: 추천 화면의 표지. 원본 그림이나 앱 공용 `BookCover`를 바꾸지 않고
///       같은 틀로 그린다. 표지가 없으면 제목을 쓴 대체 그림을 그린다.
///       15d에 취향 저격 화면의 `_CoverArt`를 옮겨 공용으로 쓴다.
class RecommendationCover extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 04:30 · 박건준
  /// 함수: RecommendationCover
  /// 목적: 표지 위젯을 만든다.
  /// 인자: book — 책
  ///       width — 너비
  ///       height — 높이
  ///       shadow — 그림자를 그리면 true
  ///       contain — 잘리지 않게 다 보이면 true(아니면 꽉 채움)
  const RecommendationCover({super.key, required this.book, required this.width, required this.height,
    this.shadow = true, this.contain = false});
  final ShelfBook book;
  final double width, height;
  final bool shadow, contain;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _placeholder
  /// 목적: 표지가 없을 때 제목을 쓴 대체 그림.
  Widget _placeholder() => Container(padding: const EdgeInsets.all(5),
    decoration: const BoxDecoration(color: Color(0xFFE4E7D9),
      border: Border(left: BorderSide(color: Color(0xFFB0B99A), width: 3))),
    child: Center(child: Text(book.title, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
      style: TextStyle(fontSize: width < 50 ? 7 : 10, height: 1.4, color: AppColors.primary))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:56 · 박건준
  /// 함수: build
  /// 목적: `https` 주소면 표지를 읽어 그리고, 아니면 대체 그림을 그린다.
  ///       그림자는 앱 표지 기본(2·4·6·20%, `AppShapes.coverShadow`, 15g)이다.
  @override Widget build(BuildContext context) {
    final url = book.cover.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(url);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Semantics(image: true, label: '${book.title} 책 표지', child: Container(width: width, height: height,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(3),
        boxShadow: shadow ? AppShapes.coverShadow : null),
      child: ClipRRect(borderRadius: BorderRadius.circular(3), child: valid
        ? Image.network(url, width: width, height: height, fit: contain ? BoxFit.contain : BoxFit.cover,
            excludeFromSemantics: true, loadingBuilder: (_, child, progress) => progress == null ? child : _placeholder(),
            errorBuilder: (_, _, _) => _placeholder())
        : _placeholder())));
  }
}
