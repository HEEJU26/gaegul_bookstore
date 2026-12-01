import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'archive_book_style.dart';
import 'archive_records.dart';
import 'archive_story_reader.dart';
import '../story/book_card_repository.dart';
import '../story/daily_entry_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 클래스: _Doc
/// 목적: Firestore 문서 한 건의 짧은 이름.
typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

/// 작성: 기존 개발팀
/// 함수: _text
/// 목적: 문서 필드를 문자열로 읽는다.
/// 인자: d — 문서 필드
///       key — 필드 이름
String _text(Map<String, dynamic> d, String key) => archiveText(d[key]);

/// 작성: 기존 개발팀
/// 함수: _monthKey
/// 목적: 완독 월 묶음 열쇠(`연-월`, 없으면 `unknown`).
/// 인자: date — 완독 시각
String _monthKey(DateTime? date) => date == null ? 'unknown' : '${date.year}-${date.month}';

/// 작성: 기존 개발팀
/// 함수: _month
/// 목적: 완독 월 이름(올해면 "N월", 아니면 "YYYY년 N월").
/// 인자: date — 완독 시각. 없으면 "완독일 미등록"
String _month(DateTime? date) => date == null ? '완독일 미등록'
  : '${date.year == DateTime.now().year ? '' : '${date.year}년 '}${date.month}월';

/// 작성: 기존 개발팀
/// 함수: _recent
/// 목적: 최근 시각이 앞에 오도록 정렬 비교값을 돌려준다.
/// 인자: a — 앞 항목 시각
///       b — 뒤 항목 시각
int _recent(DateTime? a, DateTime? b) => (b?.millisecondsSinceEpoch ?? 0).compareTo(a?.millisecondsSinceEpoch ?? 0);

/// 작성: 기존 개발팀
/// 함수: _contains
/// 목적: 공백과 대소문자를 무시하고 검색어가 들어 있는지 본다.
/// 인자: value — 찾을 곳
///       query — 검색어
bool _contains(String value, String query) => value.toLowerCase().replaceAll(RegExp(r'\s+'), '')
  .contains(query.toLowerCase().replaceAll(RegExp(r'\s+'), ''));

/// 작성: 기존 개발팀
/// 수정: 2026-11-27 21:21 · 박건준
/// 클래스: ArchiveDashboard
/// 목적: 기록 보관소 탭. 책장 탭(읽는 중·완독 월별 선반)과 이야기 탭(필터,
///       책별 이야기 묶음)을 그리고, 검색을 제공한다.
///       홈이 이미 가진 본인 구독 결과를 받으며 `savedQuotes`·`bookNotes` 읽기
///       권한은 필요 없다.
/// 근거: 기획 — 최종기획서 3장 "기록 보관소: 책장 탭, 이야기 탭"
class ArchiveDashboard extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:12 · 박건준
  /// 함수: ArchiveDashboard
  /// 목적: 기록 보관소를 만든다.
  /// 인자: uid — 사용자 id
  ///       books — 서재 책 문서(최근순)
  ///       reviews — 이야기 문서(최근순)
  ///       onOpenBook — 책등을 누르면 책 문서 id로 부른다
  ///       onTalkBook — 읽기 화면에서 "이 책으로 이야기하기"를 고르면 부른다
  ///       initialStories — 이야기 탭으로 열면 true
  ///       auth — Firebase 로그인. 테스트에서 바꿔 넣을 때만 넘긴다
  ///       bookCards — 책 카드 구독. 테스트에서 바꿔 넣을 때만 넘긴다
  const ArchiveDashboard({super.key, required this.uid, required this.books,
    required this.reviews, required this.onOpenBook, this.onTalkBook,
    this.initialStories = false, this.auth, this.bookCards});
  final String uid;
  final bool initialStories;
  final List<_Doc> books, reviews;
  final ValueChanged<String> onOpenBook;
  final void Function(String bookId, Map<String, dynamic> data)? onTalkBook;
  final FirebaseAuth? auth;
  final Stream<QuerySnapshot<Map<String, dynamic>>>? bookCards;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 탭·검색·정렬 상태를 가진 `_ArchiveDashboardState`를 만든다.
  @override State<ArchiveDashboard> createState() => _ArchiveDashboardState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-02 01:12 · 박건준
/// 클래스: _ArchiveDashboardState
/// 목적: 탭, 정렬·필터, 검색어, 화면 여는 중 여부를 관리한다.
class _ArchiveDashboardState extends State<ArchiveDashboard> {
  /// 지금 탭(0 책장, 1 이야기)
  late int _tab;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 처음 탭을 정한다.
  @override void initState() { super.initState(); _tab = widget.initialStories ? 1 : 0; }

  /// `_sort`: 책장 정렬(`recent`·`registered`·`title`). `_filter`: 이야기
  /// 필터(`all`·`reading`·`completed`). `_query`: 검색어
  String _sort = 'recent', _filter = 'all', _query = '';

  /// 검색창을 열었는지, 이야기 읽기 화면을 여는 중인지
  bool _searchOpen = false, _openingGroup = false;

  /// 책 카드(다 읽은 이야기) 구독. 다 만든 카드가 있는 서재 책을 표시한다
  late Stream<QuerySnapshot<Map<String, dynamic>>> _bookCards =
      widget.bookCards ?? BookCardRepository().cards(widget.uid).snapshots();

  /// 작성: 2026-12-02 01:10 · 박건준
  /// 함수: _auth
  /// 목적: 로그인(테스트에서는 넘겨받은 것).
  FirebaseAuth get _auth => widget.auth ?? FirebaseAuth.instance;

  /// 검색어 입력칸
  final _search = TextEditingController();

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 검색 입력칸을 정리한다.
  @override void dispose() { _search.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:12 · 박건준
  /// 함수: didUpdateWidget
  /// 목적: 사용자가 바뀌면 검색·필터·탭을 처음으로 되돌린다.
  /// 인자: old — 이전 위젯
  @override void didUpdateWidget(covariant ArchiveDashboard old) {
    super.didUpdateWidget(old);
    if (old.uid != widget.uid) {
      _bookCards = widget.bookCards ?? BookCardRepository().cards(widget.uid).snapshots();
      _search.clear(); _query = ''; _searchOpen = false; _filter = 'all'; _tab = widget.initialStories ? 1 : 0;
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _groups
  /// 목적: 서재·이야기 문서로 책별 이야기 묶음을 만든다.
  List<ArchiveStoryGroup> get _groups => groupArchiveStories(
    books: widget.books.map((d) => ArchiveDocument(d.id, d.data())).toList(),
    reviews: widget.reviews.map((d) => ArchiveDocument(d.id, dailyEntryAsStory(d.data()))).toList());

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:12 · 박건준
  /// 함수: _openGroup
  /// 목적: 이야기 읽기 화면을 열고, "이 책으로 이야기하기"를 고르고 돌아오면
  ///       그 책으로 이야기를 시작한다(없으면 책 상세를 연다).
  /// 인자: group — 열 이야기 묶음
  Future<void> _openGroup(ArchiveStoryGroup group) async {
    if (_openingGroup || _auth.currentUser?.uid != widget.uid) return;
    _openingGroup = true;
    try {
      // → 로직 이동: ArchiveStoryReader()
      final action = await Navigator.of(context).push<ArchiveReaderAction>(
        MaterialPageRoute(builder: (_) => ArchiveStoryReader(uid: widget.uid, initialGroup: group)));
      if (!mounted || _auth.currentUser?.uid != widget.uid || action != ArchiveReaderAction.talk) return;
      final books = widget.books.where((b) => b.id == group.book?.id);
      if (books.isEmpty) return;
      final book = books.first;
      if (widget.onTalkBook != null) {
        // → 로직 이동: showStoryLauncher()
        widget.onTalkBook!(book.id, book.data());
      } else {
        // → 로직 이동: HubBookDetail()
        widget.onOpenBook(book.id);
      }
    } finally { _openingGroup = false; }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:12 · 박건준
  /// 함수: build
  /// 목적: 제목·검색 버튼, 두 탭 전환, 검색창, 지금 탭 내용을 그린다. 화면이
  ///       낮으면 전체를 스크롤한다(트리 모양은 높이와 상관없이 같다).
  @override Widget build(BuildContext context) {
    if (_auth.currentUser?.uid != widget.uid) {
      return const Center(child: Text('로그인하면 기록을 볼 수 있어.'));
    }
    final content = Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 22, 20, 12), child: Column(children: [
        Row(children: [
          const Expanded(child: Text('기록 보관소', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink))),
          IconButton(onPressed: () => setState(() => _searchOpen = !_searchOpen), tooltip: '기록 검색',
            style: IconButton.styleFrom(backgroundColor: AppColors.surface, foregroundColor: AppColors.ink,
              side: const BorderSide(color: AppColors.line), shape: const CircleBorder()),
            icon: Icon(_searchOpen ? Icons.close : Icons.search, size: 20)),
        ]),
        const SizedBox(height: 14),
        // 책장 / 이야기 탭 전환
        Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(
          color: const Color(0xFFEDE8DC), borderRadius: BorderRadius.circular(26)),
          child: Row(children: [for (var i = 0; i < 2; i++) Expanded(child: Semantics(
            button: true, selected: _tab == i,
            child: InkWell(onTap: () => setState(() => _tab = i), borderRadius: AppShapes.radiusLarge,
              child: AnimatedContainer(duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                decoration: BoxDecoration(color: _tab == i ? AppColors.surface : Colors.transparent,
                  borderRadius: AppShapes.radiusLarge),
                child: Text(i == 0 ? '책장' : '이야기 ${widget.reviews.length}', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.ink, fontWeight: _tab == i ? FontWeight.w700 : FontWeight.w400)),
              ))))])),
        // 검색창(열렸을 때) 또는 검색어 칩
        if (_searchOpen) ...[
          const SizedBox(height: 12),
          TextField(key: const ValueKey('archive-search'), controller: _search, autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(hintText: _tab == 0 ? '책 제목·저자 검색' : '책·이야기 제목·본문 검색',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _query.isEmpty ? null : IconButton(tooltip: '검색 지우기', icon: const Icon(Icons.clear, size: 18),
                onPressed: () { _search.clear(); setState(() => _query = ''); }),
              filled: true, fillColor: AppColors.surface, isDense: true,
              border: OutlineInputBorder(borderRadius: AppShapes.radiusCard, borderSide: const BorderSide(color: AppColors.line)))),
        ] else if (_query.isNotEmpty) Align(alignment: Alignment.centerLeft,
          child: InputChip(label: Text('검색: $_query'), onDeleted: () {
            _search.clear(); setState(() => _query = '');
          })),
      ])),
      // 탭 내용과 아래쪽 흐림 효과
      Expanded(child: Stack(children: [
        Positioned.fill(child: _tab == 0 ? _bookshelf() : _stories()),
        Positioned(left: 0, right: 0, bottom: 0, height: _tab == 0 ? 56 : 32,
          child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0x00FAF6EF), AppColors.background]))))),
      ])),
    ]);
    // 높이에 따라 감싸는 위젯을 바꾸지 않는다(바꾸면 검색창이 새로 만들어져
    // 키보드가 닫힌다). 늘 스크롤 하나로 감싸고 높이만 정한다
    return ColoredBox(color: AppColors.background, child: LayoutBuilder(builder: (context, bounds) {
      final minimum = (_searchOpen ? 430.0 : 350.0) *
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 1.7);
      return SingleChildScrollView(child: SizedBox(height: math.max(bounds.maxHeight, minimum), child: content));
    }));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _filterChip
  /// 목적: 이야기 필터 칩을 그린다.
  /// 인자: label — 칩 이름
  ///       value — 필터 값
  Widget _filterChip(String label, String value) => ChoiceChip(
    label: Text(label, style: TextStyle(fontSize: 12, color: _filter == value ? Colors.white : AppColors.ink)),
    selected: _filter == value, onSelected: (_) => setState(() => _filter = value),
    showCheckmark: false, selectedColor: const Color(0xFF39352C), backgroundColor: AppColors.surface,
    side: BorderSide(color: _filter == value ? const Color(0xFF39352C) : AppColors.line),
    shape: const StadiumBorder(), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _empty
  /// 목적: 비었을 때의 안내 카드를 그린다.
  /// 인자: message — 안내 문구
  Widget _empty(String message) => Container(width: double.infinity, padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(20)),
    child: Text(message, textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, height: 1.7, color: AppColors.primary)));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _bookshelf
  /// 목적: 책장 탭. 검색·정렬한 책을 읽는 중 선반과 완독 월별 선반에 꽂는다.
  ///       제목·탭·개수 줄은 고정하고 나무 책장만 스크롤한다.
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
          style: const TextStyle(fontSize: 11, height: 1.5, color: AppColors.ink))),
        const SizedBox(width: 8),
        PopupMenuButton<String>(initialValue: _sort, onSelected: (v) => setState(() => _sort = v),
          itemBuilder: (_) => const [PopupMenuItem(value: 'recent', child: Text('최근 읽은 순')),
            PopupMenuItem(value: 'registered', child: Text('최근 등록 순')), PopupMenuItem(value: 'title', child: Text('제목 순'))],
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('${{'recent': '최근 읽은 순', 'registered': '최근 등록 순', 'title': '제목 순'}[_sort]} ⌄',
              style: const TextStyle(fontSize: 11, color: AppColors.ink)))),
      ])),
      // 제목·탭·개수·정렬 줄은 고정하고 전체 높이 나무 책장만 스크롤해, 모든 완독
      // 월에 닿을 수 있게 한다.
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
                  // 한 달뿐이어도 화면을 채운다. 빈 달은 지어내지 않고, 실제 달이 늘면 책장이
                  // 길어진다.
                  constraints: BoxConstraints(minHeight: math.max(0.0, viewport.maxHeight - 46)),
                  padding: const EdgeInsets.fromLTRB(11, 15, 11, 13),
                  decoration: BoxDecoration(color: const Color(0xFFD6C2A0),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(40), bottom: Radius.circular(12)),
                    border: Border.all(color: const Color(0xFF847357), width: 2),
                    boxShadow: const [BoxShadow(color: AppColors.shadow, blurRadius: 7, offset: Offset(0, 4))]),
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

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _shelfRow
  /// 목적: 선반 한 칸(이름표와 책등). 너비에 들어가는 만큼(최대 7권) 꽂고 남은
  ///       책은 "+N" 버튼으로 모아 보여 준다.
  /// 인자: label — 선반 이름표
  ///       books — 꽂을 책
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
          decoration: BoxDecoration(color: AppColors.background, borderRadius: AppShapes.radiusSmall),
          child: Text(label, style: const TextStyle(fontSize: 10, height: 1.25, color: AppColors.primary))),
        const SizedBox(height: 5),
        if (books.isEmpty) SizedBox(height: 96 * scale, child: const Center(child: Text('새로운 책을 기다리는 자리',
          style: TextStyle(fontSize: 11, color: Color(0xFFF5EBD6)))))
        else Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final book in books.take(count)) Padding(padding: const EdgeInsets.only(right: 6),
            child: ArchiveBookSpine(title: _text(book.data(), 'title'), width: spineWidth,
              height: (98.0 + archiveBookColorIndex(bookId: book.id, reviewId: _text(book.data(), 'reviewId')) % 3 * 5) * scale,
              color: archiveBookColor(bookId: book.id, reviewId: _text(book.data(), 'reviewId')),
              // → 로직 이동: HubBookDetail()
              onTap: () => widget.onOpenBook(book.id))),
          if (count < books.length) Padding(padding: const EdgeInsets.only(bottom: 36),
            child: Semantics(label: '이 칸의 책 ${books.length}권 모두 보기', button: true,
              child: InkWell(onTap: () => _showShelfBooks(label, books), borderRadius: AppShapes.radiusCard,
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: AppColors.background, borderRadius: AppShapes.radiusCard),
                  child: Text('+${books.length - count}', style: const TextStyle(fontSize: 11, color: AppColors.ink)))))),
        ]),
      ]));
  });

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _showShelfBooks
  /// 목적: 선반의 책 전체를 아래 창 목록으로 보여 준다.
  /// 인자: title — 선반 이름표
  ///       books — 선반의 책
  void _showShelfBooks(String title, List<_Doc> books) => showModalBottomSheet<void>(
    context: context, showDragHandle: true, backgroundColor: AppColors.background,
    builder: (c) => SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(14), child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink))),
      Expanded(child: ListView(children: [for (final book in books) ListTile(
        leading: ArchiveBookCover(title: _text(book.data(), 'title'), url: _text(book.data(), 'cover'), width: 34,
          color: archiveBookColor(bookId: book.id, reviewId: _text(book.data(), 'reviewId'))),
        title: Text(_text(book.data(), 'title')), subtitle: Text(_text(book.data(), 'author')),
        // → 로직 이동: HubBookDetail()
        onTap: () { Navigator.pop(c); widget.onOpenBook(book.id); },
      )])),
    ])));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:21 · 박건준
  /// 함수: _stories
  /// 목적: 이야기 탭. 필터 칩과 책별 이야기 묶음을 그린다.
  Widget _stories() {
    final groups = _groups.where((group) {
      if (_filter == 'reading' && !group.readingBook) return false;
      if (_filter == 'completed' && !group.completedBook) return false;
      return _contains('${group.title} ${group.author}', _query) || group.stories.any((story) =>
        _contains('${story.text('title')} ${story.text('body')} ${archiveUserWords(story)}', _query));
    }).toList();
    return ListView(key: PageStorageKey('archive-story-groups-$_filter'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 7, runSpacing: 6, children: [
          _filterChip('전체', 'all'), _filterChip('읽는 중', 'reading'), _filterChip('다 읽음', 'completed'),
        ])),
        const SizedBox(height: 14),
        if (groups.isEmpty) _empty(_query.isEmpty && _filter == 'all'
          ? '아직 남긴 이야기가 없어요.\n책에서 떠오른 생각을 개굴이에게 들려주세요.' : '조건에 맞는 이야기가 없어요.')
        else for (final group in groups) _storyCard(group),
      ]);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:26 · 박건준
  /// 함수: _storyCard
  /// 목적: 책별 이야기 묶음 카드(표지, 제목, 상태, 대표 이야기 제목·미리보기,
  ///       장 수). 두 장 이상이면 뒤에 종이를 한 장 더 겹쳐 그린다. 누르면 읽기
  ///       화면을 연다. 책 카드 구독으로 다 읽은 이야기 표시를 정한다
  ///       (`_storyCardBody`).
  /// 인자: group — 이야기 묶음
  Widget _storyCard(ArchiveStoryGroup group) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _bookCards,
    builder: (context, cards) => _storyCardBody(group, hasBookCard: group.book != null &&
        (cards.data?.docs ?? const []).any((c) => c.data()['bookId'] == group.book!.id && c.data()['status'] == 'ready')));

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _storyCardBody
  /// 목적: 책별 이야기 묶음 카드 하나를 그린다. 다 읽은 이야기(책 카드)가
  ///       있으면 "다 읽은 이야기" 표시를 붙인다.
  /// 인자: group — 책별 이야기 묶음
  ///       hasBookCard — 이 책의 책 카드가 있으면 true
  Widget _storyCardBody(ArchiveStoryGroup group, {required bool hasBookCard}) {
    final story = group.representative;
    final complete = group.completedBook;
    final color = archiveBookColor(bookId: group.book?.id ?? group.key, reviewId: group.colorSeed);
    final status = complete ? '다 읽음' : group.readingBook ? '읽는 중' : '남겨 둔 기록';
    return Padding(padding: const EdgeInsets.only(bottom: 16, top: 5), child: Stack(clipBehavior: Clip.none, children: [
      if (group.stories.length > 1) Positioned(left: 10, right: 10, top: -6, bottom: 6,
        child: DecoratedBox(decoration: BoxDecoration(color: const Color(0xFFF0ECE1),
          border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(20)))),
      Material(color: complete ? const Color(0xFFFFFCED) : AppColors.surface,
        elevation: 1, shadowColor: const Color(0x19000000), clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: complete ? const Color(0xFFE2D79E) : AppColors.line)),
        child: InkWell(onTap: () => _openGroup(group), child: Padding(padding: const EdgeInsets.all(15),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ArchiveBookCover(title: group.title, url: group.cover, width: 54, color: color),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(group.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: AppColors.ink)),
              const SizedBox(height: 4),
              Wrap(spacing: 7, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(complete ? '대표 이야기' : '최근 이야기', style: const TextStyle(fontSize: 10, color: Color(0xFF8E8068))),
                Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: complete ? const Color(0xFFF1E7BB) : const Color(0xFFE6ECD9),
                    borderRadius: BorderRadius.circular(10)),
                  child: Text(status, style: const TextStyle(fontSize: 10, color: AppColors.primary))),
                if (hasBookCard) Container(key: ValueKey('archive-book-card-${group.book!.id}'),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                  child: const Text('다 읽은 이야기', style: TextStyle(fontSize: 10, color: Colors.white))),
              ]),
              const SizedBox(height: 6),
              Text(archiveStoryTitle(story), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, height: 1.35, color: AppColors.ink)),
              const SizedBox(height: 5),
              Text(archivePreview(story), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, height: 1.5, color: Color(0xFF8A795F))),
              const SizedBox(height: 8),
              Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFEDE8DA), borderRadius: AppShapes.radiusSmall),
                child: Text('이야기 ${group.stories.length}장 ›', style: const TextStyle(fontSize: 11, color: AppColors.ink))),
            ])),
          ])))),
    ]));
  }
}
