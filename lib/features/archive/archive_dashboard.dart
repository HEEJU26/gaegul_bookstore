import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
/// 수정: 2026-12-02 01:20 · 박건준
/// 클래스: ArchiveDashboard
/// 목적: 기록 보관소 탭. 책장 탭(읽는 중·완독 월별 묶음을 표지 격자나 나무
///       책장 책등으로)과 이야기 탭(필터, 책별 이야기 묶음)을 그리고, 검색을
///       제공한다. 화면 전체가 바깥 스크롤 하나로 움직이고 탭 줄만 위에 붙는다.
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
/// 수정: 2026-12-02 01:20 · 박건준
/// 클래스: _ArchiveDashboardState
/// 목적: 탭, 정렬·필터, 검색어, 화면 여는 중 여부를 관리한다.
class _ArchiveDashboardState extends State<ArchiveDashboard> {
  /// 지금 탭(0 책장, 1 이야기)
  late int _tab;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:20 · 박건준
  /// 함수: initState
  /// 목적: 처음 탭을 정한다.
  @override void initState() { super.initState(); _tab = widget.initialStories ? 1 : 0; _loadView(); }

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: _loadView
  /// 목적: 기기에 저장한 책장 보기를 읽는다. 읽지 못하면 표지 보기.
  Future<void> _loadView() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(viewModeKey);
      if (mounted && saved != null) setState(() => _covers = saved != 'spines');
    } catch (_) {
      // 저장소를 못 읽어도 표지 보기로 쓴다
    }
  }

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: _setView
  /// 목적: 책장 보기를 바꾸고 기기에 저장한다.
  /// 인자: covers — 표지 보기면 true
  Future<void> _setView(bool covers) async {
    setState(() => _covers = covers);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(viewModeKey, covers ? 'covers' : 'spines');
    } catch (_) {
      // 저장하지 못해도 지금 화면에는 반영된다
    }
  }

  /// `_sort`: 책장 정렬(`recent`·`registered`·`title`). `_filter`: 이야기
  /// 필터(`all`·`reading`·`completed`). `_query`: 검색어
  String _sort = 'recent', _filter = 'all', _query = '';

  /// 검색창을 열었는지, 이야기 읽기 화면을 여는 중인지
  bool _searchOpen = false, _openingGroup = false;

  /// 책장 보기: 표지(기본)이면 true, 책등이면 false. 기기에 저장한다
  bool _covers = true;

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 변수: viewModeKey
  /// 목적: 책장 보기(covers·spines)를 기기에 저장하는 열쇠.
  static const viewModeKey = 'archive_shelf_view';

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
  /// 수정: 2026-12-02 01:19 · 박건준
  /// 함수: build
  /// 목적: 제목·검색 버튼, 두 탭 전환(위에 붙음), 검색창, 지금 탭 내용을 바깥
  ///       스크롤(`CustomScrollView`) 하나에 그린다. 안쪽에 따로 스크롤되는
  ///       영역이 없고, 높이에 따라 트리 모양이 바뀌지 않는다.
  /// 근거: 기획 — 12c 결정 "기록 보관소: 화면 전체가 한 번에 스크롤"
  @override Widget build(BuildContext context) {
    if (_auth.currentUser?.uid != widget.uid) {
      return const Center(child: Text('로그인하면 기록을 볼 수 있어.'));
    }
    final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1.0, 2.0).toDouble();
    return ColoredBox(color: AppColors.background, child: CustomScrollView(
      key: PageStorageKey('archive-scroll-${widget.uid}'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // 제목과 검색 버튼(스크롤하면 올라간다)
        SliverPadding(padding: const EdgeInsets.fromLTRB(20, 22, 20, 8), sliver: SliverToBoxAdapter(child: Row(children: [
          const Expanded(child: Text('기록 보관소', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink))),
          IconButton(onPressed: () => setState(() => _searchOpen = !_searchOpen), tooltip: '기록 검색',
            style: IconButton.styleFrom(backgroundColor: AppColors.surface, foregroundColor: AppColors.ink,
              side: const BorderSide(color: AppColors.line), shape: const CircleBorder()),
            icon: Icon(_searchOpen ? Icons.close : Icons.search, size: 20)),
        ]))),
        // 책장 / 이야기 탭 전환(위에 붙는다)
        SliverPersistentHeader(pinned: true, delegate: _PinnedBar(height: 46 * scale + 12, child: _tabBar())),
        // 검색창(열렸을 때) 또는 검색어 칩
        if (_searchOpen) SliverPadding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), sliver: SliverToBoxAdapter(
          child: TextField(key: const ValueKey('archive-search'), controller: _search, autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(hintText: _tab == 0 ? '책 제목·저자 검색' : '책·이야기 제목·본문 검색',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _query.isEmpty ? null : IconButton(tooltip: '검색 지우기', icon: const Icon(Icons.clear, size: 18),
                onPressed: () { _search.clear(); setState(() => _query = ''); }),
              filled: true, fillColor: AppColors.surface, isDense: true,
              border: OutlineInputBorder(borderRadius: AppShapes.radiusCard, borderSide: const BorderSide(color: AppColors.line))))))
        else if (_query.isNotEmpty) SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          sliver: SliverToBoxAdapter(child: Align(alignment: Alignment.centerLeft,
            child: InputChip(label: Text('검색: $_query'), onDeleted: () {
              _search.clear(); setState(() => _query = '');
            })))),
        ...(_tab == 0 ? _bookshelf() : _stories()),
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ]));
  }

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: _tabBar
  /// 목적: 책장 / 이야기 탭 전환 줄(위에 붙는 머리).
  Widget _tabBar() => Container(color: AppColors.background, padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
    child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(
      color: const Color(0xFFEDE8DC), borderRadius: BorderRadius.circular(26)),
      child: Row(children: [for (var i = 0; i < 2; i++) Expanded(child: Semantics(
        button: true, selected: _tab == i,
        child: InkWell(key: ValueKey('archive-tab-$i'), onTap: () => setState(() => _tab = i),
          borderRadius: AppShapes.radiusLarge,
          child: AnimatedContainer(duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(color: _tab == i ? AppColors.surface : Colors.transparent,
              borderRadius: AppShapes.radiusLarge),
            child: Text(i == 0 ? '책장' : '이야기 ${widget.reviews.length}', textAlign: TextAlign.center,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: AppColors.ink, fontWeight: _tab == i ? FontWeight.w700 : FontWeight.w400)),
          ))))])));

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
  /// 수정: 2026-12-02 01:19 · 박건준
  /// 함수: _bookshelf
  /// 목적: 책장 탭(바깥 스크롤에 들어갈 조각들). 검색·정렬한 책을 읽는 중과
  ///       완독 월별로 묶어 표지 격자(기본) 또는 나무 책장 책등으로 보여 준다.
  ///       "최근 읽은 순"은 홈 내 책장과 같은 기준(`archiveSortRecentRead`)이다.
  List<Widget> _bookshelf() {
    final found = widget.books.where((b) => _contains('${_text(b.data(), 'title')} ${_text(b.data(), 'author')}', _query));
    final List<_Doc> books;
    if (_sort == 'recent') {
      books = archiveSortRecentRead(found, id: (b) => b.id, data: (b) => b.data(),
        talks: archiveLastTalks(widget.reviews.map((r) => ArchiveDocument(r.id, r.data()))));
    } else {
      books = found.toList()..sort((a, b) {
        if (_sort == 'title') return _text(a.data(), 'title').compareTo(_text(b.data(), 'title'));
        final order = _recent(archiveDate(a.data()['registeredAt']), archiveDate(b.data()['registeredAt']));
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
    }
    final reading = books.where((b) => b.data()['status'] != 'completed').toList();
    final months = <String, List<_Doc>>{};
    for (final book in books.where((b) => b.data()['status'] == 'completed')) {
      months.putIfAbsent(_monthKey(archiveDate(book.data()['completedAt'])), () => []).add(book);
    }
    // 완독 월은 최근 달부터(달 안의 책 순서는 고른 정렬 그대로)
    DateTime? latest(String key) => months[key]!.map((b) => archiveDate(b.data()['completedAt']))
      .whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final keys = months.keys.toList()..sort((a, b) => _recent(latest(a), latest(b)));
    final groups = <(String, List<_Doc>)>[
      ('읽는 중 · ${reading.length}', reading),
      for (final key in keys) ('${key == 'unknown' ? '완독일 미등록' : '${_month(latest(key))}에 다 읽음'} · ${months[key]!.length}', months[key]!),
      if (keys.isEmpty) ('다 읽은 책 · 0', const <_Doc>[]),
    ];
    return [
      // 개수 · 정렬 · 보기 전환
      SliverPadding(padding: const EdgeInsets.fromLTRB(20, 2, 12, 4), sliver: SliverToBoxAdapter(child: Row(children: [
        Expanded(child: Text('책 ${books.length}권 · 이야기 ${widget.reviews.length}장',
          style: const TextStyle(fontSize: 11, height: 1.5, color: AppColors.ink))),
        PopupMenuButton<String>(key: const ValueKey('archive-sort'), initialValue: _sort, onSelected: (v) => setState(() => _sort = v),
          itemBuilder: (_) => const [PopupMenuItem(value: 'recent', child: Text('최근 읽은 순')),
            PopupMenuItem(value: 'registered', child: Text('최근 등록 순')), PopupMenuItem(value: 'title', child: Text('제목 순'))],
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Text('${{'recent': '최근 읽은 순', 'registered': '최근 등록 순', 'title': '제목 순'}[_sort]} ⌄',
              style: const TextStyle(fontSize: 11, color: AppColors.ink)))),
        _viewToggle(),
      ]))),
      if (books.isEmpty && _query.isNotEmpty)
        SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 20), sliver: SliverToBoxAdapter(child: _empty('검색한 책이 없어요.')))
      else if (_covers)
        for (final (label, list) in groups) SliverPadding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          sliver: SliverToBoxAdapter(child: _coverGroup(label, list)))
      else
        SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 0), sliver: SliverToBoxAdapter(child: _woodShelf(groups))),
    ];
  }

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: _viewToggle
  /// 목적: 책장 보기 전환("표지" / "책등"). 고른 값은 기기에 저장한다.
  Widget _viewToggle() => SegmentedButton<bool>(
    key: const ValueKey('archive-view'),
    segments: const [ButtonSegment(value: true, label: Text('표지', style: TextStyle(fontSize: 11))),
      ButtonSegment(value: false, label: Text('책등', style: TextStyle(fontSize: 11)))],
    selected: {_covers}, showSelectedIcon: false,
    onSelectionChanged: (value) => _setView(value.first),
    style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact, selectedBackgroundColor: AppColors.primarySoft,
      side: const BorderSide(color: AppColors.line), tapTargetSize: MaterialTapTargetSize.shrinkWrap));

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: _coverGroup
  /// 목적: 표지 보기의 묶음 하나. 나무색 이름 띠 아래 3열 표지 격자로 모든 책을
  ///       보여 준다("+N" 접기 없음). 표지 아래에 제목 한 줄.
  /// 인자: label — 묶음 이름(읽는 중 · N, ○월에 다 읽음 · N)
  ///       books — 묶음의 책(정렬한 순서)
  Widget _coverGroup(String label, List<_Doc> books) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: const Color(0xFFD6C2A0), borderRadius: AppShapes.radiusSmall,
        border: Border.all(color: const Color(0xFFB7A17C))),
      child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF4F4330)))),
    const SizedBox(height: 10),
    if (books.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 14),
      child: Text('새로운 책을 기다리는 자리', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)))
    else LayoutBuilder(builder: (context, bounds) {
      const gap = 12.0;
      final width = (bounds.maxWidth - gap * 2) / 3;
      return Wrap(spacing: gap, runSpacing: 14, children: [for (final book in books) SizedBox(width: width,
        child: Semantics(label: '${_text(book.data(), 'title')} 책 기록 열기', button: true, child: InkWell(
          key: ValueKey('archive-cover-${book.id}'), onTap: () => widget.onOpenBook(book.id),
          child: ExcludeSemantics(child: Column(children: [
            ArchiveBookCover(title: _text(book.data(), 'title'), url: _text(book.data(), 'cover'), width: width,
              showTitle: true, color: archiveBookColor(bookId: book.id, reviewId: _text(book.data(), 'reviewId'))),
            const SizedBox(height: 5),
            Text(_text(book.data(), 'title'), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: AppColors.ink)),
          ])))))]);
    }),
  ]);

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: _woodShelf
  /// 목적: 책등 보기의 나무 책장(묶음마다 선반 한 칸). 예전 책장과 같은 모양이고
  ///       높이는 내용만큼이다(바깥 스크롤이 움직인다).
  /// 인자: groups — 묶음 이름과 책
  Widget _woodShelf(List<(String, List<_Doc>)> groups) => Align(alignment: Alignment.topCenter, child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 440),
    child: Stack(children: [
      Positioned(top: 0, left: 0, right: 0, child: Align(alignment: Alignment.topCenter,
        child: Image.asset('assets/images/frog_peek.png', width: 96, height: 55,
          fit: BoxFit.contain, excludeFromSemantics: true))),
      Padding(padding: const EdgeInsets.only(top: 46), child: Container(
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
            for (final (label, list) in groups) _shelfRow(label, list),
          ])),
      )),
    ])));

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
  /// 수정: 2026-12-02 01:19 · 박건준
  /// 함수: _stories
  /// 목적: 이야기 탭(바깥 스크롤에 들어갈 조각들). 필터 칩과 책별 이야기 묶음.
  List<Widget> _stories() {
    final groups = _groups.where((group) {
      if (_filter == 'reading' && !group.readingBook) return false;
      if (_filter == 'completed' && !group.completedBook) return false;
      return _contains('${group.title} ${group.author}', _query) || group.stories.any((story) =>
        _contains('${story.text('title')} ${story.text('body')} ${archiveUserWords(story)}', _query));
    }).toList();
    return [
      SliverPadding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 14), sliver: SliverToBoxAdapter(
        child: Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 7, runSpacing: 6, children: [
          _filterChip('전체', 'all'), _filterChip('읽는 중', 'reading'), _filterChip('다 읽음', 'completed'),
        ])))),
      SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 20), sliver: groups.isEmpty
        ? SliverToBoxAdapter(child: _empty(_query.isEmpty && _filter == 'all'
          ? '아직 남긴 이야기가 없어요.\n책에서 떠오른 생각을 개굴이에게 들려주세요.' : '조건에 맞는 이야기가 없어요.'))
        : SliverList.list(children: [for (final group in groups) _storyCard(group)])),
    ];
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

/// 작성: 2026-12-02 01:19 · 박건준
/// 클래스: _PinnedBar
/// 목적: 바깥 스크롤 위에 붙는 탭 줄(`SliverPersistentHeader`)의 높이와 내용.
class _PinnedBar extends SliverPersistentHeaderDelegate {
  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: _PinnedBar
  /// 목적: 위에 붙는 줄을 만든다.
  /// 인자: height — 줄 높이(글자 배율 반영)
  ///       child — 내용
  const _PinnedBar({required this.height, required this.child});
  final double height;
  final Widget child;

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: minExtent
  /// 목적: 줄 높이(늘 같다).
  @override double get minExtent => height;

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: maxExtent
  /// 목적: 줄 높이(늘 같다).
  @override double get maxExtent => height;

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: build
  /// 목적: 내용을 줄 높이에 맞춰 그린다.
  /// 인자: context — 위치
  ///       shrinkOffset — 줄어든 정도(쓰지 않는다)
  ///       overlapsContent — 아래 내용과 겹치는지(쓰지 않는다)
  @override Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
    SizedBox(height: height, child: child);

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 함수: shouldRebuild
  /// 목적: 높이나 내용이 바뀌면 다시 그린다.
  /// 인자: old — 이전 위임
  @override bool shouldRebuild(covariant _PinnedBar old) => old.height != height || old.child != child;
}
