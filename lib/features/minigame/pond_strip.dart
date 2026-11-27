import 'package:flutter/material.dart';
import 'frog_bounce_game.dart';

/// 작성: 기존 개발팀
/// 클래스: PondStrip
/// 목적: 홈 화면 "내 책장" 아래의 미니게임 띠("심심하면 나 튕겨 줄래? 🪷").
///       통통 뛰는 개굴이와 최고 점수를 보여 주고, 누르면 `FrogBounceGame`을
///       연다.
/// 근거: 기획 — 최종기획서 3장. 미니게임은 마이페이지로 옮기고 홈 하단은
///       오늘의 이야기로 바꾼다(03단계)
class PondStrip extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: PondStrip
  /// 목적: 미니게임 띠를 만든다.
  const PondStrip({super.key});

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 뛰는 움직임과 최고 점수를 가진 `_PondStripState`를 만든다.
  @override
  State<PondStrip> createState() => _PondStripState();
}

/// 작성: 기존 개발팀
/// 클래스: _PondStripState
/// 목적: 개굴이 뛰는 움직임을 반복하고 최고 점수를 읽는다.
class _PondStripState extends State<PondStrip> with SingleTickerProviderStateMixin {
  /// 1.4초마다 한 번 뛰는 움직임
  late final AnimationController _hop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  /// 기기에 저장된 최고 점수. 0이면 아직 기록 없음
  int _best = 0;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 처음 만들 때 최고 점수를 읽는다.
  @override
  void initState() {
    super.initState();
    _loadBest();
  }

  /// 작성: 기존 개발팀
  /// 함수: _loadBest
  /// 목적: 기기에 저장된 최고 점수를 읽어 보여 준다.
  Future<void> _loadBest() async {
    final b = await FrogBounceGame.loadBest();
    if (mounted) setState(() => _best = b);
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 반복 움직임을 정리한다.
  @override
  void dispose() { _hop.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _open
  /// 목적: 게임 화면을 열고, 돌아오면 최고 점수를 다시 읽는다.
  Future<void> _open() async {
    // → 로직 이동: FrogBounceGame()
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const FrogBounceGame()));
    _loadBest(); // 게임에서 돌아오면 최고 점수를 다시 읽는다
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 연못 그림과 뛰는 개굴이, 안내 문구, 화살표를 한 줄로 그린다.
  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFBF3D6), // 연한 노랑(도서 추천 카드와 같은 톤)
      shape: const StadiumBorder(side: BorderSide(color: Color(0xFFF0E3B6))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
          child: Row(children: [
            // 동그란 연못과 통통 뛰는 개굴이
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
                  // 0~1 사이에서 한 번 폴짝 뛴다
                  final t = _hop.value;
                  final up = t < .5 ? Curves.easeOut.transform(t * 2) : Curves.easeIn.transform((1 - t) * 2);
                  return Positioned(bottom: 12 + up * 14, child: child!);
                }, child: const GaegulFrogImage(size: 38)),
              ]),
            ),
            const SizedBox(width: 12),
            // 안내 문구와 최고 점수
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