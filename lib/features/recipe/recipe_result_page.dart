import 'package:flutter/material.dart';
import '../library/shelf_repository.dart';
import 'recipe_chef.dart';
import 'recipe_pot_page.dart';

/// 📝 B 화면: {사용자 이름}의 오늘 레시피 + 요리된 책
const _paper = Color(0xFFFBF8F0);
const _ink = Color(0xFF3A332B);
const _sub = Color(0xFF8A8173);
const _green = Color(0xFF5E7D45);
const _lightGreen = Color(0xFFEEF3E2);
const _line = Color(0xFFF0E8D4);

class RecipeResultPage extends StatefulWidget {
  const RecipeResultPage({super.key, required this.uid, required this.order});
  final String uid;
  final RecipeOrder order;
  @override
  State<RecipeResultPage> createState() => _RecipeResultPageState();
}

class _RecipeResultPageState extends State<RecipeResultPage> {
  final _chef = RecipeChef();
  late RecipeOrder _order = widget.order;
  CookedRecipe? _result;
  String? _error;
  bool _cooking = false, _saving = false;
  final Set<String> _shown = {}; // 지금까지 보여준 책 (다시 요리할 때 빼기)
  final Set<String> _picked = {}; // 고른 책 id

  @override
  void initState() {
    super.initState();
    _cook();
  }

  @override
  void dispose() { _chef.close(); super.dispose(); }

  Future<void> _cook({bool again = false}) async {
    setState(() { _cooking = true; _error = null; if (!again) _shown.clear(); });
    try {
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

  Future<void> _editIngredients() async {
    if (_cooking) return;
    final next = await Navigator.push<RecipeOrder>(context, MaterialPageRoute<RecipeOrder>(
      builder: (_) => RecipePotPage(uid: widget.uid, initial: _order)));
    if (next == null || !mounted) return;
    setState(() => _order = next.copyWith(length: _order.length));
    _cook();
  }

  void _setLength(String v) {
    if (_cooking || v == _order.length) return;
    setState(() => _order = _order.copyWith(length: v));
    _cook();
  }

  Future<void> _save() async {
    final books = _result?.books.where((b) => _picked.contains(b.book.id)).toList() ?? [];
    if (books.isEmpty || _saving) return;
    setState(() => _saving = true);
    var added = 0;
    try {
      final repo = ShelfRepository();
      for (final b in books) {
        if (await repo.register(widget.uid, b.book)) added++;
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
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

  String _chip(String key, String label) => findIngredient(key, label)?.chip ?? label;

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(backgroundColor: _paper, surfaceTintColor: Colors.transparent, centerTitle: true,
        title: const Text('AI 도서 레시피', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink))),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
        _note(),
        const SizedBox(height: 14),
        if (_cooking) _loadingBox()
        else if (_error != null) _errorBox(_error!)
        else if (r != null) ...[
          _tip(r.tip),
          const SizedBox(height: 18),
          Row(children: [
            const Text('🍽️ 요리된 책', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
            const SizedBox(width: 6),
            Text('${r.books.length}권 · 담을 책을 골라 줘', style: const TextStyle(fontSize: 11, color: _sub)),
          ]),
          const SizedBox(height: 10),
          for (final b in r.books) ...[_bookCard(b), const SizedBox(height: 12)],
        ],
      ]),
      bottomNavigationBar: SafeArea(child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(color: _paper, border: Border(top: BorderSide(color: Color(0xFFEFE6CC)))),
        child: Row(children: [
          Expanded(flex: 2, child: OutlinedButton(
            onPressed: _cooking || _saving ? null : () => _cook(again: true),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder(),
              side: const BorderSide(color: Color(0xFFCFC5AE)), foregroundColor: _ink),
            child: const Text('🧂 다시 요리', style: TextStyle(fontWeight: FontWeight.w700)))),
          const SizedBox(width: 10),
          Expanded(flex: 3, child: FilledButton(
            onPressed: _cooking || _saving || _picked.isEmpty || r == null ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: _green, minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder()),
            child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text('📚 책장에 담기 · ${_picked.length}권', style: const TextStyle(fontWeight: FontWeight.w700)))),
        ]),
      )),
    );
  }

  // ── 레시피 노트 ──
  Widget _note() {
    final o = _order;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
        boxShadow: const [BoxShadow(color: Color(0x0F5A4A20), blurRadius: 10, offset: Offset(0, 3))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${recipeUserName()}의 오늘 레시피',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _ink)),
        const SizedBox(height: 10),
        _noteLine('🥣 육수', o.base.isEmpty ? [] : o.base.map((b) => '📚 ${b.title}').toList(),
          empty: '최근 읽은 책 없이 요리해요'),
        _noteLine('🥩 주재료', o.main.map((l) => _chip('main', l)).toList()),
        _noteLine('🧂 양념', o.spice.map((l) => _chip('spice', l)).toList()),
        _noteLine('🍯 소스', o.sauce.map((l) => _chip('sauce', l)).toList()),
        Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
          const SizedBox(width: 74, child: Text('⏱ 조리 시간',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _sub))),
          for (final v in const ['짧게', '보통', '길게']) Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(v, style: TextStyle(fontSize: 11.5,
                fontWeight: v == o.length ? FontWeight.w700 : FontWeight.w500,
                color: v == o.length ? Colors.white : _ink)),
              selected: v == o.length, showCheckmark: false,
              selectedColor: _green, backgroundColor: const Color(0xFFFFFEFA),
              side: BorderSide(color: v == o.length ? _green : const Color(0xFFE6DDCA)),
              shape: const StadiumBorder(), visualDensity: VisualDensity.compact,
              onSelected: (_) => _setLength(v))),
        ])),
      ]),
    );
  }

  Widget _noteLine(String label, List<String> chips, {String empty = ''}) => InkWell(
    onTap: _editIngredients,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 74, child: Padding(padding: const EdgeInsets.only(top: 3),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _sub)))),
        Expanded(child: chips.isEmpty
          ? Padding(padding: const EdgeInsets.only(top: 3),
              child: Text(empty, style: const TextStyle(fontSize: 11.5, color: Color(0xFFB0A898))))
          : Wrap(spacing: 5, runSpacing: 5, children: [
              for (final c in chips) Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: _lightGreen, borderRadius: BorderRadius.circular(999)),
                child: Text(c, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF3A5230)))),
            ])),
        const Padding(padding: EdgeInsets.only(left: 4, top: 2),
          child: Text('✎', style: TextStyle(fontSize: 14, color: Color(0xFFB0A898)))),
      ]),
    ),
  );

  // ── 셰프 한마디 ──
  Widget _tip(String tip) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: const Color(0xFFFBF3D6), borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFF0E3B6))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('🐸', style: TextStyle(fontSize: 22)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('셰프 개굴이의 한마디', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF8A7A50))),
        const SizedBox(height: 3),
        Text(tip, style: const TextStyle(fontSize: 13, height: 1.45, color: _ink)),
      ])),
    ]),
  );

  // ── 책 카드 ──
  Widget _bookCard(CookedBook c) {
    final on = _picked.contains(c.book.id);
    void toggle() => setState(() { if (!_picked.remove(c.book.id)) _picked.add(c.book.id); });
    return GestureDetector(
      onTap: toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? _green : _line, width: on ? 2 : 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: 70, height: 100,
              child: c.book.cover.isEmpty ? _noCover()
                : Image.network(c.book.cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => _noCover()))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: c.perfect ? _green : _lightGreen, borderRadius: BorderRadius.circular(999)),
                child: Text(c.perfect ? '재료와 딱 맞는 책' : '재료와 잘 맞는 책', style: TextStyle(fontSize: 10,
                  fontWeight: FontWeight.w800, color: c.perfect ? Colors.white : const Color(0xFF4E6B3E)))),
              const SizedBox(height: 6),
              Text(c.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink, height: 1.3)),
              const SizedBox(height: 3),
              Text([c.book.author, c.book.publisher].where((s) => s.trim().isNotEmpty).join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: _sub)),
              const SizedBox(height: 7),
              Text(c.reason, style: const TextStyle(fontSize: 12.5, height: 1.45, color: _ink)),
            ])),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Wrap(spacing: 5, runSpacing: 5, children: [
              for (final m in c.matched) Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFCFE0B4))),
                child: Text(_matchChip(m), style: const TextStyle(fontSize: 10.5, color: Color(0xFF4E6B3E)))),
            ])),
            const SizedBox(width: 8),
            TextButton(onPressed: toggle,
              style: TextButton.styleFrom(backgroundColor: on ? _green : _lightGreen,
                foregroundColor: on ? Colors.white : _green, shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact),
              child: Text(on ? '✓ 골랐어' : '이 책 고르기', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
          ]),
        ]),
      ),
    );
  }

  String _matchChip(String label) {
    for (final key in const ['main', 'spice', 'sauce']) {
      final i = findIngredient(key, label);
      if (i != null) return i.chip;
    }
    return label;
  }

  Widget _noCover() => Container(color: const Color(0xFFEFE8D6), alignment: Alignment.center,
    child: const Text('📕', style: TextStyle(fontSize: 26)));

  Widget _loadingBox() => Container(
    padding: const EdgeInsets.symmetric(vertical: 40),
    alignment: Alignment.center,
    child: const Column(children: [
      Text('🍲', style: TextStyle(fontSize: 44)),
      SizedBox(height: 10),
      CircularProgressIndicator(color: _green, strokeWidth: 2.5),
      SizedBox(height: 12),
      Text('보글보글 요리 중… 재료에 맞는 책을 고르고 있어', style: TextStyle(fontSize: 12.5, color: _sub)),
    ]),
  );

  Widget _errorBox(String msg) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _line)),
    child: Column(children: [
      const Text('🥲', style: TextStyle(fontSize: 34)),
      const SizedBox(height: 8),
      Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: _ink, height: 1.45)),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        OutlinedButton(onPressed: _editIngredients, child: const Text('재료 바꾸기')),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => _cook(), style: FilledButton.styleFrom(backgroundColor: _green),
          child: const Text('다시 요리')),
      ]),
    ]),
  );
}
