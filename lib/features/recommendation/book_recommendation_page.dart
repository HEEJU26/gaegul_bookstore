import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/widgets/book_cover.dart';
import 'book_reference_picker.dart';
import '../library/kakao_book_api.dart';
import '../../core/data/reading_history.dart';
import '../conversation/reading_service.dart';
import 'reference_recommendation_data.dart';
import 'reference_recommendation_service.dart';
import '../library/shelf_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 변수: _muted
/// 목적: 취향 저격 화면 색.
const _muted = Color(0xFF98958C); // 보조 글자

/// 작성: 기존 개발팀
/// 클래스: BookRecommendationPage
/// 목적: 취향 저격(도서 추천) 화면. 맨 위 대표 추천 한 권, 기준 책 고르기
///       (최근 3권·한 권·다른 책), 추천 방식 탭(같은 작가·비슷한 장르), 추천
///       목록을 보여 주고 책을 서재에 등록하게 한다.
class BookRecommendationPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: BookRecommendationPage
  /// 목적: 추천 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       history — 독서 기록(읽은 책을 추천에서 뺀다)
  const BookRecommendationPage({super.key, required this.uid, required this.history});
  final String uid;
  final ReadingHistory history;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 추천 상태를 가진 `_BookRecommendationPageState`를 만든다.
  @override State<BookRecommendationPage> createState() => _BookRecommendationPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _BookRecommendationPageState
/// 목적: 서재, 기준 책, 추천 방식, 결과 기억, 등록 진행을 관리한다. 로그인이
///       바뀌면 모두 비운다.
class _BookRecommendationPageState extends State<BookRecommendationPage> {
  /// 추천 서비스
  final _service = ReferenceRecommendationService();

  /// 화면 스크롤
  final _scroll = ScrollController(keepScrollOffset: false);

  /// 책 등록 저장소
  final _repository = ShelfRepository();

  /// 방식·기준 책·분야별 추천 결과 기억
  final _cache = <String, ReferenceRecommendations>{};

  /// 사용자가 고른 기준 책 분야(책 문서 id별)
  final _categoryOverrides = <String, ReferenceGenre>{};

  /// 이 화면에서 등록한 책
  final _added = <ShelfBook>[];

  /// 등록 중인 책 문서 id
  final _saving = <String>{};

  /// 책 문서 id별 진행 중인 등록(같은 책을 두 번 등록하지 않게)
  final _registrations = <String, Future<void>>{};

  /// 로그인 상태 구독
  late final StreamSubscription<User?> _auth;

  /// 읽은 서재. 읽기 전이면 null
  ReferenceRecommendationShelf? _shelf;

  /// 지금 보이는 추천 결과
  ReferenceRecommendations? _result;

  /// `_selected`: 고른 기준 책 한 권. `_other`: "다른 책"으로 고른 책
  ShelfBook? _selected, _other;

  /// 추천 방식
  ReferenceRecommendationKind _kind = ReferenceRecommendationKind.sameAuthor;

  /// `_recentMode`: 최근 3권 기준. `_otherSelected`: 다른 책 기준.
  /// `_loadingShelf`·`_loading`: 서재·추천을 읽는 중
  bool _recentMode = true, _otherSelected = false, _loadingShelf = true, _loading = false;

  /// 추천 목록을 모두 펼쳤으면 true
  bool _showAllBooks = false;

  /// `_request`·`_shelfRequest`: 요청마다 늘려 지난 응답을 버린다.
  /// `_variation`: 새로고침할 때마다 늘려 결과 순서를 돌린다
  int _request = 0, _shelfRequest = 0, _variation = 0;

  /// 오류 문구
  String? _error;

  /// 작성: 기존 개발팀
  /// 함수: _owner
  /// 목적: 로그인 계정이 이 사용자인지 알려 준다.
  bool get _owner => FirebaseAuth.instance.currentUser?.uid == widget.uid;

  /// 작성: 기존 개발팀
  /// 함수: _recent
  /// 목적: 최근에 다 읽은 책 3권.
  List<ShelfBook> get _recent => _shelf?.recent ?? [];

  /// 작성: 기존 개발팀
  /// 함수: _references
  /// 목적: 지금 기준 책 목록(최근 3권 또는 고른 한 권).
  List<ShelfBook> get _references => _recentMode ? _recent : _selected == null ? [] : [_selected!];

  /// 작성: 기존 개발팀
  /// 함수: _registered
  /// 목적: 이 화면에서 등록했거나 서재에 있는 책인지 알려 준다.
  /// 인자: book — 책
  bool _registered(ShelfBook book) => _added.any((item) => sameReferenceBook(item, book)) ||
    (_shelf?.allBooks.any((item) => sameReferenceBook(item, book)) ?? false);

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 로그인 상태를 구독하고(바뀌면 모두 비움) 서재를 읽기 시작한다.
  @override void initState() {
    super.initState();
    _auth = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted || user?.uid == widget.uid) return;
      _request++; _shelfRequest++; _cache.clear(); _added.clear();
      setState(() { _shelf = null; _result = null; _selected = null; _other = null;
        _loading = false; _loadingShelf = false; _error = '다시 로그인한 후 추천을 열어 주세요.'; });
    });
    _loadShelf();
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 진행 중인 요청을 버리고 구독·서비스·스크롤을 정리한다.
  @override void dispose() {
    _request++; _shelfRequest++; _auth.cancel(); _service.close(); _scroll.dispose(); super.dispose();
  }

  /// 작성: 기존 개발팀
  /// 함수: _loadShelf
  /// 목적: 서재를 읽고 이어서 추천을 불러온다.
  /// 인자: refresh — 새로고침이면 true(결과 순서를 돌린다)
  Future<void> _loadShelf({bool refresh = false}) async {
    final request = ++_shelfRequest;
    _request++;
    setState(() { _loadingShelf = true; _loading = false; _error = null; _result = null; });
    try {
      // → 로직 이동: ReferenceRecommendationService.loadShelf()
      final shelf = await _service.loadShelf(widget.uid);
      if (!mounted || request != _shelfRequest || !_owner) return;
      setState(() { _shelf = shelf; _loadingShelf = false; if (refresh) _variation++; });
      _cache.clear();
      await _loadRecommendations();
    } on ReferenceRequestCancelled { return; }
    catch (error) {
      if (mounted && request == _shelfRequest) {
        setState(() {
        _loadingShelf = false; _shelf = null;
        _error = '책장을 불러오지 못했어요. 연결을 확인하고 다시 불러와 주세요.';
      });
      }
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _loadRecommendations
  /// 목적: 지금 기준 책·방식으로 추천을 불러온다. 같은 조건이면 기억한 결과를
  ///       쓴다. 받는 사이 등록한 책은 결과에서 뺀다.
  Future<void> _loadRecommendations() async {
    final request = ++_request;
    _showAllBooks = false;
    if (!_owner || _shelf == null) return;
    final references = [..._references];
    if (references.isEmpty) { setState(() { _result = null; _loading = false; _error = null; }); return; }
    final key = '${_kind.name}/$_variation/${references.map((book) => '${book.documentId}:${_categoryOverrides[book.documentId]?.name}').join('|')}';
    final cached = _cache[key];
    if (cached != null) { setState(() { _result = cached; _loading = false; _error = null; }); return; }
    setState(() { _loading = true; _error = null; _result = null; });
    try {
      // → 로직 이동: ReferenceRecommendationService.recommend()
      final result = await _service.recommend(uid: widget.uid, references: references, kind: _kind,
        history: widget.history, owned: [..._shelf!.allBooks, ..._added],
        categoryOverrides: Map.of(_categoryOverrides), variation: _variation,
        isCurrent: () => mounted && request == _request);
      if (!mounted || request != _request || !_owner) return;
      // 요청을 기다리는 사이 등록한 책이 있을 수 있다
      final current = ReferenceRecommendations(
        books: result.books.where((item) => !_registered(item.book)).toList(),
        unclassified: result.unclassified, warning: result.warning);
      _cache[key] = current;
      setState(() { _result = current; _loading = false; });
    } on ReferenceRequestCancelled { return; }
    catch (_) {
      if (mounted && request == _request) {
        setState(() {
        _error = '추천을 불러오지 못했어요. 잠시 후 다시 눌러 주세요.'; _loading = false;
      });
      }
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _choose
  /// 목적: 기준 책을 바꾸고 추천을 다시 불러온다.
  /// 인자: book — 기준 책. null이면 최근 3권
  ///       fromOther — "다른 책" 칸에서 골랐으면 true
  void _choose(ShelfBook? book, {bool fromOther = false}) {
    setState(() { _recentMode = book == null; _selected = book; _otherSelected = fromOther; });
    _loadRecommendations();
  }

  /// 작성: 기존 개발팀
  /// 함수: _chooseOther
  /// 목적: 기준 책 고르기 창을 띄우고 고른 책으로 추천을 다시 불러온다.
  Future<void> _chooseOther() async {
    if (_shelf == null || !_owner) return;
    // → 로직 이동: showRecommendationReferencePicker()
    final book = await showRecommendationReferencePicker(context, uid: widget.uid,
      shelf: _shelf!.entries, selected: _recentMode ? null : _selected);
    if (book == null || !mounted || !_owner) return;
    setState(() { _other = book; _selected = book; _recentMode = false; _otherSelected = true; });
    await _loadRecommendations();
  }

  /// 작성: 기존 개발팀
  /// 함수: _register
  /// 목적: 책 등록을 시작한다. 같은 책 등록이 진행 중이면 그 작업을 돌려준다.
  /// 인자: book — 등록할 책
  Future<void> _register(ShelfBook book) {
    final pending = _registrations[book.documentId];
    if (pending != null) return pending;
    Future<void> run() async {
      try { await _registerNew(book); }
      finally { _registrations.remove(book.documentId); }
    }
    final operation = run();
    _registrations[book.documentId] = operation;
    return operation;
  }

  /// 작성: 기존 개발팀
  /// 함수: _registerNew
  /// 목적: 책을 서재에 등록하고 결과를 안내한다. 이미 있는 책이면 아무것도 하지
  ///       않는다.
  /// 인자: book — 등록할 책
  Future<void> _registerNew(ShelfBook book) async {
    if (!_owner) throw StateError('다시 로그인한 후 책을 등록해 주세요.');
    if (_registered(book)) return;
    setState(() => _saving.add(book.documentId));
    try {
      // → 로직 이동: ShelfRepository.register()
      final created = await _repository.register(widget.uid, book);
      if (!_owner) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
      if (!mounted) return;
      setState(() => _added.add(book));
      _cache.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(created
        ? '책장에 등록했어. 홈에서 만나 보자!' : '이미 책장에 있는 책이야.')));
    } finally {
      if (mounted) setState(() => _saving.remove(book.documentId));
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _registerFeatured
  /// 목적: 대표 추천 책을 등록하고, 실패하면 안내를 띄운다.
  /// 인자: book — 등록할 책
  Future<void> _registerFeatured(ShelfBook book) async {
    try { await _register(book); }
    catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ReadingApi.error(error)))); }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _openBook
  /// 목적: 추천 책 자세히 보기 아래 창을 띄운다.
  /// 인자: item — 추천 책
  Future<void> _openBook(ReferenceRecommendedBook item) async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true,
      backgroundColor: AppColors.background, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      // → 로직 이동: _RecommendationBookSheet()
      builder: (_) => _RecommendationBookSheet(item: item, initiallyAdded: _registered(item.book),
        onRegister: () => _register(item.book)));
  }

  /// 작성: 기존 개발팀
  /// 함수: _featuredTags
  /// 목적: 대표 추천 책의 해시태그 최대 3개를 고른다(제목·소개의 정해 둔 낱말 →
  ///       분야 → 추천 방식).
  /// 인자: item — 추천 책
  List<String> _featuredTags(ReferenceRecommendedBook item) {
    final text = '${item.book.title} ${item.book.contents}';
    const words = ['희망', '일상', '성장', '가족', '우정', '사랑', '모험', '위로', '용기', '자연', '여행', '마음'];
    final tags = words.where(text.contains).take(3).toList();
    if (tags.length < 3 && item.genre != null) tags.add(item.genre!.label);
    if (tags.length < 3) tags.add(item.kind.label);
    return tags.toSet().take(3).toList();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _featured
  /// 목적: 맨 위 대표 추천(첫 번째 책)을 개굴이 말풍선과 함께 그린다. 책이
  ///       없으면 상황별 안내를 그린다.
  Widget _featured() {
    final items = _result?.books ?? <ReferenceRecommendedBook>[];
    final item = items.isEmpty ? null : items.first;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return Column(children: [
      // 불러오는 중에도 이 자리를 남겨 둔다. 개굴이 그림은 잘린 카드 위가 아니라
      // 스크롤 범위 안에 그린다.
      SizedBox(height: 65 * math.max(1.0, scale), child: Stack(clipBehavior: Clip.none, children: [
        Positioned(left: 28, bottom: -1, child: Image.asset('assets/images/frog_peek.png',
          width: 91, height: 52, alignment: Alignment.bottomCenter, fit: BoxFit.contain,
          errorBuilder: (_, _, _) => ClipRect(child: Align(alignment: Alignment.topCenter, heightFactor: .55,
            child: Image.asset('assets/images/frog_reading.png', width: 78, fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(Icons.auto_stories_outlined, size: 46, color: AppColors.primary)))))),
        Positioned(left: 132, top: 0, right: 52, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: const Color(0xFFCFC8BA)),
            borderRadius: BorderRadius.circular(11)),
          child: Text(_references.isEmpty ? '어떤 책으로\n다음 이야기를 만나볼까?' : '지금까지 읽은 책을 기준으로\n이런 책은 어떨까?',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5, height: 1.35, color: AppColors.inkDeep)))),
      ])),
      // 대표 추천 카드: 표지, 제목·등록 버튼, 저자, 소개, 해시태그
      Container(width: double.infinity, constraints: const BoxConstraints(minHeight: 142),
        padding: const EdgeInsets.fromLTRB(17, 17, 13, 17),
        decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: const Color(0xFFCDC6BA)),
          borderRadius: BorderRadius.circular(15),
          boxShadow: const [BoxShadow(color: Color(0x1C000000), blurRadius: 4, offset: Offset(0, 3))]),
        child: item == null ? Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 22),
          child: Text(_loading || _loadingShelf ? '너와 이어질 다음 책을 고르고 있어…'
            : _references.isEmpty ? '아직 읽은 책이 없어도 괜찮아.\n아래에서 기준 책을 골라줘.'
            : '아래에서 다른 기준으로도 찾아볼까?', textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, height: 1.65, color: AppColors.primary))))
          : Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            InkWell(onTap: () => _openBook(item), child: _CoverArt(book: item.book, width: 62, height: 94)),
            const SizedBox(width: 22),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Padding(padding: const EdgeInsets.only(top: 5), child: InkWell(onTap: () => _openBook(item),
                  child: Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.35, color: AppColors.inkDeep))))),
                const SizedBox(width: 6),
                Semantics(button: true, label: '${item.book.title} 책 등록하기',
                  child: InkWell(onTap: _registered(item.book) || _saving.contains(item.book.documentId)
                    ? null : () => _registerFeatured(item.book), borderRadius: BorderRadius.circular(10),
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Container(
                      constraints: const BoxConstraints(minWidth: 76, minHeight: 25),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(9),
                        boxShadow: const [BoxShadow(color: Color(0x19000000), blurRadius: 3, offset: Offset(0, 2))]),
                      child: Text(_registered(item.book) ? '등록 완료' : _saving.contains(item.book.documentId) ? '등록 중…' : '책 등록하기',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 8.5, color: Colors.white))))),
                ),
              ]),
              const SizedBox(height: 3),
              Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: Color(0xFF79766D))),
              const SizedBox(height: 7),
              Text(item.book.contents.isNotEmpty ? item.book.contents : item.reason,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, height: 1.35, color: AppColors.inkDeep)),
              const SizedBox(height: 8),
              Wrap(spacing: 5, runSpacing: 4, children: _featuredTags(item).map(_tag).toList()),
            ])),
          ])),
    ]);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _tag
  /// 목적: 해시태그 칩 하나를 그린다.
  /// 인자: label — 태그 글
  Widget _tag(String label) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: const Color(0xFFECEFDF), borderRadius: BorderRadius.circular(20)),
    child: Text('#$label', style: const TextStyle(fontSize: 8.5, color: AppColors.primary)));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _referenceTile
  /// 목적: 기준 책 칸 하나(표지·이름, 고른 표시)를 그린다.
  /// 인자: label — 칸 이름
  ///       cover — 칸 그림
  ///       selected — 고른 칸이면 true
  ///       onTap — 누르면 할 일
  ///       width — 칸 너비
  ///       other — "다른 책" 칸이면 true(책 바꾸기 버튼을 둔다)
  Widget _referenceTile({required String label, required Widget cover, required bool selected,
    required VoidCallback onTap, required double width, bool other = false}) => SizedBox(width: width,
      child: Semantics(button: true, selected: selected, label: '$label 기준으로 추천받기',
        child: Tooltip(message: label, child: InkWell(onTap: _loadingShelf || !_owner ? null : onTap,
          borderRadius: BorderRadius.circular(6), child: Column(children: [
            Container(width: width, height: 78, padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(4),
                border: Border.all(color: selected ? const Color(0xFF80905C) : Colors.transparent, width: 1.5)),
              child: Stack(fit: StackFit.expand, children: [cover,
                if (selected) const Positioned(top: -1, right: -1, child: Icon(Icons.check_circle, color: Color(0xFF80905C), size: 12)),
              ])),
            const SizedBox(height: 5),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, height: 1.3, color: selected ? AppColors.inkDeep : _muted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal)),
            if (other && _other != null) TextButton(onPressed: _loadingShelf || !_owner ? null : _chooseOther,
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 24),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: const Text('책 바꾸기', style: TextStyle(fontSize: 8, color: _muted))),
          ])))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _referencesRow
  /// 목적: 기준 책 줄(최근 N권, 그 책들 하나씩, 다른 책)을 그린다.
  Widget _referencesRow() => LayoutBuilder(builder: (context, constraints) {
    final width = math.min(54.0, (constraints.maxWidth - 40) / 5);
    final recent = _recent;
    final custom = _other;
    final tiles = <Widget>[
      if (recent.isNotEmpty) ...[
        _referenceTile(label: '최근 ${recent.length}권', width: width, selected: _recentMode,
          onTap: () => _choose(null), cover: Container(decoration: BoxDecoration(
            color: AppColors.lineGreen, borderRadius: BorderRadius.circular(2),
            border: const Border(left: BorderSide(color: Color(0xFFC6C9BA), width: 2))))),
        for (final book in recent) _referenceTile(label: book.title,
          cover: _CoverArt(book: book, width: width - 8, height: 70, shadow: false, contain: true), width: width,
          selected: !_recentMode && !_otherSelected && _selected != null && sameReferenceBook(_selected!, book), onTap: () => _choose(book)),
      ],
      _referenceTile(label: custom?.title ?? '다른 책', width: width, other: true,
        selected: !_recentMode && _otherSelected && custom != null && _selected != null && sameReferenceBook(_selected!, custom),
        onTap: custom == null ? _chooseOther : () => _choose(custom, fromOther: true),
        cover: custom == null ? CustomPaint(painter: _DashedBookOutline(),
          child: const Center(child: Icon(Icons.add, color: AppColors.inkDeep, size: 21)))
          : _CoverArt(book: custom, width: width - 8, height: 70, shadow: false, contain: true)),
    ];
    return Padding(padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
      child: Row(mainAxisAlignment: tiles.length == 5 ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0 && tiles.length < 5) const SizedBox(width: 18), tiles[i],
        ]]));
  });

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _tabs
  /// 목적: 추천 방식 탭(같은 작가·비슷한 장르)을 그린다.
  Widget _tabs() => Container(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.lineGreen))),
    child: SingleChildScrollView(scrollDirection: Axis.horizontal,
      child: Row(children: [for (final kind in ReferenceRecommendationKind.values) Padding(
      padding: const EdgeInsets.only(right: 8), child: Semantics(selected: _kind == kind, button: true,
        child: InkWell(onTap: _loadingShelf ? null : () {
          if (_kind == kind) return; setState(() => _kind = kind); _loadRecommendations();
        }, child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _kind == kind ? const Color(0xFF8E9F70) : Colors.transparent, width: 1.5))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(kind.label, style: TextStyle(fontSize: 10.5, color: _kind == kind ? AppColors.inkDeep : _muted,
              fontWeight: _kind == kind ? FontWeight.w700 : FontWeight.normal)),
          ])))))])));

  /// 작성: 기존 개발팀
  /// 함수: _categoryCaption
  /// 목적: 추천 방식별 안내 문구.
  String get _categoryCaption => switch (_kind) {
    ReferenceRecommendationKind.sameAuthor => '기준 책 작가의 다른 작품들도 함께 읽어보세요.',
    ReferenceRecommendationKind.similarGenre => '비슷한 분야에서 이어질 다음 이야기를 골라봤어요.',
  };

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _showRecommendationNotice
  /// 목적: 일부 추천 실패 안내를 창으로 보여 준다.
  Future<void> _showRecommendationNotice() async {
    final message = _result?.warning;
    if (message == null) return;
    await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.background, title: const Text('추천 안내', style: TextStyle(fontSize: 16)),
      content: Text(message, style: const TextStyle(fontSize: 13, height: 1.6)),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('확인'))]));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _grid
  /// 목적: 추천 책 격자(좁으면 2열, 아니면 3열)를 그린다. 누르면 자세히 보기.
  /// 인자: items — 추천 책
  Widget _grid(List<ReferenceRecommendedBook> items) => LayoutBuilder(builder: (context, constraints) {
    final columns = constraints.maxWidth < 260 ? 2 : 3;
    final width = (constraints.maxWidth - (columns - 1) * 24) / columns;
    final coverWidth = math.min(82.0, width);
    final coverHeight = coverWidth * 1.48;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero,
      itemCount: items.length, gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns, crossAxisSpacing: 24, mainAxisSpacing: 24,
        mainAxisExtent: coverHeight + 85 * scale),
      itemBuilder: (_, index) {
        final item = items[index];
        return Semantics(button: true, label: '${item.book.title}, ${item.book.author}, 추천 이유 보기',
          child: InkWell(onTap: () => _openBook(item), borderRadius: BorderRadius.circular(5),
            child: Align(alignment: Alignment.topCenter, child: SizedBox(width: coverWidth,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _CoverArt(book: item.book, width: coverWidth, height: coverHeight),
                const SizedBox(height: 14),
                Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.inkDeep)),
                const SizedBox(height: 7),
                Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9, height: 1.3, color: Color(0xFF777368))),
                if (_registered(item.book)) const Padding(padding: EdgeInsets.only(top: 5),
                  child: Text('✓ 등록 완료', style: TextStyle(fontSize: 9, color: AppColors.primary))),
              ])))));
      });
  });

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _categoryFallback
  /// 목적: 분야를 추정하지 못한 기준 책의 분야를 고르게 하는 카드를 그린다.
  ///       고르면 추천을 다시 불러온다.
  /// 인자: book — 기준 책
  Widget _categoryFallback(ShelfBook book) => Padding(padding: const EdgeInsets.only(bottom: 12),
    child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(
      color: const Color(0xFFEFEDDF), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('「${book.title}」은 어떤 분야의 책이야?', style: const TextStyle(fontSize: 12, color: AppColors.inkDeep, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4), const Text('소개만으로 분야를 확인하기 어려워. 골라주면 추천을 이어갈게.',
          style: TextStyle(fontSize: 11, color: _muted, height: 1.5)),
        DropdownButton<ReferenceGenre>(isExpanded: true, hint: const Text('책 분야 선택', style: TextStyle(fontSize: 12)),
          value: _categoryOverrides[book.documentId],
          items: ReferenceGenre.values.map((genre) => DropdownMenuItem(value: genre, child: Text(genre.label))).toList(),
          onChanged: (genre) { if (genre == null) return;
            setState(() => _categoryOverrides[book.documentId] = genre); _cache.clear(); _loadRecommendations(); }),
      ])));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 대표 추천, 이름·새로고침, 기준 책 줄, 방식 탭, 안내, 진행·오류,
  ///       추천 목록, 더 보기, 빈 안내, 카카오 출처를 세로로 그린다(최대 너비
  ///       480).
  @override Widget build(BuildContext context) {
    final nickname = _shelf?.nickname ?? '';
    final authName = FirebaseAuth.instance.currentUser?.displayName?.trim() ?? '';
    final name = nickname.isNotEmpty ? nickname : authName.isNotEmpty ? authName : '독서 친구';
    final items = _result?.books ?? <ReferenceRecommendedBook>[];
    final unclassified = _result?.unclassified ?? <ShelfBook>[];
    final catalog = items.skip(1).toList();
    final displayed = _showAllBooks ? catalog : catalog.take(3).toList();
    final warning = _result?.warning;
    return Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, elevation: 0,
        scrolledUnderElevation: 0, toolbarHeight: 54, centerTitle: true, foregroundColor: AppColors.inkDeep,
        leading: IconButton(tooltip: '뒤로', icon: const Icon(Icons.chevron_left, size: 23), onPressed: () => Navigator.maybePop(context)),
        title: const Text('도서 추천', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Color(0xFF879766)))),
      body: SafeArea(top: false, bottom: false, child: Align(alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: ListView(
          controller: _scroll, padding: const EdgeInsets.fromLTRB(14, 7, 14, 26), children: [
            if (_owner) _featured(),
            const SizedBox(height: 27),
            Row(children: [Expanded(child: Text.rich(TextSpan(children: [
              TextSpan(text: '$name님', style: const TextStyle(color: Color(0xFF819060))),
              const TextSpan(text: '을 위한 도서 추천 리스트'),
            ]), style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w700, color: AppColors.inkDeep))),
              IconButton(tooltip: '추천 새로고침', onPressed: _loadingShelf || _loading || !_owner ? null : () => _loadShelf(refresh: true),
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: const EdgeInsets.all(8),
                icon: const Icon(Icons.refresh_rounded, size: 14, color: AppColors.inkDeep))]),
            const Text('어떤 책을 기준으로 추천할까?', style: TextStyle(fontSize: 9, color: _muted, height: 1.5)),
            if (_loadingShelf) const SizedBox(height: 112, child: Center(
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)))
            else if (_shelf != null) _referencesRow(),
            const SizedBox(height: 38),
            _tabs(),
            if (_references.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10, bottom: 20),
              child: Row(children: [Expanded(child: Text(_categoryCaption,
                style: const TextStyle(fontSize: 9.5, color: _muted, height: 1.5))),
                if (warning != null && items.isNotEmpty) Semantics(label: '일부 추천 정보 안내',
                  child: IconButton(tooltip: warning, onPressed: _showRecommendationNotice,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30), padding: const EdgeInsets.all(6),
                    icon: const Icon(Icons.info_outline_rounded, size: 15, color: _muted))),
              ])),
            if (_loading) const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Column(children: [
              CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2), SizedBox(height: 14),
              Text('다음 이야기를 고르고 있어…', style: TextStyle(fontSize: 11, color: AppColors.primary)),
            ])),
            if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 18),
              child: Column(children: [Text(_error!, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, height: 1.6, color: AppColors.inkDeep)),
                TextButton(onPressed: !_owner ? null : _shelf == null ? () => _loadShelf() : _loadRecommendations,
                  child: const Text('다시 불러오기'))])),
            if (!_loading && warning != null && items.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(children: [Text(warning, style: const TextStyle(fontSize: 12, color: AppColors.inkDeep, height: 1.6)),
                TextButton(onPressed: !_owner ? null : _loadRecommendations, child: const Text('다시 불러오기'))])),
            if (!_loading) ...[
              for (final book in unclassified) _categoryFallback(book),
              if (displayed.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: _grid(displayed)),
              if (catalog.length > 3) Align(alignment: Alignment.center,
                child: TextButton(onPressed: () => setState(() => _showAllBooks = !_showAllBooks),
                  style: TextButton.styleFrom(foregroundColor: _muted),
                  child: Text(_showAllBooks ? '접기' : '추천 더 보기', style: const TextStyle(fontSize: 10)))),
              if (items.length == 1) const Padding(padding: EdgeInsets.symmetric(vertical: 22),
                child: Text('지금은 위의 한 권을 찾았어. 다른 기준으로도 찾아볼까?', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: _muted, height: 1.6))),
              if (_references.isNotEmpty && items.isEmpty && _result != null && unclassified.isEmpty && warning == null)
                Padding(padding: const EdgeInsets.symmetric(vertical: 30), child: Column(children: [
                  const Text('아직 책장에 없는 책을 찾지 못했어.\n다른 탭이나 기준 책으로 찾아볼까?', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, height: 1.7, color: AppColors.inkDeep)),
                  TextButton(onPressed: _chooseOther, child: const Text('다른 책 고르기')),
                ])),
              if (_shelf != null && _references.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 24),
                child: OutlinedButton(onPressed: _chooseOther, child: const Text('첫 기준 책 고르기'))),
            ],
            const SizedBox(height: 18),
            const Center(child: Text('도서 정보 제공: Daum 검색 · Kakao',
              style: TextStyle(fontSize: 8.5, color: _muted))),
          ])))));
  }
}

/// 작성: 기존 개발팀
/// 클래스: _RecommendationBookSheet
/// 목적: 추천 책 자세히 보기 창(표지·제목·저자·기준 책, 개굴이 추천 이유, 책
///       소개, 등록 버튼).
class _RecommendationBookSheet extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: _RecommendationBookSheet
  /// 목적: 자세히 보기 창을 만든다.
  /// 인자: item — 추천 책
  ///       initiallyAdded — 이미 등록한 책이면 true
  ///       onRegister — 등록 함수
  const _RecommendationBookSheet({required this.item, required this.initiallyAdded, required this.onRegister});
  final ReferenceRecommendedBook item;
  final bool initiallyAdded;
  final Future<void> Function() onRegister;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 등록 상태를 가진 `_RecommendationBookSheetState`를 만든다.
  @override State<_RecommendationBookSheet> createState() => _RecommendationBookSheetState();
}

/// 작성: 기존 개발팀
/// 클래스: _RecommendationBookSheetState
/// 목적: 등록 진행·완료·오류를 관리한다.
class _RecommendationBookSheetState extends State<_RecommendationBookSheet> {
  /// 등록을 마쳤으면 true
  late bool _added = widget.initiallyAdded;

  /// 등록 중이면 true(창을 닫지 못한다)
  bool _saving = false;

  /// 등록 오류 문구
  String? _error;

  /// 작성: 기존 개발팀
  /// 함수: _register
  /// 목적: 책을 등록하고 결과를 보여 준다.
  Future<void> _register() async {
    if (_saving || _added) return;
    setState(() { _saving = true; _error = null; });
    try { await widget.onRegister(); if (mounted) setState(() => _added = true); }
    catch (error) { if (mounted) setState(() => _error = ReadingApi.error(error)); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 자세히 보기 내용과 아래 등록·닫기 버튼을 그린다.
  @override Widget build(BuildContext context) {
    final item = widget.item, book = item.book;
    return PopScope(canPop: !_saving, child: SizedBox(height: MediaQuery.sizeOf(context).height * .73,
      child: SafeArea(top: false, child: Column(children: [
        Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: const Color(0xFFD5D1C7), borderRadius: BorderRadius.circular(4)))),
            const SizedBox(height: 18),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BookCover(title: book.title, url: book.cover, width: 76), const SizedBox(width: 18),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Padding(padding: const EdgeInsets.only(top: 8), child: Text(book.title,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.inkDeep, height: 1.4)))),
                  IconButton(tooltip: '닫기', onPressed: _saving ? null : () => Navigator.pop(context), icon: const Icon(Icons.close, size: 19)),
                ]),
                Text(book.author, style: const TextStyle(fontSize: 12, color: _muted)), const SizedBox(height: 10),
                Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0xFFF1EDCC), borderRadius: AppShapes.radiusCard),
                  child: Text('📖 기준 · ${item.reference.title}', style: const TextStyle(fontSize: 10, color: AppColors.primary))),
              ])),
            ]),
            const SizedBox(height: 22),
            Container(width: double.infinity, padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white,
              borderRadius: AppShapes.radiusMedium, border: Border.all(color: AppColors.lineGreen)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Image.asset('assets/images/frog_chat_01.png', width: 32, height: 38, fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(Icons.auto_awesome, color: AppColors.primary, size: 26)),
                const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('개굴이가 추천한 이유', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
                  const SizedBox(height: 8), Text(item.reason, style: const TextStyle(fontSize: 13, color: AppColors.inkDeep, height: 1.7)),
                ])),
              ])),
            const SizedBox(height: 22),
            const Text('책 소개', style: TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8), Text(book.contents.isEmpty ? '아직 제공된 책 소개가 없어요.' : book.contents,
              style: const TextStyle(fontSize: 13, color: AppColors.inkDeep, height: 1.7)),
            if (book.publisher.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(book.publisher, style: const TextStyle(fontSize: 11, color: _muted))),
            const SizedBox(height: 16), const Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 10, color: _muted)),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 14),
              child: Text(_error!, style: const TextStyle(fontSize: 12, color: Color(0xFFB0553C)))),
          ]))),
        Padding(padding: const EdgeInsets.fromLTRB(22, 10, 22, 20), child: SizedBox(width: double.infinity,
          child: FilledButton(onPressed: _saving ? null : _added ? () => Navigator.pop(context) : _register,
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary, minimumSize: const Size.fromHeight(48)),
            child: Text(_saving ? '등록하는 중…' : _added ? '책장에 등록했어 · 닫기' : '책 등록하기')))),
      ]))));
  }
}

/// 작성: 기존 개발팀
/// 클래스: _CoverArt
/// 목적: 추천 화면의 표지. 원본 그림이나 앱 공용 `BookCover`를 바꾸지 않고
///       같은 틀로 그린다. 표지가 없으면 제목을 쓴 대체 그림을 그린다.
class _CoverArt extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: _CoverArt
  /// 목적: 표지 위젯을 만든다.
  /// 인자: book — 책
  ///       width — 너비
  ///       height — 높이
  ///       shadow — 그림자를 그리면 true
  ///       contain — 잘리지 않게 다 보이면 true(아니면 꽉 채움)
  const _CoverArt({required this.book, required this.width, required this.height,
    this.shadow = true, this.contain = false});
  final ShelfBook book;
  final double width, height;
  final bool shadow, contain;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _placeholder
  /// 목적: 표지가 없을 때 제목을 쓴 대체 그림.
  Widget _placeholder() => Container(padding: const EdgeInsets.all(5),
    decoration: const BoxDecoration(color: Color(0xFFE4E7D9),
      border: Border(left: BorderSide(color: Color(0xFFB0B99A), width: 3))),
    child: Center(child: Text(book.title, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
      style: TextStyle(fontSize: width < 50 ? 7 : 10, height: 1.4, color: AppColors.primary))));

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: `https` 주소면 표지를 읽어 그리고, 아니면 대체 그림을 그린다.
  @override Widget build(BuildContext context) {
    final url = book.cover.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(url);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Semantics(image: true, label: '${book.title} 책 표지', child: Container(width: width, height: height,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), boxShadow: shadow ? const [
        BoxShadow(color: Color(0x25000000), blurRadius: 3, offset: Offset(1, 3)),
      ] : null),
      child: ClipRRect(borderRadius: BorderRadius.circular(3), child: valid
        ? Image.network(url, width: width, height: height, fit: contain ? BoxFit.contain : BoxFit.cover,
            excludeFromSemantics: true, loadingBuilder: (_, child, progress) => progress == null ? child : _placeholder(),
            errorBuilder: (_, _, _) => _placeholder())
        : _placeholder())));
  }
}

/// 작성: 기존 개발팀
/// 클래스: _DashedBookOutline
/// 목적: "다른 책" 칸의 점선 책 테두리를 그린다.
class _DashedBookOutline extends CustomPainter {
  /// 작성: 기존 개발팀
  /// 함수: paint
  /// 목적: 둥근 사각형 테두리를 4px 선, 5px 빈칸으로 그린다.
  /// 인자: canvas — 그릴 곳
  ///       size — 크기
  @override void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _muted..strokeWidth = 1..style = PaintingStyle.stroke;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3)));
    for (final metric in path.computeMetrics()) {
      for (double start = 0; start < metric.length; start += 9) {
        canvas.drawPath(metric.extractPath(start, math.min(start + 4, metric.length)), paint);
      }
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: shouldRepaint
  /// 목적: 모양이 바뀌지 않으므로 다시 그리지 않는다.
  /// 인자: oldDelegate — 이전 그리개
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
