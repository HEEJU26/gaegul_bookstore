import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'archive_book_style.dart';
import 'archive_records.dart';
import 'archive_story_reader.dart';
import '../monthly_story/monthly_story_card.dart';
import '../monthly_story/monthly_story_data.dart';
import '../monthly_story/monthly_story_page.dart';

const _paper = Color(0xFFF8F5ED);
const _ink = Color(0xFF493D2D);
const _green = Color(0xFF617348);
const _line = Color(0xFFE4DAC5);
const _white = Color(0xFFFFFEFA);
typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;
String _text(Map<String, dynamic> d, String key) => archiveText(d[key]);
String _monthKey(DateTime? date) => date == null ? 'unknown' : '${date.year}-${date.month}';
String _month(DateTime? date) => date == null ? '완독일 미등록'
  : '${date.year == DateTime.now().year ? '' : '${date.year}년 '}${date.month}월';
int _recent(DateTime? a, DateTime? b) => (b?.millisecondsSinceEpoch ?? 0).compareTo(a?.millisecondsSinceEpoch ?? 0);
bool _contains(String value, String query) => value.toLowerCase().replaceAll(RegExp(r'\s+'), '')
  .contains(query.toLowerCase().replaceAll(RegExp(r'\s+'), ''));

/// Home supplies the existing owner-scoped subscriptions. The two-tab archive
/// does not depend on savedQuotes or bookNotes read permissions.
class ArchiveDashboard extends StatefulWidget {
  const ArchiveDashboard({super.key, required this.uid, required this.books,
    required this.reviews, required this.onOpenBook, required this.onOpenReview,
    required this.onRegister, this.onTalkBook, this.initialStories = false});
  final String uid;
  final bool initialStories;
  final List<_Doc> books, reviews;
  final ValueChanged<String> onOpenBook;
  final void Function(String reviewId, String cover, String? bookId) onOpenReview;
  final void Function(String bookId, Map<String, dynamic> data)? onTalkBook;
  // Kept for compatibility with ReadingHub; registration is only shown on home.
  final VoidCallback onRegister;
  @override State<ArchiveDashboard> createState() => _ArchiveDashboardState();
}

class _ArchiveDashboardState extends State<ArchiveDashboard> {
  late int _tab;
  @override void initState() { super.initState(); _tab = widget.initialStories ? 1 : 0; }
  String _sort = 'recent', _filter = 'all', _query = '';
  bool _searchOpen = false, _openingGroup = false, _openingMonth = false;
  final _search = TextEditingController();
  @override void dispose() { _search.dispose(); super.dispose(); }
  @override void didUpdateWidget(covariant ArchiveDashboard old) {
    super.didUpdateWidget(old);
    if (old.uid != widget.uid) {
      _search.clear(); _query = ''; _searchOpen = false; _filter = 'all'; _tab = widget.initialStories ? 1 : 0;
    }
  }
  List<ArchiveStoryGroup> get _groups => groupArchiveStories(
    books: widget.books.map((d) => ArchiveDocument(d.id, d.data())).toList(),
    reviews: widget.reviews.map((d) => ArchiveDocument(d.id, d.data())).toList());

  Future<void> _openGroup(ArchiveStoryGroup group) async {
    if (_openingGroup || FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
    _openingGroup = true;
    try {
      final action = await Navigator.of(context).push<ArchiveReaderAction>(
        MaterialPageRoute(builder: (_) => ArchiveStoryReader(uid: widget.uid, initialGroup: group)));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid || action != ArchiveReaderAction.talk) return;
      final books = widget.books.where((b) => b.id == group.book?.id);
      if (books.isEmpty) return;
      final book = books.first;
      if (widget.onTalkBook != null) {
        widget.onTalkBook!(book.id, book.data());
      } else {
        widget.onOpenBook(book.id);
      }
    } finally { _openingGroup = false; }
  }

  Future<void> _openMonth(DateTime month) async {
    if (_openingMonth || FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
    _openingMonth = true;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
        MonthlyStoryPage(uid: widget.uid, initialMonth: month)));
    } finally { _openingMonth = false; }
  }

  @override Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return const Center(child: Text('로그인 후 기록을 확인해 주세요.'));
    }
    final content = Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 22, 20, 12), child: Column(children: [
        Row(children: [
          const Expanded(child: Text('기록 보관소', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _ink))),
          IconButton(onPressed: () => setState(() => _searchOpen = !_searchOpen), tooltip: '기록 검색',
            style: IconButton.styleFrom(backgroundColor: _white, foregroundColor: _ink,
              side: const BorderSide(color: _line), shape: const CircleBorder()),
            icon: Icon(_searchOpen ? Icons.close : Icons.search, size: 20)),
        ]),
        const SizedBox(height: 14),
        Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(
          color: const Color(0xFFEDE8DC), borderRadius: BorderRadius.circular(26)),
          child: Row(children: [for (var i = 0; i < 2; i++) Expanded(child: Semantics(
            button: true, selected: _tab == i,
            child: InkWell(onTap: () => setState(() => _tab = i), borderRadius: BorderRadius.circular(24),
              child: AnimatedContainer(duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                decoration: BoxDecoration(color: _tab == i ? _white : Colors.transparent,
                  borderRadius: BorderRadius.circular(24)),
                child: Text(i == 0 ? '책장' : '이야기 ${widget.reviews.length}', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: _ink, fontWeight: _tab == i ? FontWeight.w700 : FontWeight.w400)),
              ))))])),
        if (_searchOpen) ...[
          const SizedBox(height: 12),
          TextField(controller: _search, autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(hintText: _tab == 0 ? '책 제목·저자 검색' : '책·이야기 제목·본문 검색',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _query.isEmpty ? null : IconButton(tooltip: '검색 지우기', icon: const Icon(Icons.clear, size: 18),
                onPressed: () { _search.clear(); setState(() => _query = ''); }),
              filled: true, fillColor: _white, isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: _line)))),
        ] else if (_query.isNotEmpty) Align(alignment: Alignment.centerLeft,
          child: InputChip(label: Text('검색: $_query'), onDeleted: () {
            _search.clear(); setState(() => _query = '');
          })),
      ])),
      Expanded(child: Stack(children: [
        Positioned.fill(child: _tab == 0 ? _bookshelf() : _stories()),
        Positioned(left: 0, right: 0, bottom: 0, height: _tab == 0 ? 56 : 32,
          child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0x00F8F5ED), _paper]))))),
      ])),
    ]);
    return ColoredBox(color: _paper, child: LayoutBuilder(builder: (context, bounds) {
      final minimum = (_searchOpen ? 430.0 : 350.0) *
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.7);
      return bounds.maxHeight >= minimum ? content
        : SingleChildScrollView(child: SizedBox(height: minimum, child: content));
    }));
  }
  Widget _filterChip(String label, String value) => ChoiceChip(
    label: Text(label, style: TextStyle(fontSize: 12, color: _filter == value ? Colors.white : _ink)),
    selected: _filter == value, onSelected: (_) => setState(() => _filter = value),
    showCheckmark: false, selectedColor: const Color(0xFF39352C), backgroundColor: _white,
    side: BorderSide(color: _filter == value ? const Color(0xFF39352C) : _line),
    shape: const StadiumBorder(), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
  Widget _empty(String message) => Container(width: double.infinity, padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(color: _white, border: Border.all(color: _line), borderRadius: BorderRadius.circular(20)),
    child: Text(message, textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, height: 1.7, color: _green)));

  Widget _bookshelf() {
    final books = widget.books.where((b) => _contains('${_text(b.data(), 'title')} ${_text(b.data(), 'author')}', _query)).toList();
    books.sort((a, b) {
      if (_sort == 'title') return _text(a.data(), 'title').compareTo(_text(b.data(), 'title'));
      final field = _sort == 'registered' ? 'registeredAt' : 'completedAt';
      final order = _recent(archiveDate(a.data()[field] ?? a.data()['registeredAt']),
        archiveDate(b.data()[field] ?? b.data()['registeredAt']));
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    final reading = books.where((b) => b.data()['status'] != 'completed').toList();
    final months = <String, List<_Doc>>{};
    for (final book in books.where((b) => b.data()['status'] == 'completed')) {
      months.putIfAbsent(_monthKey(archiveDate(book.data()['completedAt'])), () => []).add(book);
    }
    final keys = months.keys.toList()..sort((a, b) => _recent(
      archiveDate(months[a]!.first.data()['completedAt']), archiveDate(months[b]!.first.data()['completedAt'])));
    return Column(children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Row(children: [
        Expanded(child: Text('책 ${books.length}권 · 이야기 ${widget.reviews.length}장',
          style: const TextStyle(fontSize: 11, height: 1.5, color: _ink))),
        const SizedBox(width: 8),
        PopupMenuButton<String>(initialValue: _sort, onSelected: (v) => setState(() => _sort = v),
          itemBuilder: (_) => const [PopupMenuItem(value: 'recent', child: Text('최근 읽은 순')),
            PopupMenuItem(value: 'registered', child: Text('최근 등록 순')), PopupMenuItem(value: 'title', child: Text('제목 순'))],
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('${{'recent': '최근 읽은 순', 'registered': '최근 등록 순', 'title': '제목 순'}[_sort]} ⌄',
              style: const TextStyle(fontSize: 11, color: _ink)))),
      ])),
      // Keep the title, tabs and count/sort row fixed. Only the full-height
      // wooden cabinet scrolls, so every completed month remains reachable.
      Expanded(child: LayoutBuilder(builder: (context, viewport) {
        return SingleChildScrollView(
          key: PageStorageKey('archive-month-shelves-${widget.uid}'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: books.isEmpty && _query.isNotEmpty ? _empty('검색한 책이 없어요.')
            : Align(alignment: Alignment.topCenter, child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Stack(children: [
                Positioned(top: 0, left: 0, right: 0, child: Align(alignment: Alignment.topCenter,
                  child: Image.asset('assets/images/frog_peek.png', width: 96, height: 55,
                    fit: BoxFit.contain, excludeFromSemantics: true))),
                Padding(padding: const EdgeInsets.only(top: 46), child: Container(
                  // Fill the viewport even with just one month. Do not invent
                  // empty months; additional real months extend this cabinet.
                  constraints: BoxConstraints(minHeight: math.max(0.0, viewport.maxHeight - 46)),
                  padding: const EdgeInsets.fromLTRB(11, 15, 11, 13),
                  decoration: BoxDecoration(color: const Color(0xFFD6C2A0),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(40), bottom: Radius.circular(12)),
                    border: Border.all(color: const Color(0xFF847357), width: 2),
                    boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 7, offset: Offset(0, 4))]),
                  child: Container(clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(color: const Color(0xFFB7A17C),
                      border: Border.all(color: const Color(0xFF917C58), width: 1),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24), bottom: Radius.circular(4))),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      _shelfRow('읽는 중 · ${reading.length}', reading),
                      for (final key in keys) _shelfRow(
                        '${key == 'unknown' ? '완독일 미등록' : '${_month(archiveDate(months[key]!.first.data()['completedAt']))}에 다 읽음'} · ${months[key]!.length}', months[key]!),
                      if (keys.isEmpty) _shelfRow('다 읽은 책 · 0', const []),
                    ])),
                )),
              ]))),
        );
      })),
    ]);
  }
  Widget _shelfRow(String label, List<_Doc> books) => LayoutBuilder(builder: (context, bounds) {
    final scale = (MediaQuery.textScalerOf(context).scale(10) / 10).clamp(1.0, 2.0).toDouble();
    final spineWidth = (34 * scale).clamp(34.0, 52.0).toDouble();
    final capacity = math.min(7, math.max(1, ((bounds.maxWidth - 20) / (spineWidth + 6)).floor()));
    final count = books.length <= capacity ? books.length
      : math.max(0, math.min(capacity - 1, ((bounds.maxWidth - 64) / (spineWidth + 6)).floor()));
    return Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE3D1AF), width: 7))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: _paper, borderRadius: BorderRadius.circular(12)),
          child: Text(label, style: const TextStyle(fontSize: 10, height: 1.25, color: _green))),
        const SizedBox(height: 5),
        if (books.isEmpty) SizedBox(height: 96 * scale, child: const Center(child: Text('새로운 책을 기다리는 자리',
          style: TextStyle(fontSize: 11, color: Color(0xFFF5EBD6)))))
        else Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final book in books.take(count)) Padding(padding: const EdgeInsets.only(right: 6),
            child: ArchiveBookSpine(title: _text(book.data(), 'title'), width: spineWidth,
              height: (98.0 + archiveBookColorIndex(bookId: book.id, reviewId: _text(book.data(), 'reviewId')) % 3 * 5) * scale,
              color: archiveBookColor(bookId: book.id, reviewId: _text(book.data(), 'reviewId')),
              onTap: () => widget.onOpenBook(book.id))),
          if (count < books.length) Padding(padding: const EdgeInsets.only(bottom: 36),
            child: Semantics(label: '이 칸의 책 ${books.length}권 모두 보기', button: true,
              child: InkWell(onTap: () => _showShelfBooks(label, books), borderRadius: BorderRadius.circular(18),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: _paper, borderRadius: BorderRadius.circular(18)),
                  child: Text('+${books.length - count}', style: const TextStyle(fontSize: 11, color: _ink)))))),
        ]),
      ]));
  });
  void _showShelfBooks(String title, List<_Doc> books) => showModalBottomSheet<void>(
    context: context, showDragHandle: true, backgroundColor: _paper,
    builder: (c) => SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(14), child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: _ink))),
      Expanded(child: ListView(children: [for (final book in books) ListTile(
        leading: ArchiveBookCover(title: _text(book.data(), 'title'), url: _text(book.data(), 'cover'), width: 34,
          color: archiveBookColor(bookId: book.id, reviewId: _text(book.data(), 'reviewId'))),
        title: Text(_text(book.data(), 'title')), subtitle: Text(_text(book.data(), 'author')),
        onTap: () { Navigator.pop(c); widget.onOpenBook(book.id); },
      )])),
    ])));

  Widget _stories() {
    // Monthly words always use all of this owner's saved stories. Searching or
    // changing a book-status filter must not alter a month's word counts.
    final monthly = MonthlyStoryCollection.fromDocuments(
      books: widget.books.map((doc) => ArchiveDocument(doc.id, doc.data())).toList(),
      reviews: widget.reviews.map((doc) => ArchiveDocument(doc.id, doc.data())).toList(),
      now: DateTime.now());
    final summary = monthly.month(monthly.bannerMonth);
    final groups = _groups.where((group) {
      if (_filter == 'reading' && !group.readingBook) return false;
      if (_filter == 'completed' && !group.completedBook) return false;
      return _contains('${group.title} ${group.author}', _query) || group.stories.any((story) =>
        _contains('${story.text('title')} ${story.text('body')} ${archiveUserWords(story)}', _query));
    }).toList();
    return ListView(key: PageStorageKey('archive-story-groups-$_filter'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        MonthlyStoryBanner(summary: summary, onTap: () => _openMonth(summary.month)),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 7, runSpacing: 6, children: [
          _filterChip('전체', 'all'), _filterChip('읽는 중', 'reading'), _filterChip('다 읽음', 'completed'),
        ])),
        const SizedBox(height: 14),
        if (groups.isEmpty) _empty(_query.isEmpty && _filter == 'all'
          ? '아직 남긴 이야기가 없어요.\n책에서 떠오른 생각을 개굴이에게 들려주세요.' : '조건에 맞는 이야기가 없어요.')
        else for (final group in groups) _storyCard(group),
      ]);
  }
  Widget _storyCard(ArchiveStoryGroup group) {
    final story = group.representative;
    final complete = group.completedBook;
    final color = archiveBookColor(bookId: group.book?.id ?? group.key, reviewId: group.colorSeed);
    final status = group.freeConversation ? '자유 이야기' : complete ? '다 읽음' : group.readingBook ? '읽는 중' : '남겨 둔 기록';
    return Padding(padding: const EdgeInsets.only(bottom: 16, top: 5), child: Stack(clipBehavior: Clip.none, children: [
      if (group.stories.length > 1) Positioned(left: 10, right: 10, top: -6, bottom: 6,
        child: DecoratedBox(decoration: BoxDecoration(color: const Color(0xFFF0ECE1),
          border: Border.all(color: _line), borderRadius: BorderRadius.circular(20)))),
      Material(color: complete ? const Color(0xFFFFFCED) : _white,
        elevation: 1, shadowColor: const Color(0x19000000), clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: complete ? const Color(0xFFE2D79E) : _line)),
        child: InkWell(onTap: () => _openGroup(group), child: Padding(padding: const EdgeInsets.all(15),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ArchiveBookCover(title: group.title, url: group.cover, width: 54, color: color),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(group.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 4),
              Wrap(spacing: 7, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(complete ? '대표 이야기' : '최근 이야기', style: const TextStyle(fontSize: 10, color: Color(0xFF8E8068))),
                Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: complete ? const Color(0xFFF1E7BB) : const Color(0xFFE6ECD9),
                    borderRadius: BorderRadius.circular(10)),
                  child: Text(status, style: const TextStyle(fontSize: 10, color: _green))),
              ]),
              const SizedBox(height: 6),
              Text(archiveStoryTitle(story), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, height: 1.35, color: _ink)),
              const SizedBox(height: 5),
              Text(archivePreview(story), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, height: 1.5, color: Color(0xFF8A795F))),
              const SizedBox(height: 8),
              Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFEDE8DA), borderRadius: BorderRadius.circular(12)),
                child: Text('이야기 ${group.stories.length}장 ›', style: const TextStyle(fontSize: 11, color: _ink))),
            ])),
          ])))),
    ]));
  }
}
