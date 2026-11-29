import 'package:flutter/material.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 클래스: HomeRecommendationCards
/// 목적: 홈의 도서 추천 카드 두 장(취향 저격, AI 도서 레시피). 좁거나 글자가
///       크면 세로로 쌓는다.
class HomeRecommendationCards extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: HomeRecommendationCards
  /// 목적: 추천 카드 묶음을 만든다.
  /// 인자: onTaste — 취향 저격 카드를 누르면 부른다
  ///       onRecipe — AI 도서 레시피 카드를 누르면 부른다
  const HomeRecommendationCards({super.key, required this.onTaste, required this.onRecipe});
  final VoidCallback onTaste, onRecipe;

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 두 카드를 만들고 너비에 따라 가로 또는 세로로 놓는다.
  @override Widget build(BuildContext context) {
    final taste = _RecommendationCard(title: '취향 저격', subtitle: '읽은 책 기반 추천',
      background: Colors.white, border: const Color(0xFFECE6DB),
      onTap: onTaste, character: SizedBox(width: 60, height: 60,
        child: Image.asset('assets/images/best.png', fit: BoxFit.contain,
          filterQuality: FilterQuality.high, excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const Icon(Icons.menu_book, color: Color(0xFF6B7D4A)))));
    final recipe = _RecommendationCard(title: '오늘의 메뉴', subtitle: 'AI 도서 레시피',
      background: const Color(0xFFF8F4DA), border: const Color(0xFFECE4BF),
      onTap: onRecipe, character: Image.asset('assets/images/recipe_result_chef.png',
        width: 60, height: 60, fit: BoxFit.contain, filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const Icon(Icons.restaurant, size: 42, color: Color(0xFF8B9B62))));
    // 글자 크기를 반영한 너비가 240보다 좁으면 세로로 쌓는다
    return LayoutBuilder(builder: (context, bounds) {
      if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 240) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [taste, const SizedBox(height: 12), recipe]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: taste), const SizedBox(width: 10), Expanded(child: recipe)]);
    });
  }
}

/// 작성: 기존 개발팀
/// 클래스: _RecommendationCard
/// 목적: 추천 카드 한 장(제목·부제, 오른쪽 아래 캐릭터 그림).
class _RecommendationCard extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: _RecommendationCard
  /// 목적: 카드를 만든다.
  /// 인자: title — 카드 제목
  ///       subtitle — 부제
  ///       background — 바탕색
  ///       border — 테두리 색
  ///       character — 오른쪽 아래 그림
  ///       onTap — 누르면 할 일
  const _RecommendationCard({required this.title, required this.subtitle,
    required this.background, required this.border, required this.character, required this.onTap});
  final String title, subtitle;
  final Color background, border;
  final Widget character;
  final VoidCallback onTap;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 눌리는 둥근 카드를 그린다. 화면 읽기에는 제목과 부제를 함께 알린다.
  @override Widget build(BuildContext context) => Semantics(button: true,
    label: '$title, $subtitle', child: Material(color: background,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.radiusCard,
        side: BorderSide(color: border)), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 116),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 18, height: 1.25,
                fontWeight: FontWeight.w800, color: Color(0xFF332B20))),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF999383))),
            ]),
            const SizedBox(height: 10),
            Align(alignment: Alignment.bottomRight, child: SizedBox(height: 60,
              child: Align(alignment: Alignment.bottomRight, child: character))),
          ]))))));
}
