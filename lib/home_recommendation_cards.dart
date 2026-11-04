import 'package:flutter/material.dart';

class HomeRecommendationCards extends StatelessWidget {
  const HomeRecommendationCards({super.key, required this.onTaste, required this.onRecipe});
  final VoidCallback onTaste, onRecipe;

  @override Widget build(BuildContext context) {
    final taste = _RecommendationCard(title: '취향 저격', subtitle: '읽은 책 기반 추천',
      background: Colors.white, border: const Color(0xFFECE6DB),
      onTap: onTaste, character: Container(width: 60, height: 60,
        child: Image.asset('assets/images/best.png', fit: BoxFit.contain,
          filterQuality: FilterQuality.high, excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => const Icon(Icons.menu_book, color: Color(0xFF6B7D4A)))));
    final recipe = _RecommendationCard(title: '오늘의 메뉴', subtitle: 'AI 도서 레시피',
      background: const Color(0xFFF8F4DA), border: const Color(0xFFECE4BF),
      onTap: onRecipe, character: Image.asset('assets/images/recipe_result_chef.png',
        width: 60, height: 60, fit: BoxFit.contain, filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => const Icon(Icons.restaurant, size: 42, color: Color(0xFF8B9B62))));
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

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({required this.title, required this.subtitle,
    required this.background, required this.border, required this.character, required this.onTap});
  final String title, subtitle;
  final Color background, border;
  final Widget character;
  final VoidCallback onTap;
  @override Widget build(BuildContext context) => Semantics(button: true,
    label: '$title, $subtitle', child: Material(color: background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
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
