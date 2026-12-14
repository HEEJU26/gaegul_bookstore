import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'archive_book_style.dart';
import 'archive_records.dart';
import 'archive_story_reader.dart';
import 'wood_shelf.dart';
import '../story/book_card_repository.dart';
import '../story/daily_entry_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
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
/// 수정: 2026-12-09 19:16 · 박건준
/// 클래스: ArchiveDashboard
/// 목적: 기록 보관소 탭. 책장 탭(읽는 중·완독 월별 묶음을 나무 책장에
///       표지로)과 이야기 탭(필터, 책별 이야기 묶음)을 그리고, 검색을
///       제공한다. 화면 전체가 바깥 스크롤 하나로 움직이고 탭 줄만 위에 붙는다.
///       홈이 이미 가진 본인 구독 결과를 받으며 `savedQuotes`·`bookNotes` 읽기
///       권한은 필요 없다.
/// 근거: 기획 — 최종기획서 3장 "기록 보관소: 책장 탭, 이야기 탭"
class ArchiveDashboard extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:55 · 박건준
  /// 함수: ArchiveDashboard
  /// 목적: 기록 보관소를 만든다.
  /// 인자: uid — 사용자 id
  ///       books — 서재 책 문서(최근순)
  ///       reviews — 이야기 문서(최근순)
  ///       onOpenBook — 표지를 누르면 책 문서 id로 부른다
  ///       onTalkBook — 읽기 화면에서 "이 책으로 이야기하기"를 고르면 부른다
  ///       initialStories — 이야기 탭으로 열면 true
  ///       focusBookId — 이야기 탭에서 이 책의 묶음을 맨 위에 두고 잠깐
  ///       강조한다(하루 카드 [이야기 저장하기] 뒤, 15d). 없으면 null
  ///       auth — Firebase 로그인. 테스트에서 바꿔 넣을 때만 넘긴다
  ///       bookCards — 책 카드 구독. 테스트에서 바꿔 넣을 때만 넘긴다
  const ArchiveDashboard({super.key, required this.uid, required this.books,
    required this.reviews, required this.onOpenBook, this.onTalkBook,
    this.initialStories = false, this.focusBookId, this.auth, this.bookCards});
  final String uid;
  final String? focusBookId;
  final bool initialStories;
  // 공개 필드라 비공개 별칭(_Doc) 대신 원래 타입을 쓴다
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> books, reviews;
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
/// 수정: 2026-12-14 03:55 · 박건준
/// 클래스: _ArchiveDashboardState
/// 목적: 탭, 정렬·필터, 검색어, 화면 여는 중 여부, 저장한 책 강조를 관리한다.
class _ArchiveDashboardState extends State<ArchiveDashboard> {
  /// 지금 탭(0 책장, 1 이야기)
  late int _tab;

  /// 맞춘 책 묶음을 강조하는 중이면 true(`focusBookId`가 있을 때 1.8초)
  bool _flash = false;

  /// 강조를 끄는 시계
  Timer? _flashTimer;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:55 · 박건준
  /// 함수: initState
  /// 목적: 처음 탭을 정하고, 맞춘 책이 있으면 잠깐 강조한다.
  @override void initState() {
    super.initState();
    _tab = widget.initialStories ? 1 : 0;
    if (widget.focusBookId != null && widget.initialStories) {
      _flash = true;
      _flashTimer = Timer(const Duration(milliseconds: 1800), () { if (mounted) setState(() => _flash = false); });
    }
  }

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
  /// 수정: 2026-12-14 03:55 · 박건준
  /// 함수: dispose
  /// 목적: 검색 입력칸과 강조 시계를 정리한다.
  @override void dispose() { _flashTimer?.cancel(); _search.dispose(); super.dispose(); }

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
  /// 수정: 2026-12-15 08:42 · 박건준
  /// 함수: build
  /// 목적: 제목·검색 버튼, 두 탭 전환(위에 붙음), 검색창, 지금 탭 내용을 바깥
  ///       스크롤(`CustomScrollView`) 하나에 그린다. 안쪽에 따로 스크롤되는
  ///       영역이 없고, 높이에 따라 트리 모양이 바뀌지 않는다.
  ///       12f: 제목은 가운데 작은 글씨, 돋보기는 테두리 없이 그림자(캡처 14).
  ///       15b: 그림자는 흰 원(36)에만 준다. 누르는 자리(48) 전체에 채움 없이
  ///       그림자를 주면 흰 원 둘레가 회색 고리처럼 보였다
  /// 근거: 기획 — 12c 결정 "기록 보관소: 화면 전체가 한 번에 스크롤"
  @override Widget build(BuildContext context) {
    if (_auth.currentUser?.uid != widget.uid) {
      return const Center(child: Text('로그인하면 기록을 볼 수 있어요.'));
    }
    final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1.0, 2.0).toDouble();
    return ColoredBox(color: AppColors.background, child: CustomScrollView(
      key: PageStorageKey('archive-scroll-${widget.uid}'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // 제목과 검색 버튼(스크롤하면 올라간다). 제목 기준선은 다른 탭 앱 바
        // 제목과 같은 높이(피그마 y 82.5, 15h)
        SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), sliver: SliverToBoxAdapter(child: Stack(
          alignment: Alignment.center, children: [
          Semantics(header: true, child: const Text('기록 보관소', style: AppText.appBarTitle)),
          Align(alignment: Alignment.centerRight, child: Stack(alignment: Alignment.center, children: [
            // 흰 원과 그림자(아래 2, 흐림 4, 검정 15%). 버튼은 그 위에 투명하게 둔다
            const SizedBox.square(key: ValueKey('archive-search-circle'), dimension: 30, child: DecoratedBox(
              decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle,
                boxShadow: AppShapes.softShadow))),
            IconButton(onPressed: () => setState(() => _searchOpen = !_searchOpen), tooltip: '기록 검색',
              style: IconButton.styleFrom(foregroundColor: AppColors.ink,
                shape: const CircleBorder(), minimumSize: const Size(36, 36), fixedSize: const Size(36, 36),
                padding: EdgeInsets.zero),
              icon: Icon(_searchOpen ? Icons.close : Icons.search, size: 18)),
          ])),
        ]))),
        // 책장 / 이야기 탭 전환(위에 붙는다)
        // 줄 높이 = 바탕 52(고른 칸 42 + 위아래 5) + 위아래 3. 더 크면 칸이 늘어난다
        SliverPersistentHeader(pinned: true, delegate: _PinnedBar(height: 42 * scale + 16, child: _tabBar())),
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
  /// 수정: 2026-12-15 01:52 · 박건준
  /// 함수: _tabBar
  /// 목적: 책장 / 이야기 탭 전환 줄(위에 붙는 머리). 바탕 345×52 r26
  ///       `#E6E0D0`, 고른 칸 165×42 r21 흰색(피그마 배치값 표 "기록 보관소",
  ///       15g).
  Widget _tabBar() => Container(color: AppColors.background, padding: const EdgeInsets.fromLTRB(28.5, 3, 28.5, 3),
    child: Container(padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 5), decoration: BoxDecoration(
      color: AppColors.sand, borderRadius: BorderRadius.circular(26)),
      child: Row(children: [for (var i = 0; i < 2; i++) Expanded(child: Semantics(
        button: true, selected: _tab == i,
        child: InkWell(key: ValueKey('archive-tab-$i'), onTap: () => setState(() => _tab = i),
          borderRadius: BorderRadius.circular(21),
          child: AnimatedContainer(duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minHeight: 42), alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(color: _tab == i ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(21)),
            child: Text(i == 0 ? '책장' : '이야기 ${widget.reviews.length}', textAlign: TextAlign.center,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500,
                color: _tab == i ? AppColors.black : AppColors.graySegment)),
          ))))])));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:52 · 박건준
  /// 함수: _filterChip
  /// 목적: 이야기 필터 칩을 그린다. 고른 칩은 71×30 `#464646`, 나머지는
  ///       70×29 `#FEFBF7`에 테두리 `#CDCDCD`다(피그마 배치값 표 "기록 보관소 -
  ///       이야기", 15g).
  /// 인자: label — 칩 이름
  ///       value — 필터 값
  Widget _filterChip(String label, String value) {
    final on = _filter == value;
    return Semantics(button: true, selected: on, child: Material(
      color: on ? AppColors.grayNote : AppColors.surface,
      shape: StadiumBorder(side: BorderSide(color: on ? AppColors.grayNote : const Color(0xFFCDCDCD))),
      child: InkWell(customBorder: const StadiumBorder(), onTap: () => setState(() => _filter = value),
        child: Container(constraints: BoxConstraints(minWidth: on ? 71 : 70, minHeight: on ? 30 : 29),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, style: TextStyle(fontSize: 11,
            fontWeight: FontWeight.w500, color: on ? Colors.white : AppColors.black)))))));
  }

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
  /// 수정: 2026-12-15 08:42 · 박건준
  /// 함수: _bookshelf
  /// 목적: 책장 탭(바깥 스크롤에 들어갈 조각들). 검색·정렬한 책을 읽는 중과
  ///       완독 월별로 묶어 나무 책장 칸마다 표지로 보여 준다.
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
      // 개수 · 정렬
      // 개수 글 시작 x 49, 정렬 ⌄ 오른쪽 끝 x 360(피그마 "기록 보관소 - 책장", 15h)
      SliverPadding(padding: const EdgeInsets.fromLTRB(49, 2, 36, 4), sliver: SliverToBoxAdapter(child: Row(children: [
        Expanded(child: Text('책 ${books.length}권 · 이야기 ${widget.reviews.length}장',
          style: const TextStyle(fontSize: 10, height: 1.5, fontWeight: FontWeight.w500, color: AppColors.black))),
        PopupMenuButton<String>(key: const ValueKey('archive-sort'), initialValue: _sort, onSelected: (v) => setState(() => _sort = v),
          itemBuilder: (_) => const [PopupMenuItem(value: 'recent', child: Text('최근 읽은 순')),
            PopupMenuItem(value: 'registered', child: Text('최근 등록 순')), PopupMenuItem(value: 'title', child: Text('제목 순'))],
          // ⌄ 글자는 글꼴에 없어 아이콘으로 그린다
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text({'recent': '최근 읽은 순', 'registered': '최근 등록 순', 'title': '제목 순'}[_sort]!,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: AppColors.black)),
              const SizedBox(width: 8),
              const Icon(Icons.keyboard_arrow_down, size: 16, color: AppColors.black),
            ]))),
      ]))),
      if (books.isEmpty && _query.isNotEmpty)
        SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 20), sliver: SliverToBoxAdapter(child: _empty('검색한 책이 없어요.')))
      else
        SliverPadding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 0), sliver: SliverToBoxAdapter(child: _woodShelf(groups))),
    ];
  }

  /// 작성: 2026-12-02 01:19 · 박건준
  /// 수정: 2026-12-08 23:45 · 박건준
  /// 함수: _woodShelf
  /// 목적: 나무 책장(묶음마다 선반 한 칸). 틀은 홈 빈 책장과 같이 쓰는
  ///       `WoodShelf`이고 높이는 내용만큼이다(바깥 스크롤이 움직인다).
  /// 인자: groups — 묶음 이름과 책
  Widget _woodShelf(List<(String, List<_Doc>)> groups) => Align(alignment: Alignment.topCenter, child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 440),
    child: WoodShelf(child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (final (label, list) in groups) _shelfRow(label, list),
    ]))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-08 23:45 · 박건준
  /// 함수: _shelfRow
  /// 목적: 선반 한 칸(이름표와 표지). 책을 책등 대신 표지로 세우고, 한 줄에 다
  ///       들어가지 않으면 같은 칸 안에서 다음 줄로 넘긴다("+N" 없이 모두
  ///       보인다). 줄 사이에는 얇은 선반 띠를 깐다.
  /// 인자: label — 선반 이름표
  ///       books — 꽂을 책(정렬한 순서)
  /// 식: 한 줄 권수 = ⌊(칸 너비 + 8) / (56 + 8)⌋(최소 1),
  ///     표지 너비 = min(64, (칸 너비 − 8 × (권수 − 1)) / 권수). 높이는 너비의
  ///     1.43배(`ArchiveBookCover`)
  /// 근거: 기획 — 12d "표지 너비 56~64, 비율 약 1:1.45, 한 줄에 들어가지 않으면
  ///       같은 칸 안에서 다음 줄로"
  Widget _shelfRow(String label, List<_Doc> books) => LayoutBuilder(builder: (context, bounds) {
    const gap = 8.0;
    final inner = bounds.maxWidth - 20;
    final perRow = math.max(1, ((inner + gap) / (56 + gap)).floor());
    final width = math.min(64.0, (inner - gap * (perRow - 1)) / perRow);
    final rows = [for (var i = 0; i < books.length; i += perRow) books.sublist(i, math.min(i + perRow, books.length))];
    return Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WoodShelf.rail, width: 7))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: AppColors.background, borderRadius: AppShapes.radiusSmall),
          child: Text(label, style: const TextStyle(fontSize: 10, height: 1.25, color: AppColors.primary))),
        const SizedBox(height: 7),
        if (books.isEmpty) SizedBox(height: width * 1.43, child: const Center(child: Text('새로운 책을 기다리는 자리',
          style: TextStyle(fontSize: 11, color: Color(0xFFF5EBD6)))))
        else for (var r = 0; r < rows.length; r++) Container(width: double.infinity,
          margin: EdgeInsets.only(bottom: r == rows.length - 1 ? 0 : 10),
          // 마지막 줄은 칸 아래 선반 띠에, 나머지 줄은 얇은 띠에 올린다
          decoration: r == rows.length - 1 ? null
            : const BoxDecoration(border: Border(bottom: BorderSide(color: WoodShelf.rail, width: 4))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var k = 0; k < rows[r].length; k++) ...[
              if (k > 0) const SizedBox(width: gap),
              _shelfCover(rows[r][k], width),
            ],
          ])),
      ]));
  });

  /// 작성: 2026-12-02 08:49 · 박건준
  /// 함수: _shelfCover
  /// 목적: 선반에 세운 표지 하나. 표지가 없으면 책등 색 대체 표지에 제목을 쓴다.
  ///       누르면 책 상세를 연다.
  /// 인자: book — 서재 책 문서
  ///       width — 표지 너비
  Widget _shelfCover(_Doc book, double width) => Semantics(label: '${_text(book.data(), 'title')} 책 기록 열기',
    button: true, child: InkWell(key: ValueKey('archive-cover-${book.id}'),
      // → 로직 이동: HubBookDetail()
      onTap: () => widget.onOpenBook(book.id),
      child: ExcludeSemantics(child: DecoratedBox(
        decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(1, 2))]),
        child: ArchiveBookCover(title: _text(book.data(), 'title'), url: _text(book.data(), 'cover'), width: width,
          showTitle: true, color: archiveBookColor(bookId: book.id, reviewId: _text(book.data(), 'reviewId')))))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:52 · 박건준
  /// 함수: _stories
  /// 목적: 이야기 탭(바깥 스크롤에 들어갈 조각들). 필터 칩과 책별 이야기 묶음.
  ///       맞춘 책(`focusBookId`)이 있으면 그 묶음을 맨 위에 둔다.
  List<Widget> _stories() {
    final groups = _groups.where((group) {
      if (_filter == 'reading' && !group.readingBook) return false;
      if (_filter == 'completed' && !group.completedBook) return false;
      return _contains('${group.title} ${group.author}', _query) || group.stories.any((story) =>
        _contains('${story.text('title')} ${story.text('body')} ${archiveUserWords(story)}', _query));
    }).toList();
    final focus = groups.indexWhere(_focused);
    if (focus > 0) groups.insert(0, groups.removeAt(focus));
    return [
      SliverPadding(padding: const EdgeInsets.fromLTRB(36, 16, 20, 28), sliver: SliverToBoxAdapter(
        child: Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 6.5, runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center, children: [
          _filterChip('전체', 'all'), _filterChip('읽는 중', 'reading'), _filterChip('다 읽음', 'completed'),
        ])))),
      SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 23.5), sliver: groups.isEmpty
        ? SliverToBoxAdapter(child: _empty(_query.isEmpty && _filter == 'all'
          ? '아직 남긴 이야기가 없어요.\n책에서 떠오른 생각을 개굴이에게 들려주세요.' : '조건에 맞는 이야기가 없어요.'))
        : SliverList.list(children: [for (final group in groups) _storyCard(group)])),
    ];
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:26 · 박건준
  /// 함수: _storyCard
  /// 목적: 책별 이야기 묶음 카드(표지, 제목, 상태, 대표 이야기 제목·미리보기,
  ///       장 수). 누르면 읽기 화면을 연다. 책 카드 구독으로 다 읽은 이야기 표시를 정한다
  ///       (`_storyCardBody`).
  /// 인자: group — 이야기 묶음
  Widget _storyCard(ArchiveStoryGroup group) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _bookCards,
    builder: (context, cards) => _storyCardBody(group, hasBookCard: group.book != null &&
        (cards.data?.docs ?? const []).any((c) => c.data()['bookId'] == group.book!.id && c.data()['status'] == 'ready')));

  /// 작성: 2026-12-14 03:55 · 박건준
  /// 함수: _focused
  /// 목적: 맞춘 책(`focusBookId`)의 이야기 묶음인지 알려 준다.
  /// 인자: group — 이야기 묶음
  bool _focused(ArchiveStoryGroup group) =>
    widget.focusBookId != null && group.book?.id == widget.focusBookId;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-15 08:42 · 박건준
  /// 함수: _storyCardBody
  /// 목적: 책별 이야기 묶음 카드 하나를 그린다. 다 읽은 이야기(책 카드)가
  ///       있으면 "다 읽은 이야기" 표시를 붙인다. 방금 저장한 책이면 잠깐
  ///       주색 테두리로 강조한다(Material이 테두리 바뀜을 부드럽게 넘긴다).
  ///       카드 355×176 r14.5 `#FEFBF7`·테두리 `#CFCFCF`, 표지 50×75 r3
  ///       그림자 0·2·4·20%, 상태 칩 54×19, "이야기 N장" 76×23 r11.5
  ///       `#E6E0D0`(피그마 배치값 표 "기록 보관소 - 이야기", 15g).
  /// 인자: group — 책별 이야기 묶음
  ///       hasBookCard — 이 책의 책 카드가 있으면 true
  Widget _storyCardBody(ArchiveStoryGroup group, {required bool hasBookCard}) {
    final story = group.representative;
    final complete = group.completedBook;
    final color = archiveBookColor(bookId: group.book?.id ?? group.key, reviewId: group.colorSeed);
    final status = complete ? '다 읽음' : group.readingBook ? '읽는 중' : '남겨 둔 기록';
    final flash = _flash && _focused(group);
    // 뒤에 겹친 종이는 15h에 뺐다(피그마에 없음)
    return Padding(padding: const EdgeInsets.only(bottom: 16, top: 5), child: Material(key: ValueKey('archive-story-card-${group.key}'),
        color: complete ? const Color(0xFFFFFCED) : AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: AppShapes.tileRadius,
          side: flash ? const BorderSide(color: AppColors.primary, width: 2)
            : BorderSide(color: complete ? const Color(0xFFE2D79E) : const Color(0xFFCFCFCF))),
        // 높이는 최소 176(피그마), 제목 기준선은 카드 위 33
        child: InkWell(onTap: () => _openGroup(group), child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 176), child: Padding(
          padding: const EdgeInsets.fromLTRB(21.5, 18.5, 16, 14.5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ArchiveBookCover(title: group.title, url: group.cover, width: 50, aspect: 1.5, color: color,
              shadow: AppShapes.chipShadow),
            const SizedBox(width: 18),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 1),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(group.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w500, color: AppColors.black)),
              const SizedBox(height: 2),
              Wrap(spacing: 7, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(complete ? '대표 이야기' : '최근 이야기', style: const TextStyle(fontSize: 11, color: AppColors.grayAuthor)),
                Container(constraints: const BoxConstraints(minWidth: 54, minHeight: 19),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: complete ? const Color(0xFFF1E7BB) : AppColors.resultCard,
                    borderRadius: BorderRadius.circular(9.5)),
                  child: Center(widthFactor: 1, heightFactor: 1,
                    child: Text(status, style: const TextStyle(fontSize: 9, color: AppColors.black)))),
                if (hasBookCard) Container(key: ValueKey('archive-book-card-${group.book!.id}'),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                  child: const Text('다 읽은 이야기', style: TextStyle(fontSize: 9, color: Colors.white))),
              ]),
              const SizedBox(height: 14),
              Text(archiveStoryTitle(story), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, height: 1.35, color: AppColors.black)),
              const SizedBox(height: 2),
              Text(archivePreview(story), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, height: 1.5, color: AppColors.grayAuthor)),
              const SizedBox(height: 14),
              Container(constraints: const BoxConstraints(minWidth: 76, minHeight: 23),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(11.5)),
                child: Center(widthFactor: 1, heightFactor: 1, child: Text('이야기 ${group.stories.length}장 ›',
                  style: const TextStyle(fontSize: 9, color: AppColors.black)))),
            ]))),
          ]))))));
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
