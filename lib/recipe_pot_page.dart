import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'recipe_chef.dart';
import 'recipe_result_page.dart';

/// 🍲 A 화면: 냄비에 재료 넣기
/// 사용: openRecipePot(context, uid: uid);
Future<void> openRecipePot(BuildContext context, {required String uid}) =>
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RecipePotPage(uid: uid)));

const _paper = Color(0xFFFBF8F0);
const _ink = Color(0xFF3A332B);
const _green = Color(0xFF5E7D45);
const _lightGreen = Color(0xFFEEF3E2);
const _line = Color(0xFFF0E8D4);

class RecipePotPage extends StatefulWidget {
  const RecipePotPage({super.key, required this.uid, this.initial});
  final String uid;
  final RecipeOrder? initial; // B 화면에서 '재료 바꾸기'로 돌아올 때
  @override
  State<RecipePotPage> createState() => _RecipePotPageState();
}

class _RecipePotPageState extends State<RecipePotPage> with SingleTickerProviderStateMixin {
  late final AnimationController _bubble = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  List<RecentBook> _recent = [];
  final Set<String> _base = {}; // 고른 최근 책 제목
  final Map<String, List<String>> _sel = {'main': ['소설'], 'spice': ['힐링'], 'sauce': ['마음 치유']};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null) {
      _sel['main'] = [...init.main];
      _sel['spice'] = [...init.spice];
      _sel['sauce'] = [...init.sauce];
    }
    RecipeChef.loadRecentBooks(widget.uid).then((books) {
      if (!mounted) return;
      setState(() {
        _recent = books;
        _base.addAll(init == null ? books.map((b) => b.title) : init.base.map((b) => b.title));
        _loading = false;
      });
    }).catchError((_) { if (mounted) setState(() => _loading = false); });
  }

  @override
  void dispose() { _bubble.dispose(); super.dispose(); }

  RecipeOrder get _order => RecipeOrder(
    base: _recent.where((b) => _base.contains(b.title)).toList(),
    main: _sel['main']!, spice: _sel['spice']!, sauce: _sel['sauce']!,
    length: widget.initial?.length ?? '보통');

  void _toggle(String key, String label, int max) {
    final list = _sel[key]!;
    setState(() {
      if (list.contains(label)) {
        list.remove(label);
      } else if (list.length >= max) {
        ScaffoldMessenger.of(context)..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('이 재료는 $max개까지만 넣을 수 있어!')));
      } else {
        list.add(label);
      }
    });
  }

  void _toggleBase(String title) => setState(() {
    if (!_base.remove(title)) _base.add(title);
  });

  void _cook() {
    final order = _order;
    if (!order.ready) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('주재료·양념·소스를 하나씩은 골라 줘!')));
      return;
    }
    if (widget.initial != null) {
      Navigator.pop(context, order); // B 화면으로 돌아가서 다시 요리
      return;
    }
    Navigator.push(context, MaterialPageRoute<void>(
      builder: (_) => RecipeResultPage(uid: widget.uid, order: order)));
  }

  List<String> get _potChips => [
    ..._recent.where((b) => _base.contains(b.title)).map((b) => '📚 ${b.title}'),
    for (final shelf in recipeShelves)
      for (final l in _sel[shelf.key]!) findIngredient(shelf.key, l)?.chip ?? l,
  ];

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final count = order.count;
    final talk = count == 0 ? '재료를 넣어 줘!'
      : order.ready ? '좋아, 맛있는 냄새가 나기 시작했어!' : '주재료·양념·소스를 하나씩은 넣어 줘';
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(backgroundColor: _paper, surfaceTintColor: Colors.transparent, centerTitle: true,
        title: const Text('AI 도서 레시피', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink))),
      body: _loading
        ? const Center(child: CircularProgressIndicator(color: _green))
        : ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
            _pot(count, talk),
            const SizedBox(height: 12),
            Wrap(spacing: 5, runSpacing: 5, children: [
              for (final c in _potChips) Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: _lightGreen, borderRadius: BorderRadius.circular(999)),
                child: Text(c, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF3A5230)))),
            ]),
            const SizedBox(height: 20),
            if (_recent.isNotEmpty) ...[
              _shelfCard('🥣 육수 · 최근 읽은 책', '맛의 바탕이 돼요', [
                for (final b in _recent) _chip('📚 ${b.title}', _base.contains(b.title), () => _toggleBase(b.title)),
              ]),
              const SizedBox(height: 14),
            ],
            for (final shelf in recipeShelves) ...[
              _shelfCard(shelf.title, shelf.hint, [
                for (final i in shelf.items)
                  _chip(i.chip, _sel[shelf.key]!.contains(i.label), () => _toggle(shelf.key, i.label, shelf.max)),
              ]),
              const SizedBox(height: 14),
            ],
            const Text('선택한 재료와 읽은 책, 후보 도서 정보가 Gemini로 전송돼요.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, color: Color(0xFFA39C8E))),
          ]),
      bottomNavigationBar: SafeArea(child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(color: _paper, border: Border(top: BorderSide(color: Color(0xFFEFE6CC)))),
        child: FilledButton(
          onPressed: _loading ? null : _cook,
          style: FilledButton.styleFrom(backgroundColor: order.ready ? _green : const Color(0xFFB8B0A0),
            minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
          child: Text(order.ready ? '🍳 보글보글 요리하기 · 재료 $count개' : '재료를 더 넣어 줘',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
      )),
    );
  }

  Widget _pot(int count, String talk) => Container(
    height: 232,
    decoration: BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF6DF), Color(0xFFF6E7BD)]),
      borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFEFD9A0))),
    clipBehavior: Clip.antiAlias,
    child: Stack(children: [
      Positioned(left: 16, top: 14, right: 16, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('오늘의 냄비', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _ink)),
        const SizedBox(height: 2),
        Text(talk, style: const TextStyle(fontSize: 11.5, color: Color(0xFF8A7A50))),
      ])),
      // 냄비 그림
      Positioned(left: 0, right: 0, bottom: -34, child: Center(child: Image.asset(
        'assets/images/pot_green.png', width: 228, height: 228,
        errorBuilder: (_, __, ___) => const Text('🍲', style: TextStyle(fontSize: 140))))),
      // 보글보글 방울
      if (count > 0) AnimatedBuilder(animation: _bubble, builder: (context, _) {
        final w = MediaQuery.sizeOf(context).width - 36;
        Widget bub(double dx, double delay, double size) {
          final t = (_bubble.value + delay) % 1.0;
          return Positioned(left: w / 2 + dx, top: 82 - t * 26,
            child: Opacity(opacity: (1 - t) * .9, child: Container(width: size, height: size,
              decoration: const BoxDecoration(color: Color(0xFFFFC94A), shape: BoxShape.circle))));
        }
        return Stack(children: [bub(-32, 0, 9), bub(-4, .35, 7), bub(24, .7, 8)]);
      }),
      // 재료 개수
      Positioned(left: 0, right: 0, bottom: 30, child: Column(children: [
        Text('$count', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Color(0xFFFFFEFA), height: 1)),
        const Text('재료', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xE6FFFEFA))),
      ])),
    ]),
  );

  Widget _shelfCard(String title, String hint, List<Widget> chips) => Container(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
    decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _line)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(width: 6),
        Text(hint, style: const TextStyle(fontSize: 10.5, color: Color(0xFFA39C8E))),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: chips),
    ]),
  );

  Widget _chip(String label, bool on, VoidCallback onTap) => Material(
    color: on ? _lightGreen : const Color(0xFFFFFEFA),
    shape: StadiumBorder(side: BorderSide(color: on ? const Color(0xFF9DBB6A) : const Color(0xFFE6DDCA), width: on ? 1.5 : 1)),
    child: InkWell(customBorder: const StadiumBorder(), onTap: onTap,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        child: Text(label, style: TextStyle(fontSize: 12.5, color: _ink,
          fontWeight: on ? FontWeight.w700 : FontWeight.w500)))),
  );
}

/// 로그인한 사용자 이름 ('예영이의 오늘 레시피'의 '예영이' 자리)
String recipeUserName() {
  final name = FirebaseAuth.instance.currentUser?.displayName?.trim() ?? '';
  return name.isEmpty ? '독서 친구' : name;
}
