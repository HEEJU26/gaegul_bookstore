import 'package:flutter/material.dart';
import 'frog_bounce_game.dart';

/// 홈 화면 "내 책장" 아래에 넣는 띠: "심심하면 나 튕겨 줄래? 🪷"
/// 사용: const PondStrip()
class PondStrip extends StatefulWidget {
  const PondStrip({super.key});
  @override
  State<PondStrip> createState() => _PondStripState();
}

class _PondStripState extends State<PondStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  int _best = 0;

  @override
  void initState() {
    super.initState();
    _loadBest();
  }

  Future<void> _loadBest() async {
    final b = await FrogBounceGame.loadBest();
    if (mounted) setState(() => _best = b);
  }

  @override
  void dispose() { _hop.dispose(); super.dispose(); }

  Future<void> _open() async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const FrogBounceGame()));
    _loadBest(); // 게임에서 돌아오면 최고 점수 다시 읽기
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFBF3D6), // 연한 노랑 (도서 추천 카드와 같은 톤)
      shape: const StadiumBorder(side: BorderSide(color: Color(0xFFF0E3B6))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
          child: Row(children: [
            // 동그란 연못 + 통통 뛰는 개굴이
            Container(
              width: 70, height: 70,
              decoration: const BoxDecoration(shape: BoxShape.circle,
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                      colors: [Color(0xFFFBF3D6), Color(0xFFFBF3D6)])),
              clipBehavior: Clip.antiAlias,
              child: Stack(alignment: Alignment.bottomCenter, children: [
                Positioned(bottom: 8, child: Container(width: 48, height: 12,
                    decoration: const BoxDecoration(color: Color(0xFF7FB04F),
                        borderRadius: BorderRadius.all(Radius.elliptical(24, 6))))),
                AnimatedBuilder(animation: _hop, builder: (_, child) {
                  // 0~1 사이에서 한 번 폴짝
                  final t = _hop.value;
                  final up = t < .5 ? Curves.easeOut.transform(t * 2) : Curves.easeIn.transform((1 - t) * 2);
                  return Positioned(bottom: 12 + up * 14, child: child!);
                }, child: const GaegulFrogImage(size: 38)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('심심하면 나 튕겨 줄래? 🪷',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF3A332B))),
              const SizedBox(height: 3),
              Text(_best > 0 ? '개굴이 튕기기 · 최고 $_best점' : '개굴이 튕기기 · 미니게임',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF8A7A50))),
            ])),
            const Icon(Icons.chevron_right, color: Color(0xFF4E6B3E)),
          ]),
        ),
      ),
    );
  }
}