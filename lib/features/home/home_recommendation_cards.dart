import 'package:flutter/material.dart';
import '../../core/design/app_colors.dart';

/// 작성: 2026-12-02 01:16 · 박건준
/// 수정: 2026-12-14 23:45 · 박건준
/// 함수: showHomeRecommendationSheet
/// 목적: 홈 "도서 추천" 버튼의 아래 시트. "도서 추천"과 설명 두 줄, 추천 카드
///       두 장(취향 저격·오늘의 메뉴)을 두고, 카드를 누르면 시트를 닫은 뒤 그
///       화면으로 간다. 손잡이·닫기는 시스템 기본(끌어내리기·바깥 누르기)이다.
///       베스트셀러 카드는 만들지 않는다(12f D10).
/// 인자: context — 시트를 띄울 위치
///       onTaste — 취향 저격 화면 열기
///       onRecipe — AI 도서 레시피 화면 열기
/// 근거: 기획 — 피그마 수정안 7장·캡처 21 왼쪽, 12f 결정 D10
Future<void> showHomeRecommendationSheet(BuildContext context, {required VoidCallback onTaste,
    required VoidCallback onRecipe}) => showModalBottomSheet<void>(
  context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true,
  backgroundColor: AppColors.background,
  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .65),
  builder: (sheet) => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('도서 추천', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: AppColors.black)),
      const SizedBox(height: 6),
      const Text('읽은 책을 기반으로 추천받거나\n오늘 기분에 맞는 책을 골라 보세요.',
          style: TextStyle(fontSize: 10, height: 1.5, fontWeight: FontWeight.w500, color: AppColors.grayLight)),
      const SizedBox(height: 18),
      HomeRecommendationCards(
        onTaste: () { Navigator.pop(sheet); onTaste(); },
        onRecipe: () { Navigator.pop(sheet); onRecipe(); }),
    ])));

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:57 · 박건준
/// 클래스: HomeRecommendationCards
/// 목적: 도서 추천 카드 두 장(흰색 취향 저격, 연노랑 오늘의 메뉴). 좁거나
///       글자가 크면 세로로 쌓는다. 12c부터 홈 도서 추천 시트 안에 둔다.
/// 근거: 기획 — 피그마 수정안 캡처 21 왼쪽(글만 있는 두 카드)
class HomeRecommendationCards extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: HomeRecommendationCards
  /// 목적: 추천 카드 묶음을 만든다.
  /// 인자: onTaste — 취향 저격 카드를 누르면 부른다
  ///       onRecipe — AI 도서 레시피 카드를 누르면 부른다
  const HomeRecommendationCards({super.key, required this.onTaste, required this.onRecipe});
  final VoidCallback onTaste, onRecipe;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:57 · 박건준
  /// 함수: build
  /// 목적: 두 카드를 만들고 너비에 따라 가로 또는 세로로 놓는다.
  @override Widget build(BuildContext context) {
    final taste = _RecommendationCard(key: const ValueKey('recommend-card-taste'), title: '취향 저격',
      subtitle: '내가 등록한 책을\n기반으로 한 추천', background: Colors.white,
      border: AppColors.buttonBorder, onTap: onTaste);
    final recipe = _RecommendationCard(key: const ValueKey('recommend-card-recipe'), title: '오늘의 메뉴',
      subtitle: '기분·분위기로 고르는\nAI 도서 레시피', background: const Color(0xFFF8F0C8),
      border: const Color(0xFFEDE2B0), onTap: onRecipe);
    // 글자 크기를 반영한 너비가 240보다 좁으면 세로로 쌓는다
    return LayoutBuilder(builder: (context, bounds) {
      if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 240) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [taste, const SizedBox(height: 12), recipe]);
      }
      return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Expanded(child: taste), const SizedBox(width: 10), Expanded(child: recipe)]));
    });
  }
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:57 · 박건준
/// 클래스: _RecommendationCard
/// 목적: 추천 카드 한 장(왼쪽 위 제목·부제). 12f에서 캐릭터 그림을 뺐다
///       (캡처 21. 그림 파일은 지우지 않는다).
class _RecommendationCard extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:57 · 박건준
  /// 함수: _RecommendationCard
  /// 목적: 카드를 만든다.
  /// 인자: title — 카드 제목
  ///       subtitle — 부제
  ///       background — 바탕색
  ///       border — 테두리 색
  ///       onTap — 누르면 할 일
  const _RecommendationCard({super.key, required this.title, required this.subtitle,
    required this.background, required this.border, required this.onTap});
  final String title, subtitle;
  final Color background, border;
  final VoidCallback onTap;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 23:45 · 박건준
  /// 함수: build
  /// 목적: 눌리는 둥근 카드를 그린다. 화면 읽기에는 제목과 부제를 함께 알린다.
  @override Widget build(BuildContext context) => Semantics(button: true,
    label: '$title, ${subtitle.replaceAll('\n', ' ')}', excludeSemantics: true, child: Material(color: background,
      shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(15)),
        side: BorderSide(color: border)), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 120),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 18, height: 1.25,
              fontWeight: FontWeight.w500, color: AppColors.black)),
            const SizedBox(height: 8),
            Text(subtitle, style: const TextStyle(fontSize: 10, height: 1.45, fontWeight: FontWeight.w500,
              color: AppColors.grayLight)),
          ]))))));
}
