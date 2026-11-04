import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'recipe_shelf_batch.dart';

const recipeCompletionPaper = Color(0xFFF8F6F0);
const _green = Color(0xFF6C804D);
const _ink = Color(0xFF302F29);
const _muted = Color(0xFF898173);
const _line = Color(0xFFE8E2D6);

/// The page shows real repository receipts; it never uses demo books or counts.
class RecipeShelfCompletion extends StatelessWidget {
  const RecipeShelfCompletion({super.key, required this.books, required this.onShelf,
    required this.onHome, required this.onCookAgain});
  final List<RecipeShelfBook> books;
  final VoidCallback onShelf, onHome, onCookAgain;

  @override Widget build(BuildContext context) {
    final added = books.where((entry) => entry.addedNow).toList();
    final existing = books.length - added.length;
    final visible = added.isNotEmpty ? added : books;
    final single = visible.length == 1;
    return ColoredBox(color: recipeCompletionPaper, child: SafeArea(
      child: LayoutBuilder(builder: (context, bounds) {
        final width = math.min(bounds.maxWidth, 460.0);
        final chefSize = (width * .32).clamp(104.0, 156.0).toDouble();
        final topSpace = (bounds.maxHeight * (single ? .15 : .07)).clamp(20.0, 136.0).toDouble();
        return SingleChildScrollView(key: const PageStorageKey('recipe-shelf-completion'),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 420,
            minHeight: math.max(0.0, bounds.maxHeight - 44)),
            child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: topSpace),
                Center(child: Image.asset('assets/images/recipe_result_chef.png',
                  key: const ValueKey('recipe-completion-chef'),
                  width: chefSize, height: chefSize, fit: BoxFit.contain,
                  filterQuality: FilterQuality.high, excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => SizedBox(width: chefSize, height: chefSize,
                    child: const Center(child: Text('🐸', style: TextStyle(fontSize: 72)))))),
                const SizedBox(height: 23),
                Semantics(liveRegion: true, child: Text(added.isNotEmpty
                  ? '${added.length}권을 책장에 담았어!'
                  : books.isNotEmpty ? '이미 책장에 있는 책이야!' : '아직 담은 책이 없어',
                  key: const ValueKey('recipe-completion-title'), textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, height: 1.4, color: _ink))),
                const SizedBox(height: 10),
                Text(books.isEmpty ? '다시 요리해서 마음에 드는 책을 골라 봐.'
                  : added.isEmpty ? '전에 담아 둔 책이야.\n책장에서 꺼내 볼 수 있어 🐸'
                  : '읽고 싶을 때 꺼내 봐.\n펼치는 순간 개굴이가 먼저 말 걸게 🐸',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, height: 1.65, color: _muted)),
                const SizedBox(height: 27),
                for (var i = 0; i < visible.length; i++) Padding(
                  padding: EdgeInsets.only(bottom: i == visible.length - 1 ? 0 : 12),
                  child: _SavedRecipeBook(entry: visible[i], single: single, colorIndex: i)),
                if (added.isNotEmpty && existing > 0) Padding(padding: const EdgeInsets.only(top: 12),
                  child: Text('이미 책장에 있던 $existing권은 그대로 두었어.', textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, height: 1.5, color: _muted))),
              ]),
              Padding(padding: const EdgeInsets.only(top: 32), child: _CompletionActions(
                onShelf: onShelf, onHome: onHome, onCookAgain: onCookAgain)),
            ]))));
      })));
  }
}

class _SavedRecipeBook extends StatelessWidget {
  const _SavedRecipeBook({required this.entry, required this.single, required this.colorIndex});
  final RecipeShelfBook entry;
  final bool single;
  final int colorIndex;
  @override Widget build(BuildContext context) {
    final tags = entry.ingredients.where((text) => text.trim().isNotEmpty).toSet().take(2).toList();
    final inset = single ? 13.0 : 14.0;
    final badgeFont = MediaQuery.textScalerOf(context).scale(10);
    final topInset = badgeFont > 13 ? math.max(inset, badgeFont * 1.2 + 3) : inset;
    return Stack(clipBehavior: Clip.none, children: [
      Container(key: ValueKey('recipe-saved-book-${entry.book.documentId}'),
        padding: EdgeInsets.fromLTRB(inset, topInset, inset, inset),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          _RecipeSavedCover(entry: entry, width: single ? 56 : 40, colorIndex: colorIndex),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(entry.book.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
              height: 1.4, color: _ink)),
            if (entry.book.author.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
              child: Text(entry.book.author, style: const TextStyle(fontSize: 12, height: 1.5, color: _muted))),
            if (single && tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6),
              child: Wrap(spacing: 4, runSpacing: 4, children: [for (final tag in tags)
                Container(key: ValueKey('recipe-saved-tag-$tag'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFFFAF3D7), borderRadius: BorderRadius.circular(12)),
                  child: Text(tag, style: const TextStyle(fontSize: 10, height: 1.25, color: Color(0xFF91805A)))),
              ])),
          ])),
        ])),
      Positioned(top: -7, right: 12, child: Semantics(label: entry.addedNow ? '이번에 새로 담은 책' : '이미 등록된 책',
        child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(color: const Color(0xFF7E914F), borderRadius: BorderRadius.circular(12)),
          child: Text(entry.addedNow ? 'NEW' : '책장에 있음',
            style: const TextStyle(fontSize: 10, height: 1.2, color: Colors.white, fontWeight: FontWeight.w700))))),
    ]);
  }
}

class _RecipeSavedCover extends StatelessWidget {
  const _RecipeSavedCover({required this.entry, required this.width, required this.colorIndex});
  final RecipeShelfBook entry;
  final double width;
  final int colorIndex;
  static const palettes = [
    [Color(0xFFDDBFA9), Color(0xFF9274AF)],
    [Color(0xFFBDCFB0), Color(0xFF799881)],
    [Color(0xFFE8E2C5), Color(0xFFC89B7E)],
  ];
  Widget _placeholder() => DecoratedBox(decoration: BoxDecoration(
    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: palettes[colorIndex % palettes.length]),
    border: Border(left: BorderSide(color: const Color(0x2273614D), width: width * .06))),
    child: const SizedBox.expand());
  @override Widget build(BuildContext context) {
    final url = entry.book.cover.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(url);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Semantics(label: '${entry.book.title} 표지', image: true, child: Container(
      width: width, height: width * 1.43, decoration: const BoxDecoration(boxShadow: [
        BoxShadow(color: Color(0x24000000), blurRadius: 5, offset: Offset(1, 3))]),
      child: ClipRRect(borderRadius: BorderRadius.circular(3), child: valid
        ? Image.network(url, fit: BoxFit.cover, filterQuality: FilterQuality.high, excludeFromSemantics: true,
          loadingBuilder: (_, child, progress) => progress == null ? child : _placeholder(),
          errorBuilder: (_, __, ___) => _placeholder()) : _placeholder())));
  }
}

class _CompletionActions extends StatelessWidget {
  const _CompletionActions({required this.onShelf, required this.onHome, required this.onCookAgain});
  final VoidCallback onShelf, onHome, onCookAgain;
  Widget _secondary(String label, String keyName, VoidCallback tap) => OutlinedButton(
    key: ValueKey(keyName), onPressed: tap,
    style: OutlinedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _ink,
      side: const BorderSide(color: Color(0xFFDDD5C7)), minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
    child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.4)));
  @override Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    FilledButton(key: const ValueKey('recipe-completion-shelf'), onPressed: onShelf,
      style: FilledButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white,
        minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      child: const Text('📚 책장에서 보기', textAlign: TextAlign.center,
        style: TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w700))),
    const SizedBox(height: 8),
    LayoutBuilder(builder: (context, bounds) {
      final home = _secondary('홈으로', 'recipe-completion-home', onHome);
      final again = _secondary('🍳 한 번 더 요리', 'recipe-completion-again', onCookAgain);
      if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 260) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [home, const SizedBox(height: 8), again]);
      }
      return Row(children: [Expanded(child: home), const SizedBox(width: 8), Expanded(child: again)]);
    }),
  ]);
}
