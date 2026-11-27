import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 기존 개발팀
/// 클래스: FrogBounceGame
/// 목적: 개굴이 튕기기 미니게임 화면. 손가락으로 연잎을 움직여 떨어지는
///       개굴이를 튕겨 물에 빠지지 않게 한다. 최고 점수는 기기에만 저장한다.
class FrogBounceGame extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: FrogBounceGame
  /// 목적: 게임 화면을 만든다.
  const FrogBounceGame({super.key});

  /// 작성: 기존 개발팀
  /// 변수: _bestKey
  /// 목적: 기기에 최고 점수를 저장하는 열쇠.
  static const _bestKey = 'frog_bounce_best';

  /// 작성: 기존 개발팀
  /// 함수: loadBest
  /// 목적: 기기에 저장된 최고 점수를 읽는다.
  /// 반환: 최고 점수. 없으면 0
  static Future<int> loadBest() async =>
      (await SharedPreferences.getInstance()).getInt(_bestKey) ?? 0;

  /// 작성: 기존 개발팀
  /// 함수: _saveBest
  /// 목적: 최고 점수를 기기에 저장한다.
  /// 인자: v — 저장할 점수
  static Future<void> _saveBest(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_bestKey, v);

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 게임 상태를 가진 `_FrogBounceGameState`를 만든다.
  @override
  State<FrogBounceGame> createState() => _FrogBounceGameState();
}

/// 작성: 기존 개발팀
/// 클래스: _Mode
/// 목적: 게임 진행 상태(시작 전·진행 중·끝남).
enum _Mode { ready, play, over }

/// 작성: 기존 개발팀
/// 클래스: _FrogBounceGameState
/// 목적: 매 프레임 개굴이 위치·속도를 계산하고, 연잎에 닿으면 튕기며 점수를
///       올린다. 화면 아래로 떨어지면 게임을 끝낸다.
class _FrogBounceGameState extends State<FrogBounceGame> with SingleTickerProviderStateMixin {
  /// 작성: 기존 개발팀
  /// 변수: _frog, _padH
  /// 목적: 개굴이 그림 크기와 연잎 높이(논리 픽셀).
  static const _frog = 56.0;
  static const _padH = 28.0; // 연잎 높이

  /// 작성: 기존 개발팀
  /// 변수: _levels
  /// 목적: 난이도 세 단계.
  ///       - 1단계 0~29점, 2단계 30~49점(빨라짐), 3단계 50점부터(더 빠르고
  ///         연잎도 작아짐)
  ///       - 튀는 높이가 비슷하게 유지되도록 중력이 세지면 튀는 힘도 함께
  ///         세진다
  ///       - 값: 시작 점수, 중력, 튀는 힘, 연잎 너비, 옆으로 튀는 힘, 이름,
  ///         단계가 오를 때 띄울 문구
  /// 근거: 미확인 — 단계별 점수 경계와 물리 값
  static const _levels = [
    (from: 0,  gravity: 0.32, lift: 14.5, padW: 120.0, side: 5.0, label: '1단계', msg: ''),
    (from: 30, gravity: 0.40, lift: 16.2, padW: 100.0, side: 6.0, label: '2단계', msg: '🌿 2단계! 개굴이가 빨라졌어'),
    (from: 50, gravity: 0.50, lift: 18.1, padW: 84.0,  side: 7.0, label: '3단계', msg: '🔥 3단계! 연잎이 작아졌어'),
  ];

  /// 작성: 기존 개발팀
  /// 함수: _level
  /// 목적: 지금 점수로 단계 번호(0~2)를 계산한다.
  int get _level => _score >= 50 ? 2 : _score >= 30 ? 1 : 0;

  /// 작성: 기존 개발팀
  /// 함수: _padW
  /// 목적: 지금 단계의 연잎 너비를 돌려준다.
  double get _padW => _levels[_level].padW;

  /// 단계가 오를 때 잠깐 띄우는 문구. 비면 띄우지 않는다
  String _banner = '';

  /// 매 프레임 `_tick`을 부르는 시계
  late final Ticker _ticker;

  /// 직전 프레임 시각. 0이면 첫 프레임이다
  Duration _last = Duration.zero;

  /// 게임 영역 크기. 처음 그리기 전이면 0
  Size _size = Size.zero;

  /// 지금 게임 진행 상태
  _Mode _mode = _Mode.ready;

  /// 개굴이 위치(`_fx`, `_fy`), 속도(`_vx`, `_vy`), 회전 각도(`_rot`, 도),
  /// 연잎 왼쪽 위치(`_px`). 단위는 논리 픽셀
  double _fx = 0, _fy = 0, _vx = 0, _vy = 0, _rot = 0, _px = 0;

  /// 이번 판 점수와 최고 점수
  int _score = 0, _best = 0;

  /// 작성: 기존 개발팀
  /// 함수: _padTop
  /// 목적: 연잎 윗면 위치. 화면 아래에서 150 위다.
  double get _padTop => _size.height - 150;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 프레임 시계를 만들고 최고 점수를 읽는다.
  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    FrogBounceGame.loadBest().then((b) { if (mounted) setState(() => _best = b); });
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 프레임 시계를 정리한다.
  @override
  void dispose() { _ticker.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _start
  /// 목적: 새 판을 시작한다. 개굴이를 위쪽 가운데에 두고 왼쪽 또는 오른쪽으로
  ///       무작위로 출발시킨다.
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

  /// 작성: 기존 개발팀
  /// 함수: _tick
  /// 목적: 한 프레임만큼 개굴이를 움직인다.
  ///       1. 지난 프레임 뒤 흐른 시간으로 움직임 양을 맞춘다
  ///       2. 벽에 닿으면 옆 방향을 뒤집는다
  ///       3. 떨어지다가 연잎에 닿으면 튕기고 점수를 올린다. 연잎 가장자리에
  ///          닿을수록 옆으로 세게 튄다
  ///       4. 화면 아래로 떨어지면 게임을 끝낸다
  /// 인자: now — 시계가 시작된 뒤 흐른 시간
  /// 식: k = 흐른 시간(μs) / 16,667, 0.5~3.0으로 제한
  void _tick(Duration now) {
    if (_last == Duration.zero) { _last = now; return; }
    // 60fps 기준으로 맞춰 기기 속도와 상관없이 같은 느낌을 낸다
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
    // 개굴이 몸 어디든 연잎에 살짝만 닿아도 튕긴다.
    // 빠르게 떨어져도 통과하지 않게 이전 위치도 확인한다.
    const grace = 10.0; // 닿음 판정 여유
    final touchesX = fx + _frog - grace > _px && fx + grace < _px + _padW;
    final touchesY = bottom >= _padTop && prevBottom <= _padTop + _padH;
    if (vy > 0 && touchesX && touchesY) {
      fy = _padTop - _frog;
      final off = (cx - (_px + _padW / 2)) / (_padW / 2); // 가장자리일수록 옆으로 세게
      vx = off * lv.side;
      vy = -lv.lift; // 튀어 오르는 힘(클수록 높이 튄다)
      final before = _level;
      _score++;
      HapticFeedback.lightImpact();
      if (_level != before) _levelUp(before);
    }
    if (fy > _size.height) { _gameOver(); return; }
    setState(() { _fx = fx; _fy = fy; _vx = vx; _vy = vy; _rot += vx * 2 * k; });
  }

  /// 작성: 기존 개발팀
  /// 함수: _levelUp
  /// 목적: 단계가 오르면 연잎 크기를 바꾸고 1.6초 동안 알림을 띄운다.
  /// 인자: before — 오르기 전 단계 번호
  void _levelUp(int before) {
    final oldW = _levels[before].padW;
    // 연잎이 작아질 때 가운데 위치는 그대로 둔다
    _px = (_px + (oldW - _padW) / 2).clamp(0.0, _size.width - _padW);
    _banner = _levels[_level].msg;
    HapticFeedback.heavyImpact();
    final shown = _banner;
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted && _banner == shown) setState(() => _banner = '');
    });
  }

  /// 작성: 기존 개발팀
  /// 함수: _gameOver
  /// 목적: 게임을 멈추고 최고 점수를 넘었으면 저장한다.
  void _gameOver() {
    _ticker.stop();
    HapticFeedback.mediumImpact();
    final best = math.max(_best, _score);
    if (best > _best) FrogBounceGame._saveBest(best);
    setState(() { _mode = _Mode.over; _best = best; });
  }

  /// 작성: 기존 개발팀
  /// 함수: _movePad
  /// 목적: 손가락 위치로 연잎을 옮긴다. 진행 중일 때만, 화면 안에서만 움직인다.
  /// 인자: x — 손가락의 가로 위치
  void _movePad(double x) {
    if (_mode != _Mode.play) return;
    setState(() => _px = (x - _padW / 2).clamp(0.0, _size.width - _padW));
  }

  /// 작성: 기존 개발팀
  /// 함수: _overTalk
  /// 목적: 끝난 점수에 맞는 개굴이 한마디를 고른다.
  String get _overTalk => _score >= 50 ? '3단계까지! 너 진짜 연못 챔피언이야!'
      : _score >= 30 ? '2단계 돌파! 50점이면 3단계야!'
      : _score >= 10 ? '오, 제법인데? 30점 넘으면 2단계야!' : '연잎이 미끄러웠어… 한 번 더!';

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 하늘·연못 배경, 연잎, 개굴이, 점수, 시작·끝 화면을 겹쳐 그린다.
  ///       화면 어디를 눌러 끌어도 연잎이 따라온다.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        final first = _size == Size.zero;
        _size = Size(c.maxWidth, c.maxHeight);
        if (first) _px = (_size.width - _padW) / 2;
        // 화면 전체에서 손가락 움직임을 받는다
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => _movePad(d.localPosition.dx),
          onPanUpdate: (d) => _movePad(d.localPosition.dx),
          child: Stack(children: [
            // 하늘에서 연못으로 이어지는 배경
            Positioned.fill(child: Container(decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    // 연한 노랑 세 단계
                    colors: [Color(0xFFFFF8E1), Color(0xFFFBF3D6), Color(0xFFF0E3B6)],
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
            // 연잎 위 책
            Positioned(left: _px + _padW / 2 - 13, top: _padTop - 14,
                child: const Text('📖', style: TextStyle(fontSize: 22))),
            // 개굴이
            if (_mode != _Mode.ready)
              Positioned(left: _fx, top: _fy, child: Transform.rotate(angle: _rot * math.pi / 180,
                  child: const GaegulFrogImage(size: _frog))),
            // 위쪽: 닫기와 점수
            SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Row(children: [
              // → 로직 이동: PondStrip._open()(게임 화면 닫기)
              _round(Icons.close, () => Navigator.maybePop(context)),
              Expanded(child: Column(children: [
                // 단계: 점수 위 작은 알약 모양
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
            // 단계가 오를 때 잠깐 뜨는 알림
            if (_banner.isNotEmpty && _mode == _Mode.play)
              Positioned(left: 0, right: 0, top: _size.height * .3, child: Center(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(color: const Color(0xFF3A5230), borderRadius: BorderRadius.circular(999),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))]),
                  child: Text(_banner, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white))))),
            // 시작 전 화면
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
            // 끝난 화면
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
              // → 로직 이동: PondStrip._open()(게임 화면 닫기)
              TextButton(onPressed: () => Navigator.maybePop(context),
                  child: const Text('책 읽으러 가기', style: TextStyle(color: Color(0xFF6E6658)))),
            ], dim: .85),
          ]),
        );
      }),
    );
  }

  /// 작성: 기존 개발팀
  /// 함수: _overlay
  /// 목적: 배경을 흐리게 덮고 가운데에 내용을 쌓는 시작·끝 화면 틀.
  /// 인자: children — 가운데에 쌓을 위젯
  ///       dim — 덮개 불투명도(0~1)
  Widget _overlay({required List<Widget> children, required double dim}) => Positioned.fill(
      child: Container(color: const Color(0xFFFBF3D6).withValues(alpha: dim),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: children)));

  /// 작성: 기존 개발팀
  /// 함수: _button
  /// 목적: 둥근 큰 버튼을 그린다.
  /// 인자: label — 버튼 글
  ///       onTap — 누르면 할 일
  Widget _button(String label, VoidCallback onTap) => FilledButton(
      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF4E6B3E), shape: const StadiumBorder(),
          minimumSize: const Size(180, 52)),
      onPressed: onTap,
      child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)));

  /// 작성: 기존 개발팀
  /// 함수: _round
  /// 목적: 반투명 동그란 아이콘 버튼을 그린다.
  /// 인자: icon — 아이콘
  ///       onTap — 누르면 할 일
  Widget _round(IconData icon, VoidCallback onTap) => Material(
      color: Colors.white.withValues(alpha: .7), shape: const CircleBorder(),
      child: InkWell(customBorder: const CircleBorder(), onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: const Color(0xFF3A332B)))));
}


/// 작성: 기존 개발팀
/// 클래스: GaegulFrogImage
/// 목적: 앱의 개굴이 그림. `frog_wave.png` → 없으면 `frog_reading.png` →
///       그래도 없으면 🐸 이모지를 그린다.
class GaegulFrogImage extends StatelessWidget {
  final double size;

  /// 작성: 기존 개발팀
  /// 함수: GaegulFrogImage
  /// 목적: 개굴이 그림을 만든다.
  /// 인자: size — 그림 크기(논리 픽셀)
  const GaegulFrogImage({super.key, required this.size});

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 정해진 크기 안에 그림을 차례로 시도해 그린다.
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size,
      child: Image.asset('assets/images/frog_wave.png', fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Image.asset('assets/images/frog_reading.png', fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Center(child: Text('🐸',
                  style: TextStyle(fontSize: size * .85, height: 1))))));
}