import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Source rectangles exclude the sheet's baked-in captions.
/// The original transparent PNGs are retained without resizing or regeneration.
class RecipeSprite extends StatelessWidget {
  const RecipeSprite({super.key, required this.id, this.size = 48});
  final String id;
  final double size;
  static const _options = 'assets/images/recipe_options_clean.png';
  static const _kitchen = 'assets/images/recipe_kitchen_sheet.png';
  static const crops = <String, Rect>{
    'mood_happy': Rect.fromLTRB(35, 75, 265, 295),
    'mood_tired': Rect.fromLTRB(295, 110, 530, 295),
    'mood_complex': Rect.fromLTRB(535, 65, 790, 295),
    'mood_excited': Rect.fromLTRB(765, 75, 1025, 295),
    'mood_calm': Rect.fromLTRB(1290, 85, 1510, 295),
    'genre_novel': Rect.fromLTRB(300, 350, 520, 540),
    'genre_essay': Rect.fromLTRB(565, 340, 755, 540),
    'genre_fantasy': Rect.fromLTRB(765, 330, 1040, 545),
    'genre_romance': Rect.fromLTRB(1060, 355, 1275, 545),
    'genre_mystery': Rect.fromLTRB(1310, 345, 1495, 545),
    'genre_growth': Rect.fromLTRB(65, 570, 255, 765),
    'tone_healing': Rect.fromLTRB(280, 570, 525, 775),
    'tone_warm': Rect.fromLTRB(540, 590, 775, 770),
    'tone_deep': Rect.fromLTRB(800, 575, 1005, 775),
    'tone_thrilling': Rect.fromLTRB(1060, 575, 1255, 775),
    'tone_fun': Rect.fromLTRB(1290, 585, 1490, 775),
    'tone_moving': Rect.fromLTRB(35, 800, 250, 965),
    'goal_knowledge': Rect.fromLTRB(265, 800, 480, 970),
    'goal_hobby': Rect.fromLTRB(480, 795, 680, 970),
    'goal_comfort': Rect.fromLTRB(690, 800, 885, 970),
    'goal_growth': Rect.fromLTRB(905, 805, 1060, 975),
    'goal_relationship': Rect.fromLTRB(1090, 805, 1295, 980),
    // No sad/lonely/rest face was supplied: use quiet-colored recipe bottles.
    'mood_sad': Rect.fromLTRB(661, 321, 873, 582),
    'mood_lonely': Rect.fromLTRB(1235,  40, 1461, 313),
    'mood_anxious': Rect.fromLTRB(371,  40, 594, 313),
    'goal_rest': Rect.fromLTRB( 80, 321, 310, 582),
    'bottle_green': Rect.fromLTRB( 80,  40, 310, 313),
    'bottle_blue': Rect.fromLTRB(371,  40, 594, 313),
    'bottle_pink': Rect.fromLTRB(661,  40, 873, 313),
    'bottle_yellow': Rect.fromLTRB(944,  40, 1165, 313),
    'chef_hat': Rect.fromLTRB(1260, 610, 1508, 820),
    'recipe_pot': Rect.fromLTRB(350, 608, 640, 820),
  };
  static bool supports(String id) => crops.containsKey(id);
  @override Widget build(BuildContext context) {
    final rect = crops[id]!;
    final kitchen = id.startsWith('bottle_') || id == 'chef_hat' || id == 'recipe_pot' ||
      ['mood_sad', 'mood_lonely', 'mood_anxious', 'goal_rest'].contains(id);
    final scale = size / math.max(rect.width, rect.height);
    // Clip to the source rectangle itself, not the larger square cell.
    // Otherwise neighboring captions leak into the vertical centering margin.
    return SizedBox(width: size, height: size,
      child: ExcludeSemantics(child: Center(child: SizedBox(
        width: rect.width * scale, height: rect.height * scale,
        child: ClipRect(child: Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned(left: -rect.left * scale, top: -rect.top * scale,
            width: 1536 * scale, height: 1024 * scale,
            child: Image.asset(kitchen ? _kitchen : _options, fit: BoxFit.fill)),
        ])),
      ))));
  }
}

class RecipeChef extends StatelessWidget {
  const RecipeChef({super.key, this.size = 96});
  final double size;
  @override Widget build(BuildContext context) => SizedBox(width: size, height: size,
    child: Stack(children: [
      Positioned(left: size * .12, right: size * .12, top: size * .22, bottom: 0,
        child: Image.asset('assets/images/frog_reading.png', fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => RecipeSprite(id: 'recipe_pot', size: size * .75))),
      Positioned(top: 0, left: size * .28,
        child: RecipeSprite(id: 'chef_hat', size: size * .43)),
    ]));
}

/// Font-independent, two-leaf sprout for the recipe headings.
class RecipeSprout extends StatelessWidget {
  const RecipeSprout({super.key, this.mirrored = false});
  final bool mirrored;
  @override Widget build(BuildContext context) => ExcludeSemantics(
    child: Transform.flip(flipX: mirrored,
      child: const SizedBox(width: 21, height: 24,
        child: CustomPaint(painter: _RecipeSproutPainter()))));
}
class _RecipeSproutPainter extends CustomPainter {
  const _RecipeSproutPainter();
  @override void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 26);
    final outline = Paint()..color = const Color(0xFF7C8857)
      ..style = PaintingStyle.stroke..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    final left = Path()..moveTo(12, 18)
      ..cubicTo(2, 21, 1, 12, 5, 11)
      ..cubicTo(9, 10, 13, 14, 12, 18)..close();
    final right = Path()..moveTo(12, 17)
      ..cubicTo(9, 11, 12, 4, 16, 4)
      ..cubicTo(22, 4, 21, 14, 12, 17)..close();
    canvas.drawPath(left, Paint()..color = const Color(0xFFB1BE82));
    canvas.drawPath(right, Paint()..color = const Color(0xFF9FAC70));
    canvas.drawPath(left, outline); canvas.drawPath(right, outline);
    canvas.drawPath(Path()..moveTo(16, 23)..quadraticBezierTo(12, 20, 12, 15), outline);
    canvas.restore();
  }
  @override bool shouldRepaint(covariant _RecipeSproutPainter oldDelegate) => false;
}
