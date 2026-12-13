import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/server/server_api.dart';
import '../../core/widgets/app_artwork.dart';
import '../../core/widgets/book_cover.dart';
import 'book_reference_picker.dart';
import '../library/kakao_book_api.dart';
import '../conversation/reading_service.dart';
import 'recommendation_api.dart';
import 'reference_recommendation_data.dart';
import '../library/shelf_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/design/app_text.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 변수: _muted
/// 목적: 취향 저격 화면 색.
const _muted = Color(0xFF98958C); // 보조 글자

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:58 · 박건준
/// 클래스: BookRecommendationPage
/// 목적: 취향 저격(도서 추천) 화면(피그마 수정안 캡처 21 오른쪽). 맨 위
///       "○○님이 등록한 책을 기반으로…"와 개굴이, 대표 추천 한 권 카드(표지·
///       제목·저자·이유·태그·[책 등록하기]), 아래 "○○님을 위한 도서 추천
///       리스트", 기준 책 고르기(최근 책 최대 3권·다른 책), 추천 방식 탭(같은
///       작가·비슷한 장르), 3열 표지 격자, "다른 책 추천받기"를 보여 준다.
///       추천은 서버 `recommend`가 만들고, 책을 누르면 추천 이유 시트(서재에
///       담기·이미 읽었어요·이 책 말고)를 띄운다.
class BookRecommendationPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: BookRecommendationPage
  /// 목적: 추천 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       api — 서버 추천 호출기(테스트에서만 넘긴다)
  ///       loadShelf — 서재 읽기 함수(테스트에서만 넘긴다)
  const BookRecommendationPage({super.key, required this.uid, this.api, this.loadShelf});
  final String uid;
  final RecommendationApi? api;
  final Future<ReferenceRecommendationShelf> Function(String uid)? loadShelf;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 추천 상태를 가진 `_BookRecommendationPageState`를 만든다.
  @override State<BookRecommendationPage> createState() => _BookRecommendationPageState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 15:35 · 박건준
/// 클래스: _BookRecommendationPageState
/// 목적: 서재, 기준 책, 추천 방식, 결과 기억, 이번 화면에서 본 책, 반응·등록
///       진행을 관리한다. 로그인이 바뀌면 모두 비운다.
class _BookRecommendationPageState extends State<BookRecommendationPage> {
  /// 서버 추천 호출기
  late final RecommendationApi _api = widget.api ?? RecommendationApi();

  /// 화면 스크롤
  final _scroll = ScrollController(keepScrollOffset: false);

  /// 기준 책·방식별 추천 결과 기억
  final _cache = <String, RecommendationResult>{};

  /// 이번 화면에서 본 책 키("다른 책 추천받기" 때 서버에서 뺀다)
  final _seen = <String>{};

  /// 이 화면에서 반응해 목록에서 뺀 책 키(서재에 담기는 남긴다)
  final _hidden = <String>{};

  /// 이 화면에서 서재에 담은 책 키
  final _added = <String>{};

  /// 로그인 상태 구독
  late final StreamSubscription<User?> _auth;

  /// 읽은 서재. 읽기 전이면 null
  ReferenceRecommendationShelf? _shelf;

  /// 지금 보이는 추천 결과
  RecommendationResult? _result;

  /// 기준 책(서재 책이면 `_baseEntry`, 검색으로 고른 책이면 `_other`만)
  ReferenceShelfEntry? _baseEntry;
  ShelfBook? _other;

  /// 추천 방식
  ReferenceRecommendationKind _kind = ReferenceRecommendationKind.similarGenre;

  /// `_loadingShelf`·`_loading`: 서재·추천을 읽는 중
  bool _loadingShelf = true, _loading = false;

  /// 추천 목록을 모두 펼쳤으면 true
  bool _showAllBooks = false;

  /// 대표 추천 [책 등록하기]를 처리하는 중이면 true
  bool _registering = false;

  /// 요청마다 늘려 지난 응답을 버린다
  int _request = 0;

  /// 실패한 요청 id. 다시 시도할 때 같은 id로 보내 서버가 한 번만 만든다
  String? _retryId;

  /// 오류 문구
  String? _error;

  /// 작성: 기존 개발팀
  /// 함수: _owner
  /// 목적: 로그인 계정이 이 사용자인지 알려 준다.
  bool get _owner => FirebaseAuth.instance.currentUser?.uid == widget.uid;

  /// 작성: 2026-12-01 15:35 · 박건준
  /// 함수: _base
  /// 목적: 지금 기준 책. 없으면 null.
  ShelfBook? get _base => _baseEntry?.book ?? _other;

  /// 작성: 2026-12-01 15:35 · 박건준
  /// 함수: _cacheKey
  /// 목적: 기준 책·방식별 결과 기억 열쇠.
  String get _cacheKey => '${_kind.name}/${_baseEntry?.documentId ?? 'other:${_other?.documentId}'}';

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 00:03 · 박건준
  /// 함수: initState
  /// 목적: 로그인 상태를 구독하고(바뀌면 모두 비움) 서재를 읽기 시작한다.
  @override void initState() {
    super.initState();
    _auth = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted || user?.uid == widget.uid) return;
      _request++; _cache.clear(); _seen.clear(); _hidden.clear(); _added.clear();
      setState(() { _shelf = null; _result = null; _baseEntry = null; _other = null;
        _loading = false; _loadingShelf = false; _error = '다시 로그인한 뒤에 추천을 열어 줘.'; });
    });
    _loadShelf();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: dispose
  /// 목적: 진행 중인 요청을 버리고 구독·스크롤을 정리한다.
  @override void dispose() { _request++; _auth.cancel(); _scroll.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 00:03 · 박건준
  /// 함수: _loadShelf
  /// 목적: 서재를 읽고 첫 기준 책(최근 다 읽은 책, 없으면 읽는 중인 책)으로
  ///       추천을 불러온다.
  Future<void> _loadShelf() async {
    final request = ++_request;
    setState(() { _loadingShelf = true; _loading = false; _error = null; _result = null; });
    try {
      // → 로직 이동: loadRecommendationShelf()
      final shelf = await (widget.loadShelf ?? loadRecommendationShelf)(widget.uid);
      if (!mounted || request != _request || !_owner) return;
      setState(() {
        _shelf = shelf; _loadingShelf = false;
        if (_baseEntry == null && _other == null && shelf.recent.isNotEmpty) _baseEntry = shelf.recent.first;
      });
      await _loadRecommendations();
    } catch (_) {
      if (mounted && request == _request) {
        setState(() { _loadingShelf = false; _shelf = null;
          _error = '책장을 불러오지 못했어. 연결을 확인하고 다시 불러와 줘.'; });
      }
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: _loadRecommendations
  /// 목적: 지금 기준 책·방식으로 서버 추천을 불러온다. 같은 조건이면 기억한
  ///       결과를 쓴다. `fresh`("다른 책 추천받기")면 이번 화면에서 본 책을 빼고
  ///       새로 받는다.
  /// 인자: fresh — 다른 책 추천받기면 true
  Future<void> _loadRecommendations({bool fresh = false}) async {
    final request = ++_request;
    _showAllBooks = false;
    final base = _base;
    if (!_owner || _shelf == null || base == null) {
      setState(() { _result = null; _loading = false; });
      return;
    }
    final cached = fresh ? null : _cache[_cacheKey];
    if (cached != null) { setState(() { _result = cached; _loading = false; _error = null; }); return; }
    final requestId = _retryId ?? ServerApi.newRequestId();
    _retryId = requestId;
    setState(() { _loading = true; _error = null; _result = null; });
    try {
      // → 로직 이동: RecommendationApi.taste()(서버 recommend)
      final result = await _api.taste(base: base, baseBookId: _baseEntry?.documentId,
        sameAuthor: _kind == ReferenceRecommendationKind.sameAuthor,
        excludeKeys: fresh ? _seen.take(60).toList() : const [], requestId: requestId);
      _retryId = null;
      if (!mounted || request != _request || !_owner) return;
      _cache[_cacheKey] = result;
      _seen.addAll(result.books.map((b) => b.bookKey));
      setState(() { _result = result; _loading = false; });
    } catch (error) {
      if (mounted && request == _request) {
        setState(() { _error = ReadingApi.error(error); _loading = false; });
      }
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: _choose
  /// 목적: 서재 책을 기준 책으로 바꾸고 추천을 다시 불러온다.
  /// 인자: entry — 기준 책
  void _choose(ReferenceShelfEntry entry) {
    setState(() { _baseEntry = entry; _other = null; _retryId = null; });
    _loadRecommendations();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: _chooseOther
  /// 목적: 기준 책 고르기 창(내 책장·책 검색)을 띄우고 고른 책으로 추천을
  ///       다시 불러온다. 서재에 있는 책이면 서재 책으로 쓴다.
  Future<void> _chooseOther() async {
    if (_shelf == null || !_owner) return;
    // → 로직 이동: showRecommendationReferencePicker()
    final book = await showRecommendationReferencePicker(context, uid: widget.uid,
      shelf: _shelf!.entries, selected: _base);
    if (book == null || !mounted || !_owner) return;
    final stored = _shelf!.entries.where((e) => sameReferenceBook(e.book, book)).toList();
    setState(() { _baseEntry = stored.isEmpty ? null : stored.first; _other = stored.isEmpty ? book : null; _retryId = null; });
    await _loadRecommendations();
  }

  /// 작성: 2026-12-01 15:35 · 박건준
  /// 함수: _registered
  /// 목적: 서재에 있거나 이 화면에서 담은 책인지 알려 준다.
  /// 인자: item — 추천 책
  bool _registered(RecommendedBook item) => _added.contains(item.bookKey) ||
    (_shelf?.allBooks.any((b) => sameReferenceBook(b, item.book)) ?? false);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: _openBook
  /// 목적: 추천 이유 시트를 띄우고, 고른 반응을 반영한다(이 책 말고·이미
  ///       읽었어요는 목록에서 뺀다).
  /// 인자: item — 추천 책
  Future<void> _openBook(RecommendedBook item) async {
    final result = _result;
    if (result == null) return;
    final reaction = await showRecommendationBookSheet(context, uid: widget.uid, recommendationId: result.id,
      item: item, referenceTitle: _base?.title ?? '', initiallyAdded: _registered(item));
    if (!mounted || reaction == null) return;
    setState(() {
      if (reaction == RecommendationReaction.saved) { _added.add(item.bookKey); } else { _hidden.add(item.bookKey); }
    });
  }

  /// 작성: 2026-12-09 11:58 · 박건준
  /// 함수: _registerFeatured
  /// 목적: 대표 추천 카드의 [책 등록하기]: 서재에 등록하고 반응 saved를
  ///       남긴다(추천 이유 시트의 "서재에 담기"와 같다). 반응 기록 실패는
  ///       등록을 막지 않는다.
  /// 인자: item — 대표 추천 책
  Future<void> _registerFeatured(RecommendedBook item) async {
    final result = _result;
    if (result == null || _registering || _registered(item)) return;
    setState(() { _registering = true; _error = null; });
    try {
      // → 로직 이동: ShelfRepository.register()
      await ShelfRepository().register(widget.uid, item.book);
      try {
        // → 로직 이동: RecommendationRepository.react()
        await RecommendationRepository().react(widget.uid, result.id, item, RecommendationReaction.saved);
      } catch (_) {
        // 반응 기록은 다음 추천 참고용이라 실패해도 등록은 그대로 둔다
      }
      if (mounted) setState(() => _added.add(item.bookKey));
    } catch (error) {
      if (mounted) setState(() => _error = ReadingApi.error(error));
    } finally {
      if (mounted) setState(() => _registering = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 00:55 · 박건준
  /// 함수: _featured
  /// 목적: 맨 위 안내("○○님이 등록한 책을 기반으로 도서를 추천해 드려요")와
  ///       개굴이, 대표 추천(첫 번째 책) 카드를 그린다. 카드에는 표지·제목·
  ///       저자·추천 이유·태그와 [책 등록하기]가 있다. 책이 없으면 상황별
  ///       안내를 그린다.
  /// 인자: items — 보일 추천 책
  ///       name — 사용자 이름(닉네임)
  Widget _featured(List<RecommendedBook> items, String name) {
    final item = items.isEmpty ? null : items.first;
    final registered = item != null && _registered(item);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 안내 글과 개굴이(카드 위로 살짝 걸친다)
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Padding(padding: const EdgeInsets.only(left: 4, bottom: 12), child: Text.rich(TextSpan(children: [
          TextSpan(text: '$name님', style: const TextStyle(color: AppColors.primary)),
          const TextSpan(text: '이 등록한 책을 기반으로\n도서를 추천해 드려요'),
        ]), style: const TextStyle(fontSize: 15, height: 1.45, fontWeight: FontWeight.w600, color: AppColors.black)))),
        const OptionalArtwork(paths: [AppArtwork.homeCardFrog], width: 64, height: 78,
          fallback: Icon(Icons.auto_stories_outlined, size: 40, color: AppColors.primary)),
      ]),
      // 대표 추천 카드
      Container(key: const ValueKey('recommend-featured'), constraints: const BoxConstraints(minHeight: 150),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: AppColors.buttonBorder),
          borderRadius: BorderRadius.circular(15), boxShadow: AppShapes.softShadow),
        child: item == null ? Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 22),
          child: Text(_loading || _loadingShelf ? '너와 이어질 다음 책을 고르고 있어…'
            : _base == null ? '아직 읽은 책이 없어도 괜찮아.\n아래에서 기준 책을 골라줘.'
            : '아래에서 다른 기준으로도 찾아볼까?', textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, height: 1.65, color: AppColors.primary))))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(onTap: () => _openBook(item), child: _CoverArt(book: item.book, width: 70, height: 104)),
              const SizedBox(width: 18),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InkWell(onTap: () => _openBook(item), child: Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.35, color: AppColors.black))),
                const SizedBox(height: 3),
                Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.grayLight)),
                const SizedBox(height: 8),
                Text(item.reason, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, height: 1.45, color: AppColors.grayDeep)),
                // 태그 줄: 책 주제(#희망) 뒤에 특별판·전에 추천했던 책. 다 없으면 줄이 없다
                if (item.tags.isNotEmpty || item.editionLabel != null || item.seenBefore) ...[
                  const SizedBox(height: 9),
                  Wrap(key: const ValueKey('recommend-featured-tags'), spacing: 5, runSpacing: 4, children: [
                    for (final t in item.tags) _tag('#$t'),
                    if (item.editionLabel != null) _tag(item.editionLabel!),
                    if (item.seenBefore) _tag('전에 추천했던 책'),
                  ]),
                ],
              ])),
            ]),
            const SizedBox(height: 16),
            FilledButton(key: const ValueKey('recommend-featured-register'),
              onPressed: registered || _registering || !_owner ? null : () => _registerFeatured(item),
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primarySoft, disabledForegroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(42), shape: const StadiumBorder(),
                textStyle: const TextStyle(fontFamily: AppText.fontFamily, fontSize: 14, fontWeight: FontWeight.w600)),
              child: Text(registered ? '✓ 책장에 있어요' : _registering ? '등록하는 중…' : '책 등록하기')),
          ])),
    ]);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:58 · 박건준
  /// 함수: _tag
  /// 목적: 작은 표시 칩 하나를 그린다.
  /// 인자: label — 표시 글
  Widget _tag(String label) => Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: const Color(0xFFECEFDF), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: const TextStyle(fontSize: 10, color: AppColors.primary)));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:58 · 박건준
  /// 함수: _referenceTile
  /// 목적: 기준 책 칸 하나(표지·이름, 고른 표시)를 그린다.
  /// 인자: label — 칸 이름
  ///       cover — 칸 그림
  ///       selected — 고른 칸이면 true
  ///       onTap — 누르면 할 일
  ///       width — 칸 너비
  Widget _referenceTile({required String label, required Widget cover, required bool selected,
    required VoidCallback onTap, required double width}) => SizedBox(width: width,
      child: Semantics(button: true, selected: selected, label: '$label 기준으로 추천받기',
        child: Tooltip(message: label, child: InkWell(onTap: _loadingShelf || !_owner ? null : onTap,
          borderRadius: BorderRadius.circular(6), child: Column(children: [
            Container(width: width, height: 78, padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(4),
                border: Border.all(color: selected ? AppColors.primary : Colors.transparent, width: 1.5)),
              child: Stack(fit: StackFit.expand, children: [cover,
                if (selected) const Positioned(top: -1, right: -1, child: Icon(Icons.check_circle, color: AppColors.primary, size: 13)),
              ])),
            const SizedBox(height: 5),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, height: 1.3, color: selected ? AppColors.black : _muted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal)),
          ])))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: _referencesRow
  /// 목적: 기준 책 줄(최근 책 최대 3권, 다른 책)을 그린다.
  Widget _referencesRow() => LayoutBuilder(builder: (context, constraints) {
    final width = math.min(54.0, (constraints.maxWidth - 40) / 5);
    final recent = _shelf?.recent ?? const <ReferenceShelfEntry>[];
    final other = _other;
    final tiles = <Widget>[
      for (final entry in recent) _referenceTile(label: entry.book.title,
        cover: _CoverArt(book: entry.book, width: width - 8, height: 70, shadow: false, contain: true), width: width,
        selected: _baseEntry?.documentId == entry.documentId, onTap: () => _choose(entry)),
      _referenceTile(label: other?.title ?? '다른 책', width: width, selected: other != null, onTap: _chooseOther,
        cover: other == null ? CustomPaint(painter: _DashedBookOutline(),
          child: const Center(child: Icon(Icons.add, color: AppColors.inkDeep, size: 21)))
          : _CoverArt(book: other, width: width - 8, height: 70, shadow: false, contain: true)),
    ];
    return Padding(padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 0; i < tiles.length; i++) ...[
        if (i > 0) const SizedBox(width: 18), tiles[i],
      ]]));
  });

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:58 · 박건준
  /// 함수: _tabs
  /// 목적: 추천 방식 탭(같은 작가·비슷한 장르)을 그린다.
  Widget _tabs() => Container(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.lineGreen))),
    child: Row(children: [for (final kind in ReferenceRecommendationKind.values) Padding(
      padding: const EdgeInsets.only(right: 8), child: Semantics(selected: _kind == kind, button: true,
        child: InkWell(key: ValueKey('recommend-tab-${kind.name}'), onTap: _loadingShelf ? null : () {
          if (_kind == kind) return;
          setState(() { _kind = kind; _retryId = null; });
          _loadRecommendations();
        }, child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _kind == kind ? AppColors.primary : Colors.transparent, width: 2))),
          child: Text(kind.label, style: TextStyle(fontSize: 13, color: _kind == kind ? AppColors.black : _muted,
            fontWeight: _kind == kind ? FontWeight.w700 : FontWeight.normal))))))]));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 19:37 · 박건준
  /// 함수: _grid
  /// 목적: 추천 책 격자(좁으면 2열, 아니면 3열)를 그린다. 누르면 추천 이유
  ///       시트.
  /// 인자: items — 추천 책
  Widget _grid(List<RecommendedBook> items) => LayoutBuilder(builder: (context, constraints) {
    final columns = constraints.maxWidth < 260 ? 2 : 3;
    final width = (constraints.maxWidth - (columns - 1) * 16) / columns;
    final coverWidth = math.min(92.0, width);
    final coverHeight = coverWidth * 1.48;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero,
      itemCount: items.length, gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns, crossAxisSpacing: 16, mainAxisSpacing: 24,
        mainAxisExtent: coverHeight + 95 * scale),
      itemBuilder: (_, index) {
        final item = items[index];
        return Semantics(button: true, label: '${item.book.title}, ${item.book.author}, 추천 이유 보기',
          child: InkWell(key: ValueKey('recommend-book-${item.bookKey}'), onTap: () => _openBook(item),
            borderRadius: BorderRadius.circular(5),
            child: Align(alignment: Alignment.topCenter, child: SizedBox(width: coverWidth,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _CoverArt(book: item.book, width: coverWidth, height: coverHeight),
                const SizedBox(height: 14),
                Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.black)),
                const SizedBox(height: 5),
                Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, height: 1.3, color: AppColors.grayLight)),
                if (item.editionLabel != null) Padding(padding: const EdgeInsets.only(top: 5),
                  child: Text(item.editionLabel!, key: ValueKey('recommend-edition-${item.bookKey}'),
                    style: const TextStyle(fontSize: 9, color: AppColors.primary))),
                if (item.seenBefore) const Padding(padding: EdgeInsets.only(top: 5),
                  child: Text('전에 추천했던 책', style: TextStyle(fontSize: 9, color: _muted))),
                if (_registered(item)) const Padding(padding: EdgeInsets.only(top: 5),
                  child: Text('✓ 책장에 있음', style: TextStyle(fontSize: 9, color: AppColors.primary))),
              ])))));
      });
  });

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:58 · 박건준
  /// 함수: build
  /// 목적: 대표 추천, 이름·다른 책 추천받기, 기준 책 줄, 방식 탭, 진행·오류,
  ///       추천 목록, 더 보기, 빈 안내, "다른 책 추천받기", 카카오 출처를
  ///       세로로 그린다(최대 너비 480).
  @override Widget build(BuildContext context) {
    final nickname = _shelf?.nickname ?? '';
    final authName = FirebaseAuth.instance.currentUser?.displayName?.trim() ?? '';
    final name = nickname.isNotEmpty ? nickname : authName.isNotEmpty ? authName : '독서 친구';
    final items = (_result?.books ?? const <RecommendedBook>[]).where((b) => !_hidden.contains(b.bookKey)).toList();
    final catalog = items.skip(1).toList();
    final displayed = _showAllBooks ? catalog : catalog.take(6).toList();
    final busy = _loadingShelf || _loading || !_owner;
    return Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, elevation: 0,
        scrolledUnderElevation: 0, toolbarHeight: 54, centerTitle: true, foregroundColor: AppColors.inkDeep,
        leading: IconButton(tooltip: '뒤로', icon: const Icon(Icons.chevron_left, size: 23), onPressed: () => Navigator.maybePop(context)),
        title: const Text('도서 추천', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.black))),
      body: SafeArea(top: false, bottom: false, child: Align(alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: ListView(
          controller: _scroll, padding: const EdgeInsets.fromLTRB(18, 7, 18, 26), children: [
            if (_owner) _featured(items, name),
            const SizedBox(height: 30),
            Row(children: [Expanded(child: Text.rich(TextSpan(children: [
              TextSpan(text: '$name님', style: const TextStyle(color: AppColors.primary)),
              const TextSpan(text: '을 위한 도서 추천 리스트'),
            ]), style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600, color: AppColors.black))),
              IconButton(tooltip: '다른 책 추천받기', onPressed: busy || _base == null ? null : () => _loadRecommendations(fresh: true),
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: const EdgeInsets.all(8),
                icon: const Icon(Icons.refresh_rounded, size: 14, color: AppColors.inkDeep))]),
            const Text('어떤 책을 기준으로 추천받을까요?', style: TextStyle(fontSize: 12, color: AppColors.grayLight, height: 1.5)),
            if (_loadingShelf) const SizedBox(height: 112, child: Center(
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)))
            else if (_shelf != null) _referencesRow(),
            const SizedBox(height: 26),
            _tabs(),
            const SizedBox(height: 16),
            if (_loading) const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Column(children: [
              CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2), SizedBox(height: 14),
              Text('다음 이야기를 고르고 있어…', style: TextStyle(fontSize: 11, color: AppColors.primary)),
            ])),
            if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 18),
              child: Column(children: [Text(_error!, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, height: 1.6, color: AppColors.inkDeep)),
                TextButton(onPressed: !_owner ? null : _shelf == null ? _loadShelf : _loadRecommendations,
                  child: const Text('다시 불러오기'))])),
            if (!_loading) ...[
              if (displayed.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: _grid(displayed)),
              if (catalog.length > 6) Align(alignment: Alignment.center,
                child: TextButton(onPressed: () => setState(() => _showAllBooks = !_showAllBooks),
                  style: TextButton.styleFrom(foregroundColor: _muted),
                  child: Text(_showAllBooks ? '접기' : '추천 더 보기', style: const TextStyle(fontSize: 10)))),
              if (_result != null && items.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 30),
                child: Text(_result!.note ?? '아직 책장에 없는 책을 찾지 못했어.\n다른 탭이나 기준 책으로 찾아볼까?',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.7, color: AppColors.inkDeep))),
              if (_shelf != null && _base == null) Padding(padding: const EdgeInsets.symmetric(vertical: 24),
                child: OutlinedButton(onPressed: _chooseOther, child: const Text('첫 기준 책 고르기'))),
              if (_base != null && _result != null) Padding(padding: const EdgeInsets.only(top: 18),
                child: Center(child: OutlinedButton.icon(key: const ValueKey('recommend-more'),
                  onPressed: busy ? null : () => _loadRecommendations(fresh: true),
                  icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('다른 책 추천받기')))),
            ],
            const SizedBox(height: 18),
            const Center(child: Text('도서 정보 제공: Daum 검색 · Kakao',
              style: TextStyle(fontSize: 8.5, color: _muted))),
          ])))));
  }
}

/// 작성: 2026-12-01 15:35 · 박건준
/// 함수: showRecommendationBookSheet
/// 목적: 추천 이유 시트를 띄운다(피그마 03). 고른 반응을 돌려준다.
/// 인자: context — 창을 띄울 위치
///       uid — 사용자 id
///       recommendationId — 추천 이력 id
///       item — 추천 책
///       referenceTitle — 기준 책 제목(없으면 빈 글)
///       initiallyAdded — 이미 서재에 있는 책이면 true
///       repository — 반응 저장소(테스트에서만 넘긴다)
///       shelf — 서재 저장소(테스트에서만 넘긴다)
/// 반환: 반응. 아무것도 고르지 않고 닫으면 null
Future<RecommendationReaction?> showRecommendationBookSheet(BuildContext context, {required String uid,
    required String recommendationId, required RecommendedBook item, String referenceTitle = '', bool initiallyAdded = false,
    RecommendationRepository? repository, ShelfRepository? shelf}) =>
  showModalBottomSheet<RecommendationReaction>(context: context, isScrollControlled: true, useSafeArea: true,
    backgroundColor: AppColors.background, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    // → 로직 이동: RecommendationBookSheet()
    builder: (_) => RecommendationBookSheet(uid: uid, recommendationId: recommendationId, item: item,
      referenceTitle: referenceTitle, initiallyAdded: initiallyAdded, repository: repository, shelf: shelf));

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 15:35 · 박건준
/// 클래스: RecommendationBookSheet
/// 목적: 추천 이유 시트(표지·제목·저자·기준 책, 개굴이가 추천한 이유, 책
///       소개, 버튼). 버튼은 셋이다.
///       - 서재에 담기: 서재에 등록하고 반응 saved
///       - 이미 읽었어요: "다 읽은 책으로 등록할까?"를 물어 등록하면 서재에
///         다 읽음으로 넣는다. 반응 alreadyRead
///       - 이 책 말고: 반응 notThis + 다음 추천에서 빼기(`recommendationBlocks`)
///       책 소개는 카카오 값을 화면에만 보여 준다.
class RecommendationBookSheet extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:35 · 박건준
  /// 함수: RecommendationBookSheet
  /// 목적: 시트를 만든다.
  /// 인자: uid — 사용자 id
  ///       recommendationId — 추천 이력 id
  ///       item — 추천 책
  ///       referenceTitle — 기준 책 제목
  ///       initiallyAdded — 이미 서재에 있으면 true
  ///       repository — 반응 저장소(테스트에서만)
  ///       shelf — 서재 저장소(테스트에서만)
  const RecommendationBookSheet({super.key, required this.uid, required this.recommendationId, required this.item,
    this.referenceTitle = '', this.initiallyAdded = false, this.repository, this.shelf});
  final String uid, recommendationId, referenceTitle;
  final RecommendedBook item;
  final bool initiallyAdded;
  final RecommendationRepository? repository;
  final ShelfRepository? shelf;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 진행 상태를 가진 `_RecommendationBookSheetState`를 만든다.
  @override State<RecommendationBookSheet> createState() => _RecommendationBookSheetState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 15:35 · 박건준
/// 클래스: _RecommendationBookSheetState
/// 목적: 반응 저장·등록 진행과 오류를 관리한다.
class _RecommendationBookSheetState extends State<RecommendationBookSheet> {
  /// 반응 저장소
  late final RecommendationRepository _reactions = widget.repository ?? RecommendationRepository();

  /// 서재 저장소
  late final ShelfRepository _shelf = widget.shelf ?? ShelfRepository();

  /// 저장 중이면 true(창을 닫지 못한다)
  bool _saving = false;

  /// 오류 문구
  String? _error;

  /// 작성: 2026-12-01 15:35 · 박건준
  /// 함수: _run
  /// 목적: 반응 하나를 처리하고 결과를 돌려주며 창을 닫는다. 반응 기록 실패는
  ///       등록을 막지 않는다(이력이 없는 경우 등).
  /// 인자: reaction — 반응
  ///       work — 반응 전에 할 일(등록 등). 없으면 null
  Future<void> _run(RecommendationReaction reaction, [Future<void> Function()? work]) async {
    if (_saving) return;
    setState(() { _saving = true; _error = null; });
    try {
      if (work != null) await work();
      try {
        // → 로직 이동: RecommendationRepository.react()
        await _reactions.react(widget.uid, widget.recommendationId, widget.item, reaction);
      } catch (_) {
        // 다음 추천에서 빼기를 못 했으면 알린다
        if (reaction == RecommendationReaction.notThis) rethrow;
      }
      if (mounted) Navigator.pop(context, reaction);
    } catch (error) {
      if (mounted) setState(() => _error = ReadingApi.error(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 작성: 2026-12-01 15:35 · 박건준
  /// 함수: _alreadyRead
  /// 목적: "다 읽은 책으로 등록할까?"를 묻고, 등록하면 서재에 넣고 다 읽음으로
  ///       바꾼다. 등록하지 않아도 반응(alreadyRead)은 남긴다.
  Future<void> _alreadyRead() async {
    final register = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('다 읽은 책으로 등록할까?'),
      content: const Text('책장에 다 읽은 책으로 넣어 두면 다음 추천에서도 빠져.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('기록만 할게')),
        TextButton(key: const ValueKey('already-read-register'), onPressed: () => Navigator.pop(c, true),
            child: const Text('등록하기')),
      ]));
    if (register == null || !mounted) return;
    await _run(RecommendationReaction.alreadyRead, register ? () async {
      // → 로직 이동: ShelfRepository.register() / complete()
      await _shelf.register(widget.uid, widget.item.book);
      await _shelf.complete(widget.uid, widget.item.book.documentId);
    } : null);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 19:37 · 박건준
  /// 함수: build
  /// 목적: 시트 내용과 아래 버튼(서재에 담기, 이미 읽었어요·이 책 말고)을
  ///       그린다.
  @override Widget build(BuildContext context) {
    final item = widget.item, book = item.book;
    return PopScope(canPop: !_saving, child: SizedBox(height: MediaQuery.sizeOf(context).height * .78,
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
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if (widget.referenceTitle.isNotEmpty) Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0xFFF1EDCC), borderRadius: AppShapes.radiusCard),
                    child: Text('📖 기준 · ${widget.referenceTitle}', style: const TextStyle(fontSize: 10, color: AppColors.primary))),
                  if (item.seenBefore) Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0xFFECEFDF), borderRadius: AppShapes.radiusCard),
                    child: const Text('전에 추천했던 책', style: TextStyle(fontSize: 10, color: AppColors.primary))),
                  if (item.editionLabel != null) Container(key: const ValueKey('reason-edition'),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0xFFECEFDF), borderRadius: AppShapes.radiusCard),
                    child: Text(item.editionLabel!, style: const TextStyle(fontSize: 10, color: AppColors.primary))),
                ]),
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
        // 아래 버튼: 서재 담기, 이미 읽음, 이 책 말고
        Padding(padding: const EdgeInsets.fromLTRB(22, 10, 22, 20), child: Column(children: [
          SizedBox(width: double.infinity, child: FilledButton(key: const ValueKey('sheet-save'),
            onPressed: _saving ? null : widget.initiallyAdded ? () => Navigator.pop(context)
              // → 로직 이동: ShelfRepository.register()
              : () => _run(RecommendationReaction.saved, () async { await _shelf.register(widget.uid, book); }),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary, minimumSize: const Size.fromHeight(48)),
            child: Text(_saving ? '저장하는 중…' : widget.initiallyAdded ? '이미 책장에 있어 · 닫기' : '서재에 담기'))),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton(key: const ValueKey('sheet-already-read'),
              onPressed: _saving ? null : _alreadyRead, child: const Text('이미 읽었어요'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(key: const ValueKey('sheet-not-this'),
              onPressed: _saving ? null : () => _run(RecommendationReaction.notThis), child: const Text('이 책 말고'))),
          ]),
        ])),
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
