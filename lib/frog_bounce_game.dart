import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 🪷 개굴이 튕기기: 연잎으로 개굴이를 튕겨서 물에 빠지지 않게 하는 미니게임.
/// 사용: Navigator.push(context, MaterialPageRoute(builder: (_) => const FrogBounceGame()));
class FrogBounceGame extends StatefulWidget {
  const FrogBounceGame({super.key});

  static const _bestKey = 'frog_bounce_best';
  static Future<int> loadBest() async =>
      (await SharedPreferences.getInstance()).getInt(_bestKey) ?? 0;
  static Future<void> _saveBest(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_bestKey, v);

  @override
  State<FrogBounceGame> createState() => _FrogBounceGameState();
}

enum _Mode { ready, play, over }

class _FrogBounceGameState extends State<FrogBounceGame> with SingleTickerProviderStateMixin {
  // 크기 (논리 픽셀)
  static const _frog = 56.0;
  static const _padH = 28.0;

  // ── 단계 3개 ──
  // 1단계: 0~29점 / 2단계: 30~49점 (빨라짐) / 3단계: 50점부터 (더 빠르고 연잎도 작아짐)
  // 높이는 비슷하게 유지되도록 중력이 세지면 튀는 힘도 같이 세져요.
  static const _levels = [
    (from: 0,  gravity: 0.32, lift: 14.5, padW: 120.0, side: 5.0, label: '1단계', msg: ''),
    (from: 30, gravity: 0.40, lift: 16.2, padW: 100.0, side: 6.0, label: '2단계', msg: '🌿 2단계! 개굴이가 빨라졌어'),
    (from: 50, gravity: 0.50, lift: 18.1, padW: 84.0,  side: 7.0, label: '3단계', msg: '🔥 3단계! 연잎이 작아졌어'),
  ];
  int get _level => _score >= 50 ? 2 : _score >= 30 ? 1 : 0;
  double get _padW => _levels[_level].padW;
  String _banner = '';

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Size _size = Size.zero;

  _Mode _mode = _Mode.ready;
  double _fx = 0, _fy = 0, _vx = 0, _vy = 0, _rot = 0, _px = 0;
  int _score = 0, _best = 0;

  double get _padTop => _size.height - 150;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    FrogBounceGame.loadBest().then((b) { if (mounted) setState(() => _best = b); });
  }

  @override
  void dispose() { _ticker.dispose(); super.dispose(); }

  void _start() {
    final r = math.Random();
    setState(() {
      _mode = _Mode.play;
      _score = 0;
      _fx = (_size.width - _frog) / 2;
      _fy = _size.height * 0.22;
      _vx = (r.nextBool() ? 1 : -1) * 1.6;
      _vy = 0;
      _rot = 0;
      _banner = '';
      _px = (_size.width - _padW) / 2;
    });
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    if (_last == Duration.zero) { _last = now; return; }
    // 60fps 기준으로 맞춰서, 기기 속도와 상관없이 같은 느낌
    final k = ((now - _last).inMicroseconds / 16667).clamp(0.5, 3.0);
    _last = now;
    final lv = _levels[_level];
    final g = lv.gravity;
    var vy = _vy + g * k, vx = _vx;
    var fx = _fx + vx * k, fy = _fy + vy * k;
    if (fx < 0) { fx = 0; vx = -vx; }
    if (fx > _size.width - _frog) { fx = _size.width - _frog; vx = -vx; }
    final cx = fx + _frog / 2;
    final bottom = fy + _frog;
    final prevBottom = _fy + _frog;
    // 개굴이 몸 어디든 연잎에 살짝만 닿아도 튕겨요. (빠르게 떨어져도 통과하지 않게 이전 위치도 확인)
    const grace = 10.0; // 닿음 판정 여유
    final touchesX = fx + _frog - grace > _px && fx + grace < _px + _padW;
    final touchesY = bottom >= _padTop && prevBottom <= _padTop + _padH;
    if (vy > 0 && touchesX && touchesY) {
      fy = _padTop - _frog;
      final off = (cx - (_px + _padW / 2)) / (_padW / 2); // 가장자리일수록 옆으로
      vx = off * lv.side;
      vy = -lv.lift; // 튀어 오르는 힘 (클수록 높이 튐)
      final before = _level;
      _score++;
      HapticFeedback.lightImpact();
      if (_level != before) _levelUp(before);
    }
    if (fy > _size.height) { _gameOver(); return; }
    setState(() { _fx = fx; _fy = fy; _vx = vx; _vy = vy; _rot += vx * 2 * k; });
  }

  void _levelUp(int before) {
    final oldW = _levels[before].padW;
    // 연잎이 작아질 때 가운데 위치는 그대로
    _px = (_px + (oldW - _padW) / 2).clamp(0.0, _size.width - _padW);
    _banner = _levels[_level].msg;
    HapticFeedback.heavyImpact();
    final shown = _banner;
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted && _banner == shown) setState(() => _banner = '');
    });
  }

  void _gameOver() {
    _ticker.stop();
    HapticFeedback.mediumImpact();
    final best = math.max(_best, _score);
    if (best > _best) FrogBounceGame._saveBest(best);
    setState(() { _mode = _Mode.over; _best = best; });
  }

  void _movePad(double x) {
    if (_mode != _Mode.play) return;
    setState(() => _px = (x - _padW / 2).clamp(0.0, _size.width - _padW));
  }

  String get _overTalk => _score >= 50 ? '3단계까지! 너 진짜 연못 챔피언이야!'
      : _score >= 30 ? '2단계 돌파! 50점이면 3단계야!'
      : _score >= 10 ? '오, 제법인데? 30점 넘으면 2단계야!' : '연잎이 미끄러웠어… 한 번 더!';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        final first = _size == Size.zero;
        _size = Size(c.maxWidth, c.maxHeight);
        if (first) _px = (_size.width - _padW) / 2;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => _movePad(d.localPosition.dx),
          onPanUpdate: (d) => _movePad(d.localPosition.dx),
          child: Stack(children: [
            // 하늘 → 연못
            Positioned.fill(child: Container(decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFF8E1), Color(0xFFFBF3D6), Color(0xFFF0E3B6)], // 연한 노랑
                    stops: [0, .55, 1])))),
            Positioned(left: 0, right: 0, top: _padTop + 40, bottom: 0,
                child: Container(decoration: const BoxDecoration(gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Color(0xFF7FB7CF), Color(0xFF5E9DB8)])))),
            const Positioned(left: 30, top: 160, child: Opacity(opacity: .35, child: Text('☁️', style: TextStyle(fontSize: 30)))),
            const Positioned(right: 40, top: 240, child: Opacity(opacity: .3, child: Text('☁️', style: TextStyle(fontSize: 22)))),
            // 연잎
            Positioned(left: _px, top: _padTop, child: Container(width: _padW, height: _padH,
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.elliptical(_padW / 2, _padH / 2)),
                    gradient: const RadialGradient(center: Alignment(0, -.2), radius: .9,
                        colors: [Color(0xFF9CCB6E), Color(0xFF5E8F3E)]),
                    boxShadow: const [BoxShadow(color: Color(0xFF4E7A33), offset: Offset(0, 6))]))),
            Positioned(left: _px + _padW / 2 - 13, top: _padTop - 14,
                child: const Text('📖', style: TextStyle(fontSize: 22))), // 연잎 위 책
            // 개굴이
            if (_mode != _Mode.ready)
              Positioned(left: _fx, top: _fy, child: Transform.rotate(angle: _rot * math.pi / 180,
                  child: const GaegulFrogImage(size: _frog))),
            // 위쪽: 닫기 + 점수
            SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Row(children: [
              _round(Icons.close, () => Navigator.maybePop(context)),
              Expanded(child: Column(children: [
                // 단계: 점수 위에 작은 알약 모양으로
                Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: const [Color(0xFF9DBB6A), Color(0xFFE0A84A), Color(0xFFD9674E)][_level],
                        borderRadius: BorderRadius.circular(999)),
                    child: Text(_levels[_level].label,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, height: 1.3))),
                const SizedBox(height: 4),
                Text('$_score', style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: Color(0xFF3A5230), height: 1)),
                Text('최고 $_best', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6E8F57))),
              ])),
              const SizedBox(width: 40),
            ]))),
            // 단계 올라갈 때 잠깐 뜨는 알림
            if (_banner.isNotEmpty && _mode == _Mode.play)
              Positioned(left: 0, right: 0, top: _size.height * .3, child: Center(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(color: const Color(0xFF3A5230), borderRadius: BorderRadius.circular(999),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))]),
                  child: Text(_banner, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white))))),
            if (_mode == _Mode.ready) _overlay(children: [
              const GaegulFrogImage(size: 96),
              const SizedBox(height: 8),
              const Text('개굴이 튕기기', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Color(0xFF3A5230))),
              const SizedBox(height: 6),
              const Text('손가락으로 연잎을 움직여서\n개굴이를 물에 빠지지 않게 해 줘!\n30점 2단계 · 50점 3단계', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF6E6658))),
              const SizedBox(height: 20),
              _button('시작하기', _start),
            ], dim: .55),
            if (_mode == _Mode.over) _overlay(children: [
              const Text('💦', style: TextStyle(fontSize: 60)),
              const Text('퐁당!', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Color(0xFF3A5230))),
              const SizedBox(height: 6),
              Text('$_score번 튕겼어 · ${_levels[_level].label} · 최고 $_best', style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 10),
              Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(16)),
                  child: Text('🐸 $_overTalk', style: const TextStyle(fontSize: 13.5))),
              const SizedBox(height: 18),
              _button('다시 하기', _start),
              TextButton(onPressed: () => Navigator.maybePop(context),
                  child: const Text('책 읽으러 가기', style: TextStyle(color: Color(0xFF6E6658)))),
            ], dim: .85),
          ]),
        );
      }),
    );
  }

  Widget _overlay({required List<Widget> children, required double dim}) => Positioned.fill(
      child: Container(color: const Color(0xFFFBF3D6).withValues(alpha: dim),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: children)));

  Widget _button(String label, VoidCallback onTap) => FilledButton(
      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF4E6B3E), shape: const StadiumBorder(),
          minimumSize: const Size(180, 52)),
      onPressed: onTap,
      child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)));

  Widget _round(IconData icon, VoidCallback onTap) => Material(
      color: Colors.white.withValues(alpha: .7), shape: const CircleBorder(),
      child: InkWell(customBorder: const CircleBorder(), onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: const Color(0xFF3A332B)))));
}


/// 우리 앱 개굴이 그림. assets/images/frog_wave.png → 없으면 frog_reading.png → 그래도 없으면 🐸 이모지.
class GaegulFrogImage extends StatelessWidget {
  final double size;
  const GaegulFrogImage({super.key, required this.size});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size,
      child: Image.asset('assets/images/frog_wave.png', fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Image.asset('assets/images/frog_reading.png', fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Center(child: Text('🐸',
                  style: TextStyle(fontSize: size * .85, height: 1))))));
}