import 'package:flutter/material.dart';
import '../library/shelf_repository.dart';
import 'recipe_chef.dart';
import 'recipe_pot_page.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 클래스: RecipeResultPage
/// 목적: AI 도서 레시피 B 화면. "○○의 오늘 레시피" 노트(재료·조리 시간),
///       셰프 한마디, 요리된 책을 보여 주고 고른 책을 서재에 담는다.
class RecipeResultPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: RecipeResultPage
  /// 목적: 결과 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       order — 고른 레시피
  const RecipeResultPage({super.key, required this.uid, required this.order});
  final String uid;
  final RecipeOrder order;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 요리 결과를 가진 `_RecipeResultPageState`를 만든다.
  @override
  State<RecipeResultPage> createState() => _RecipeResultPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _RecipeResultPageState
/// 목적: 레시피, 요리 결과, 고른 책, 요리·저장 진행 상태를 관리한다.
class _RecipeResultPageState extends State<RecipeResultPage> {
  /// 요리사
  final _chef = RecipeChef();

  /// 지금 레시피(재료·분량을 바꾸면 갈아 끼운다)
  late RecipeOrder _order = widget.order;

  /// 요리 결과. 요리 전이면 null
  CookedRecipe? _result;

  /// 요리 실패 문구
  String? _error;

  /// `_cooking`: 요리 중. `_saving`: 서재에 담는 중
  bool _cooking = false, _saving = false;
  final Set<String> _shown = {}; // 지금까지 보여 준 책(다시 요리할 때 뺀다)
  final Set<String> _picked = {}; // 고른 책 id

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 화면을 열면 요리를 시작한다.
  @override
  void initState() {
    super.initState();
    _cook();
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 요리사의 검색 연결을 닫는다.
  @override
  void dispose() { _chef.close(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _cook
  /// 목적: 요리를 요청하고 첫 책을 골라 둔다.
  /// 인자: again — 다시 요리면 true(보여 준 책을 뺀다)
  Future<void> _cook({bool again = false}) async {
    setState(() { _cooking = true; _error = null; if (!again) _shown.clear(); });
    try {
      // → 로직 이동: RecipeChef.cook()
      final r = await _chef.cook(widget.uid, _order, exclude: again ? _shown : const {});
      if (!mounted) return;
      setState(() {
        _result = r;
        _picked..clear()..add(r.books.first.book.id);
        _shown.addAll(r.books.map((b) => b.book.title));
      });
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '요리하다 연결이 끊겼어. 잠깐 뒤에 다시 해 볼래?');
    } finally {
      if (mounted) setState(() => _cooking = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _editIngredients
  /// 목적: 냄비 화면을 열어 재료를 바꾸고, 돌아오면 분량은 그대로 두고 다시
  ///       요리한다.
  Future<void> _editIngredients() async {
    if (_cooking) return;
    // → 로직 이동: RecipePotPage()
    final next = await Navigator.push<RecipeOrder>(context, MaterialPageRoute<RecipeOrder>(
      builder: (_) => RecipePotPage(uid: widget.uid, initial: _order)));
    if (next == null || !mounted) return;
    setState(() => _order = next.copyWith(length: _order.length));
    _cook();
  }

  /// 작성: 기존 개발팀
  /// 함수: _setLength
  /// 목적: 조리 시간(분량)을 바꾸고 다시 요리한다.
  /// 인자: v — 짧게·보통·길게
  void _setLength(String v) {
    if (_cooking || v == _order.length) return;
    setState(() => _order = _order.copyWith(length: v));
    _cook();
  }

  /// 작성: 기존 개발팀
  /// 함수: _save
  /// 목적: 고른 책을 서재에 차례로 등록하고 첫 화면으로 돌아가 결과를 안내한다.
  Future<void> _save() async {
    final books = _result?.books.where((b) => _picked.contains(b.book.id)).toList() ?? [];
    if (books.isEmpty || _saving) return;
    setState(() => _saving = true);
    var added = 0;
    try {
      final repo = ShelfRepository();
      for (final b in books) {
        // → 로직 이동: ShelfRepository.register()
        if (await repo.register(widget.uid, b.book)) added++;
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      // → 로직 이동: 앱 셸의 첫 화면(홈)
      Navigator.of(context).popUntil((r) => r.isFirst);
      messenger.showSnackBar(SnackBar(content: Text(added == 0
        ? '이미 책장에 있는 책이었어!' : '📚 책장에 $added권 담았어!')));
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('책장에 담지 못했어. 다시 시도해 줘!')));
      }
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _chip
  /// 목적: 재료 이름을 칩 글로 바꾼다.
  /// 인자: key — 선반 열쇠
  ///       label — 재료 이름
  String _chip(String key, String label) => findIngredient(key, label)?.chip ?? label;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 레시피 노트, 요리 중·오류·결과(셰프 한마디, 요리된 책), 아래 다시
  ///       요리·책장에 담기 버튼을 그린다.
  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, centerTitle: true,
        title: const Text('AI 도서 레시피', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.inkDeep))),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
        _note(),
        const SizedBox(height: 14),
        if (_cooking) _loadingBox()
        else if (_error != null) _errorBox(_error!)
        else if (r != null) ...[
          _tip(r.tip),
          const SizedBox(height: 18),
          Row(children: [
            const Text('🍽️ 요리된 책', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.inkDeep)),
            const SizedBox(width: 6),
            Text('${r.books.length}권 · 담을 책을 골라 줘', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
          const SizedBox(height: 10),
          for (final b in r.books) ...[_bookCard(b), const SizedBox(height: 12)],
        ],
      ]),
      bottomNavigationBar: SafeArea(child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(color: AppColors.background, border: Border(top: BorderSide(color: Color(0xFFEFE6CC)))),
        child: Row(children: [
          Expanded(flex: 2, child: OutlinedButton(
            onPressed: _cooking || _saving ? null : () => _cook(again: true),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder(),
              side: const BorderSide(color: Color(0xFFCFC5AE)), foregroundColor: AppColors.inkDeep),
            child: const Text('🧂 다시 요리', style: TextStyle(fontWeight: FontWeight.w700)))),
          const SizedBox(width: 10),
          Expanded(flex: 3, child: FilledButton(
            onPressed: _cooking || _saving || _picked.isEmpty || r == null ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: AppColors.accentGreen, minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder()),
            child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text('📚 책장에 담기 · ${_picked.length}권', style: const TextStyle(fontWeight: FontWeight.w700)))),
        ]),
      )),
    );
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _note
  /// 목적: 레시피 노트(재료 줄, 조리 시간 칩)를 그린다. 재료 줄을 누르면 냄비
  ///       화면으로 간다.
  Widget _note() {
    final o = _order;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.radiusCard,
        border: Border.all(color: AppColors.line),
        boxShadow: const [BoxShadow(color: Color(0x0F5A4A20), blurRadius: 10, offset: Offset(0, 3))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${recipeUserName()}의 오늘 레시피',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.inkDeep)),
        const SizedBox(height: 10),
        _noteLine('🥣 육수', o.base.isEmpty ? [] : o.base.map((b) => '📚 ${b.title}').toList(),
          empty: '최근 읽은 책 없이 요리해요'),
        _noteLine('🥩 주재료', o.main.map((l) => _chip('main', l)).toList()),
        _noteLine('🧂 양념', o.spice.map((l) => _chip('spice', l)).toList()),
        _noteLine('🍯 소스', o.sauce.map((l) => _chip('sauce', l)).toList()),
        Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
          const SizedBox(width: 74, child: Text('⏱ 조리 시간',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted))),
          for (final v in const ['짧게', '보통', '길게']) Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(v, style: TextStyle(fontSize: 11.5,
                fontWeight: v == o.length ? FontWeight.w700 : FontWeight.w500,
                color: v == o.length ? Colors.white : AppColors.inkDeep)),
              selected: v == o.length, showCheckmark: false,
              selectedColor: AppColors.accentGreen, backgroundColor: AppColors.surface,
              side: BorderSide(color: v == o.length ? AppColors.accentGreen : AppColors.line),
              shape: const StadiumBorder(), visualDensity: VisualDensity.compact,
              onSelected: (_) => _setLength(v))),
        ])),
      ]),
    );
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _noteLine
  /// 목적: 레시피 노트의 재료 한 줄을 그린다.
  /// 인자: label — 줄 이름
  ///       chips — 재료 칩 글
  ///       empty — 재료가 없을 때 보일 글
  Widget _noteLine(String label, List<String> chips, {String empty = ''}) => InkWell(
    onTap: _editIngredients,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.line))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 74, child: Padding(padding: const EdgeInsets.only(top: 3),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)))),
        Expanded(child: chips.isEmpty
          ? Padding(padding: const EdgeInsets.only(top: 3),
              child: Text(empty, style: const TextStyle(fontSize: 11.5, color: Color(0xFFB0A898))))
          : Wrap(spacing: 5, runSpacing: 5, children: [
              for (final c in chips) Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: AppShapes.radiusPill),
                child: Text(c, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primaryDeep))),
            ])),
        const Padding(padding: EdgeInsets.only(left: 4, top: 2),
          child: Text('✎', style: TextStyle(fontSize: 14, color: Color(0xFFB0A898)))),
      ]),
    ),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _tip
  /// 목적: 셰프 개굴이의 한마디 카드를 그린다.
  /// 인자: tip — 한마디
  Widget _tip(String tip) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: const Color(0xFFFBF3D6), borderRadius: AppShapes.radiusMedium,
      border: Border.all(color: const Color(0xFFF0E3B6))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('🐸', style: TextStyle(fontSize: 22)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('셰프 개굴이의 한마디', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF8A7A50))),
        const SizedBox(height: 3),
        Text(tip, style: const TextStyle(fontSize: 13, height: 1.45, color: AppColors.inkDeep)),
      ])),
    ]),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _bookCard
  /// 목적: 요리된 책 카드(표지, 딱/잘 맞는 표시, 제목·저자, 이유, 맞는 재료,
  ///       고르기 버튼)를 그린다. 누르면 고르거나 뺀다.
  /// 인자: c — 요리된 책
  Widget _bookCard(CookedBook c) {
    final on = _picked.contains(c.book.id);
    void toggle() => setState(() { if (!_picked.remove(c.book.id)) _picked.add(c.book.id); });
    return GestureDetector(
      onTap: toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.radiusCard,
          border: Border.all(color: on ? AppColors.accentGreen : AppColors.line, width: on ? 2 : 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: 70, height: 100,
              child: c.book.cover.isEmpty ? _noCover()
                : Image.network(c.book.cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => _noCover()))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: c.perfect ? AppColors.accentGreen : AppColors.primarySoft, borderRadius: AppShapes.radiusPill),
                child: Text(c.perfect ? '재료와 딱 맞는 책' : '재료와 잘 맞는 책', style: TextStyle(fontSize: 10,
                  fontWeight: FontWeight.w800, color: c.perfect ? Colors.white : const Color(0xFF4E6B3E)))),
              const SizedBox(height: 6),
              Text(c.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.inkDeep, height: 1.3)),
              const SizedBox(height: 3),
              Text([c.book.author, c.book.publisher].where((s) => s.trim().isNotEmpty).join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
              const SizedBox(height: 7),
              Text(c.reason, style: const TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.inkDeep)),
            ])),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Wrap(spacing: 5, runSpacing: 5, children: [
              for (final m in c.matched) Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(borderRadius: AppShapes.radiusPill,
                  border: Border.all(color: const Color(0xFFCFE0B4))),
                child: Text(_matchChip(m), style: const TextStyle(fontSize: 10.5, color: Color(0xFF4E6B3E)))),
            ])),
            const SizedBox(width: 8),
            TextButton(onPressed: toggle,
              style: TextButton.styleFrom(backgroundColor: on ? AppColors.accentGreen : AppColors.primarySoft,
                foregroundColor: on ? Colors.white : AppColors.accentGreen, shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact),
              child: Text(on ? '✓ 골랐어' : '이 책 고르기', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
          ]),
        ]),
      ),
    );
  }

  /// 작성: 기존 개발팀
  /// 함수: _matchChip
  /// 목적: 맞는 재료 이름을 칩 글로 바꾼다.
  /// 인자: label — 재료 이름
  String _matchChip(String label) {
    for (final key in const ['main', 'spice', 'sauce']) {
      final i = findIngredient(key, label);
      if (i != null) return i.chip;
    }
    return label;
  }

  /// 작성: 기존 개발팀
  /// 함수: _noCover
  /// 목적: 표지가 없을 때의 대체 그림.
  Widget _noCover() => Container(color: const Color(0xFFEFE8D6), alignment: Alignment.center,
    child: const Text('📕', style: TextStyle(fontSize: 26)));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _loadingBox
  /// 목적: 요리 중 안내를 그린다.
  Widget _loadingBox() => Container(
    padding: const EdgeInsets.symmetric(vertical: 40),
    alignment: Alignment.center,
    child: const Column(children: [
      Text('🍲', style: TextStyle(fontSize: 44)),
      SizedBox(height: 10),
      CircularProgressIndicator(color: AppColors.accentGreen, strokeWidth: 2.5),
      SizedBox(height: 12),
      Text('보글보글 요리 중… 재료에 맞는 책을 고르고 있어', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
    ]),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _errorBox
  /// 목적: 요리 실패 안내와 재료 바꾸기·다시 요리 버튼을 그린다.
  /// 인자: msg — 실패 문구
  Widget _errorBox(String msg) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.radiusCard,
      border: Border.all(color: AppColors.line)),
    child: Column(children: [
      const Text('🥲', style: TextStyle(fontSize: 34)),
      const SizedBox(height: 8),
      Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.inkDeep, height: 1.45)),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        OutlinedButton(onPressed: _editIngredients, child: const Text('재료 바꾸기')),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => _cook(), style: FilledButton.styleFrom(backgroundColor: AppColors.accentGreen),
          child: const Text('다시 요리')),
      ]),
    ]),
  );
}
