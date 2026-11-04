import 'recipe_flow_page.dart';
import 'recipe_sprite.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'recipe_pot_page.dart';
export 'recipe_flow_page.dart' show RecipeQuestionnairePage, openRecipeQuestionnaire;

const _paper = Color(0xFFFAF7F0);
const _sage = Color(0xFF99AA7D);
const _ink = Color(0xFF4F5043);

AppBar _bar(String title, {VoidCallback? back}) => AppBar(
  title: Text(title, style: const TextStyle(fontSize: 14, color: _sage)),
  centerTitle: true, backgroundColor: _paper, surfaceTintColor: Colors.transparent,
  leading: back == null ? null : IconButton(onPressed: back,
    tooltip: '뒤로', icon: const Icon(Icons.chevron_left, color: _ink)));

class BookTastePage extends StatelessWidget {
  const BookTastePage({super.key, required this.uid, required this.name, required this.onHistory});
  final String uid, name;
  final VoidCallback onHistory;
  Widget _choice(String title, String description, VoidCallback tap, Color color) =>
    Padding(padding: const EdgeInsets.only(bottom: 22), child: Material(
      color: color, elevation: 1.5, shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFE5E2DC))),
      child: InkWell(onTap: tap, borderRadius: BorderRadius.circular(24),
        child: Container(width: double.infinity, constraints: const BoxConstraints(minHeight: 184),
          padding: const EdgeInsets.all(24), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _ink)),
              const SizedBox(height: 9),
              Text(description, style: const TextStyle(fontSize: 12, color: Color(0xFF89887E), height: 1.6)),
            ])))));
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: _paper,
    appBar: _bar('마이페이지'),
    body: SafeArea(top: false, child: ListView(padding: const EdgeInsets.fromLTRB(24, 28, 24, 24), children: [
      Text('$name님을 위한 맞춤 도서 추천', style: const TextStyle(fontWeight: FontWeight.bold, color: _ink)),
      const SizedBox(height: 30),
      _choice('읽은 책을 바탕으로 추천받기', '지금까지 읽은 책을 바탕으로\n새로운 책을 추천해 드려요.', onHistory, Colors.white),
      _choice('AI 도서 레시피 추천받기', '원하는 분위기와 취향을 담아\n책을 추천해 드려요.', () {
        if (FirebaseAuth.instance.currentUser?.uid != uid) return;
        openRecipePot(context, uid: uid);
      }, const Color(0xFFF5F5F3)),
    ])));
}

class RecipePng extends StatelessWidget {
  const RecipePng({super.key, required this.path, this.symbol = '♧', this.size = 48});
  final String path, symbol;
  final double size;
  @override Widget build(BuildContext context) {
    final id = path.split('/').last.replaceFirst('.png', '');
    if (RecipeSprite.supports(id)) return RecipeSprite(id: id, size: size);
    if (id == 'frog_chef' || id == 'frog_recipe_done') return RecipeChef(size: size);
    return Image.asset(path,
    width: size, height: size, fit: BoxFit.contain, excludeFromSemantics: true,
    errorBuilder: (_, __, ___) => SizedBox(width: size, height: size,
      child: Center(child: Text(symbol, style: TextStyle(fontSize: size * .65, color: _sage)))));
  }
}

