import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'recipe_chef.dart';
import 'recipe_result_page.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 함수: openRecipePot
/// 목적: AI 도서 레시피의 냄비 화면(A 화면)을 연다. 홈 추천 카드와 첫 책 안내의
///       "골라 줄게"에서 부른다.
/// 인자: context — 화면 이동에 쓸 위치
///       uid — 사용자 id
Future<void> openRecipePot(BuildContext context, {required String uid}) =>
  // → 로직 이동: RecipePotPage()
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RecipePotPage(uid: uid)));

/// 작성: 기존 개발팀
/// 클래스: RecipePotPage
/// 목적: AI 도서 레시피 A 화면. 냄비 그림에 재료(육수·주재료·양념·소스)를
///       넣고 "보글보글 요리하기"를 누르면 결과 화면으로 간다. 결과 화면의
///       "재료 바꾸기"로 열리면 고른 레시피를 돌려주며 닫힌다.
class RecipePotPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: RecipePotPage
  /// 목적: 냄비 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       initial — 결과 화면에서 "재료 바꾸기"로 돌아올 때의 레시피. 처음이면
  ///       null
  const RecipePotPage({super.key, required this.uid, this.initial});
  final String uid;
  final RecipeOrder? initial;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 재료 선택 상태를 가진 `_RecipePotPageState`를 만든다.
  @override
  State<RecipePotPage> createState() => _RecipePotPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _RecipePotPageState
/// 목적: 최근 책, 고른 육수·재료, 보글보글 움직임을 관리한다.
class _RecipePotPageState extends State<RecipePotPage> with SingleTickerProviderStateMixin {
  /// 1.6초마다 반복하는 보글보글 방울 움직임
  late final AnimationController _bubble = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  /// 최근 읽은 책(최대 3권)
  List<RecentBook> _recent = [];
  final Set<String> _base = {}; // 고른 최근 책 제목

  /// 선반별 고른 재료 이름. 처음에는 소설·힐링·마음 치유를 골라 둔다
  final Map<String, List<String>> _sel = {'main': ['소설'], 'spice': ['힐링'], 'sauce': ['마음 치유']};

  /// 최근 책을 읽는 중이면 true
  bool _loading = true;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 돌아온 레시피가 있으면 그 재료로 채우고, 최근 책을 읽는다. 처음이면
  ///       최근 책을 모두 육수로 넣는다.
  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null) {
      _sel['main'] = [...init.main];
      _sel['spice'] = [...init.spice];
      _sel['sauce'] = [...init.sauce];
    }
    // → 로직 이동: RecipeChef.loadRecentBooks()
    RecipeChef.loadRecentBooks(widget.uid).then((books) {
      if (!mounted) return;
      setState(() {
        _recent = books;
        _base.addAll(init == null ? books.map((b) => b.title) : init.base.map((b) => b.title));
        _loading = false;
      });
    }).catchError((_) { if (mounted) setState(() => _loading = false); });
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 방울 움직임을 정리한다.
  @override
  void dispose() { _bubble.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _order
  /// 목적: 지금 고른 것으로 레시피를 만든다.
  RecipeOrder get _order => RecipeOrder(
    base: _recent.where((b) => _base.contains(b.title)).toList(),
    main: _sel['main']!, spice: _sel['spice']!, sauce: _sel['sauce']!,
    length: widget.initial?.length ?? '보통');

  /// 작성: 기존 개발팀
  /// 함수: _toggle
  /// 목적: 재료를 넣거나 뺀다. 선반 최대 개수를 넘으면 안내만 띄운다.
  /// 인자: key — 선반 열쇠
  ///       label — 재료 이름
  ///       max — 선반 최대 개수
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

  /// 작성: 기존 개발팀
  /// 함수: _toggleBase
  /// 목적: 최근 책을 육수로 넣거나 뺀다.
  /// 인자: title — 책 제목
  void _toggleBase(String title) => setState(() {
    if (!_base.remove(title)) _base.add(title);
  });

  /// 작성: 기존 개발팀
  /// 함수: _cook
  /// 목적: 요리를 시작한다. 재료가 모자라면 안내만, 결과 화면에서 왔으면
  ///       레시피를 돌려주며 닫고, 아니면 결과 화면을 연다.
  void _cook() {
    final order = _order;
    if (!order.ready) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('주재료·양념·소스를 하나씩은 골라 줘!')));
      return;
    }
    if (widget.initial != null) {
      // → 로직 이동: RecipeResultPage._editIngredients()(돌아가서 다시 요리)
      Navigator.pop(context, order);
      return;
    }
    // → 로직 이동: RecipeResultPage()
    Navigator.push(context, MaterialPageRoute<void>(
      builder: (_) => RecipeResultPage(uid: widget.uid, order: order)));
  }

  /// 작성: 기존 개발팀
  /// 함수: _potChips
  /// 목적: 냄비 아래 보일 넣은 재료 칩 글 목록.
  List<String> get _potChips => [
    ..._recent.where((b) => _base.contains(b.title)).map((b) => '📚 ${b.title}'),
    for (final shelf in recipeShelves)
      for (final l in _sel[shelf.key]!) findIngredient(shelf.key, l)?.chip ?? l,
  ];

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 냄비, 넣은 재료 칩, 육수·재료 선반, Gemini 전송 안내, 아래 요리하기
  ///       버튼을 그린다.
  @override
  Widget build(BuildContext context) {
    final order = _order;
    final count = order.count;
    final talk = count == 0 ? '재료를 넣어 줘!'
      : order.ready ? '좋아, 맛있는 냄새가 나기 시작했어!' : '주재료·양념·소스를 하나씩은 넣어 줘';
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, centerTitle: true,
        title: const Text('AI 도서 레시피', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.inkDeep))),
      body: _loading
        ? const Center(child: CircularProgressIndicator(color: AppColors.accentGreen))
        : ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
            _pot(count, talk),
            const SizedBox(height: 12),
            // 냄비에 넣은 재료 칩
            Wrap(spacing: 5, runSpacing: 5, children: [
              for (final c in _potChips) Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: AppShapes.radiusPill),
                child: Text(c, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.primaryDeep))),
            ]),
            const SizedBox(height: 20),
            // 육수: 최근 읽은 책
            if (_recent.isNotEmpty) ...[
              _shelfCard('🥣 육수 · 최근 읽은 책', '맛의 바탕이 돼요', [
                for (final b in _recent) _chip('📚 ${b.title}', _base.contains(b.title), () => _toggleBase(b.title)),
              ]),
              const SizedBox(height: 14),
            ],
            // 재료 선반 세 개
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
        decoration: const BoxDecoration(color: AppColors.background, border: Border(top: BorderSide(color: Color(0xFFEFE6CC)))),
        child: FilledButton(
          onPressed: _loading ? null : _cook,
          style: FilledButton.styleFrom(backgroundColor: order.ready ? AppColors.accentGreen : const Color(0xFFB8B0A0),
            minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
          child: Text(order.ready ? '🍳 보글보글 요리하기 · 재료 $count개' : '재료를 더 넣어 줘',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
      )),
    );
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _pot
  /// 목적: 냄비 그림(제목·한마디, 냄비, 보글보글 방울, 재료 수)을 그린다.
  /// 인자: count — 넣은 재료 수
  ///       talk — 개굴이 한마디
  Widget _pot(int count, String talk) => Container(
    height: 232,
    decoration: BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [Color(0xFFFFF6DF), Color(0xFFF6E7BD)]),
      borderRadius: AppShapes.radiusLarge, border: Border.all(color: const Color(0xFFEFD9A0))),
    clipBehavior: Clip.antiAlias,
    child: Stack(children: [
      Positioned(left: 16, top: 14, right: 16, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('오늘의 냄비', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.inkDeep)),
        const SizedBox(height: 2),
        Text(talk, style: const TextStyle(fontSize: 11.5, color: Color(0xFF8A7A50))),
      ])),
      // 냄비 그림
      Positioned(left: 0, right: 0, bottom: -34, child: Center(child: Image.asset(
        'assets/images/pot_green.png', width: 228, height: 228,
        errorBuilder: (_, _, _) => const Text('🍲', style: TextStyle(fontSize: 140))))),
      // 보글보글 방울(재료가 있을 때만)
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
        Text('$count', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: AppColors.surface, height: 1)),
        const Text('재료', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xE6FFFEFA))),
      ])),
    ]),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _shelfCard
  /// 목적: 재료 선반 카드(이름·안내와 칩)를 그린다.
  /// 인자: title — 선반 이름
  ///       hint — 고르는 개수 안내
  ///       chips — 재료 칩
  Widget _shelfCard(String title, String hint, List<Widget> chips) => Container(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.radiusCard,
      border: Border.all(color: AppColors.line)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.inkDeep)),
        const SizedBox(width: 6),
        Text(hint, style: const TextStyle(fontSize: 10.5, color: Color(0xFFA39C8E))),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: chips),
    ]),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _chip
  /// 목적: 재료 칩 하나를 그린다.
  /// 인자: label — 칩 글
  ///       on — 골랐으면 true
  ///       onTap — 누르면 할 일
  Widget _chip(String label, bool on, VoidCallback onTap) => Material(
    color: on ? AppColors.primarySoft : AppColors.surface,
    shape: StadiumBorder(side: BorderSide(color: on ? const Color(0xFF9DBB6A) : AppColors.line, width: on ? 1.5 : 1)),
    child: InkWell(customBorder: const StadiumBorder(), onTap: onTap,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        child: Text(label, style: TextStyle(fontSize: 12.5, color: AppColors.inkDeep,
          fontWeight: on ? FontWeight.w700 : FontWeight.w500)))),
  );
}

/// 작성: 기존 개발팀
/// 함수: recipeUserName
/// 목적: 결과 화면 제목("○○의 오늘 레시피")에 넣을 사용자 이름.
/// 반환: Firebase 사용자 표시 이름. 없으면 "독서 친구"
String recipeUserName() {
  final name = FirebaseAuth.instance.currentUser?.displayName?.trim() ?? '';
  return name.isEmpty ? '독서 친구' : name;
}
