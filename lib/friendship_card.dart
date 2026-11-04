import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'friendship_level.dart';

class FriendshipCard extends StatefulWidget {
  const FriendshipCard({super.key, required this.name, required this.uid,
    required this.completedStories, this.hasError = false, this.compact = false,
    this.frogAsset = 'assets/images/frog_level.png'});
  final String name;
  final String? uid;
  final int? completedStories;
  final bool hasError, compact;
  final String frogAsset;
  @override
  State<FriendshipCard> createState() => _FriendshipCardState();
}

class _FriendshipCardState extends State<FriendshipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _walk = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1400));
  double _from = 0, _to = 0;
  bool _initialized = false, _reduceMotion = false;

  void _sync() {
    final uid = widget.uid, count = widget.completedStories;
    if (uid == null) { _walk.stop(); _from = 0; _to = 0; return; }
    if (count == null || widget.hasError) return;
    final previous = FriendshipLevel.fromCount(FriendshipVisitMemory.previousAndRemember(uid, count));
    final next = FriendshipLevel.fromCount(count);
    _from = previous.position;
    _to = next.position;
    _walk.stop();
    if (next.level > previous.level && !_reduceMotion) {
      _walk.forward(from: 0);
    } else {
      _from = _to;
      _walk.value = 1;
    }
  }
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_initialized) { _initialized = true; _sync(); }
    else if (_reduceMotion) { _walk.stop(); _walk.value = 1; }
  }
  @override
  void didUpdateWidget(covariant FriendshipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) { _walk.stop(); _from = 0; _to = 0; }
    if (oldWidget.uid != widget.uid || oldWidget.completedStories != widget.completedStories ||
        oldWidget.hasError != widget.hasError) _sync();
  }
  @override
  void dispose() { _walk.dispose(); super.dispose(); }

  Widget _frog() => Image.asset(widget.frogAsset, width: 30, height: 35,
    fit: BoxFit.contain, excludeFromSemantics: true,
    errorBuilder: (_, __, ___) => Image.asset('assets/images/frog_reading.png',
      fit: BoxFit.contain, excludeFromSemantics: true,
      errorBuilder: (_, __, ___) => const Icon(Icons.eco_rounded,
        size: 25, color: Color(0xFF96A77B))));

  @override
  Widget build(BuildContext context) {
    final signedIn = widget.uid != null;
    final count = signedIn ? widget.completedStories : null;
    final ready = count != null && !widget.hasError;
    final current = FriendshipLevel.fromCount(count ?? 0);
    final label = !signedIn ? '로그인하고 개굴이를 만나 보세요'
      : widget.hasError ? '이야기 수를 불러오지 못했어요'
      : !ready ? '이야기 수를 불러오는 중…' : current.label;
    return Container(padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(color: const Color(0xFFFEFDFB),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE2DED3)),
        boxShadow: const [BoxShadow(color: Color(0x16000000), blurRadius: 4, offset: Offset(0, 3))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: '${widget.name}님', style: const TextStyle(color: Color(0xFF849665), fontWeight: FontWeight.w700)),
          const TextSpan(text: '과 개굴이의 친밀도'),
        ]), style: const TextStyle(fontSize: 16, color: Color(0xFF61533F))),
        const SizedBox(height: 9),
        Semantics(liveRegion: true,
          child: Text(label, key: const ValueKey('friendship-label'),
            style: const TextStyle(fontSize: 12, color: Color(0xFF849665)))),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, bounds) {
          final textScale = MediaQuery.textScalerOf(context);
          final width = math.max(bounds.maxWidth, 5 * (textScale.scale(8) * 6 + 5));
          final cell = width / 5;
          final trackWidth = width - cell;
          return SingleChildScrollView(scrollDirection: Axis.horizontal,
            child: SizedBox(width: width, child: Column(children: [
              AnimatedBuilder(animation: _walk, child: _frog(), builder: (context, frog) {
                final t = Curves.easeInOut.transform(_walk.value);
                final position = _from + (_to - _from) * t;
                final moving = _walk.isAnimating && !_reduceMotion && ready;
                final stride = _walk.value * math.pi * 12;
                return SizedBox(height: 63, child: Stack(children: [
                  Positioned(left: cell / 2 - 8, right: cell / 2 - 8, bottom: 0,
                    child: Container(height: 17, decoration: BoxDecoration(
                      color: const Color(0xFFECECEA), borderRadius: BorderRadius.circular(12)))),
                  if (ready && current.level > 0)
                    Positioned(left: cell / 2 - 8, bottom: 0,
                      child: Container(width: 16 + trackWidth * position, height: 17,
                        decoration: BoxDecoration(color: const Color(0xFF96A77B),
                          borderRadius: BorderRadius.circular(12)))),
                  for (var i = 0; i < 5; i++)
                    Positioned(left: cell / 2 + i * trackWidth / 4 - 3, bottom: 5.5,
                      child: Container(width: 6, height: 6,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))),
                  if (signedIn && ready)
                    Positioned(key: const ValueKey('friendship-frog-position'),
                      left: cell / 2 + trackWidth * position - 15, bottom: 20,
                      width: 30, height: 35,
                      child: Transform.translate(offset: Offset(0, moving ? -math.sin(stride).abs() * 3.5 : 0),
                        child: Transform.rotate(angle: moving ? math.sin(stride) * .09 : 0,
                          alignment: Alignment.bottomCenter, child: frog))),
                ]));
              }),
              const SizedBox(height: 7),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < 5; i++) Expanded(child: Column(children: [
                  Text(FriendshipLevel.names[i], textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 8,
                      fontWeight: ready && current.level == i + 1 ? FontWeight.w700 : FontWeight.normal,
                      color: ready && current.level >= i + 1 ? const Color(0xFF61533F) : const Color(0xFFAAA99F))),
                  if (!widget.compact) ...[
                    const SizedBox(height: 3),
                    Text('${FriendshipLevel.thresholds[i]}편', style: const TextStyle(fontSize: 8, color: Color(0xFF989C88))),
                  ],
                ])),
              ]),
            ])));
        }),
        if (!widget.compact) ...[
        const SizedBox(height: 13),
        Text(ready ? '저장한 이야기 ${current.count}편 · ${current.hint}'
          : '완성한 이야기를 책갈피에 저장하면 가까워져요.',
          style: const TextStyle(fontSize: 10, height: 1.6, color: Color(0xFF849665))),
        ],
      ]));
  }
}
