import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/widgets/book_cover.dart';
import '../library/kakao_book_api.dart';
import 'reference_recommendation_data.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 함수: showRecommendationReferencePicker
/// 목적: 추천 기준 책을 고르는 아래 창을 띄운다(내 책장 / 책 검색).
/// 인자: context — 창을 띄울 위치
///       uid — 사용자 id
///       shelf — 서재 책
///       selected — 지금 고른 책
/// 반환: 고른 책. 고르지 않고 닫으면 null
Future<ShelfBook?> showRecommendationReferencePicker(BuildContext context, {
  required String uid, required List<ReferenceShelfEntry> shelf, ShelfBook? selected,
}) => showModalBottomSheet<ShelfBook>(context: context, isScrollControlled: true,
  useSafeArea: true, backgroundColor: AppColors.background,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  // → 로직 이동: _ReferencePicker()
  builder: (_) => _ReferencePicker(uid: uid, shelf: shelf, selected: selected));

/// 작성: 기존 개발팀
/// 클래스: _ReferencePicker
/// 목적: 기준 책 고르기 창. 내 책장 탭과 카카오 책 검색 탭에서 책을 골라
///       "이 책으로 추천받기"를 누른다.
class _ReferencePicker extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: _ReferencePicker
  /// 목적: 고르기 창을 만든다.
  /// 인자: uid — 사용자 id
  ///       shelf — 서재 책
  ///       selected — 처음에 골라 둘 책
  const _ReferencePicker({required this.uid, required this.shelf, this.selected});
  final String uid;
  final List<ReferenceShelfEntry> shelf;
  final ShelfBook? selected;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 검색 상태를 가진 `_ReferencePickerState`를 만든다.
  @override State<_ReferencePicker> createState() => _ReferencePickerState();
}

/// 작성: 기존 개발팀
/// 클래스: _ReferencePickerState
/// 목적: 탭, 검색어·결과(쪽 단위 이어 보기), 고른 책을 관리한다.
class _ReferencePickerState extends State<_ReferencePicker> {
  /// 카카오 책 검색 클라이언트
  final _api = KakaoBookApi();

  /// 검색어 입력칸
  final _query = TextEditingController();

  /// 결과 목록 스크롤
  final _scroll = ScrollController();

  /// 입력이 멈춘 뒤 0.45초 뒤에 검색하는 시계
  Timer? _debounce;

  /// 고른 책
  late ShelfBook? _selected = widget.selected;

  /// 검색 결과(같은 책은 하나만)
  List<ShelfBook> _results = [];

  /// `_searchTab`: 책 검색 탭이면 true. `_busy`: 검색 중. `_isEnd`: 더 볼 쪽이
  /// 없다
  bool _searchTab = false, _busy = false, _isEnd = true;

  /// `_request`: 검색할 때마다 늘려 지난 응답을 버린다. `_page`: 마지막 쪽
  int _request = 0, _page = 0;

  /// 검색 오류 문구
  String? _error;

  /// 지금 결과의 검색어
  String _submitted = '';

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 진행 중인 검색을 버리고 시계·입력칸·스크롤·검색 연결을 정리한다.
  @override void dispose() {
    _request++; _debounce?.cancel(); _query.dispose(); _scroll.dispose(); _api.close(); super.dispose();
  }

  /// 작성: 기존 개발팀
  /// 함수: _owner
  /// 목적: 로그인 계정이 이 사용자인지 알려 준다.
  bool get _owner => FirebaseAuth.instance.currentUser?.uid == widget.uid;

  /// 작성: 기존 개발팀
  /// 함수: _changed
  /// 목적: 검색어가 바뀌면 결과를 비우고 0.45초 뒤 검색을 예약한다.
  /// 인자: _ — 바뀐 검색어(쓰지 않음)
  void _changed(String _) {
    _debounce?.cancel(); _request++;
    setState(() { _busy = false; _error = null; _results = []; _isEnd = true; _submitted = ''; });
    _debounce = Timer(const Duration(milliseconds: 450), () => _search());
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _search
  /// 목적: 카카오에서 책을 검색한다. 더 보기는 같은 검색어의 다음 쪽을 붙인다.
  ///       그사이 다른 검색을 시작했으면 지난 결과를 버린다.
  /// 인자: more — 다음 쪽 더 보기면 true
  Future<void> _search({bool more = false}) async {
    _debounce?.cancel();
    final query = _query.text.trim();
    if (!_owner) { setState(() => _error = '다시 로그인한 뒤에 책을 골라 주세요.'); return; }
    if (query.isEmpty) return;
    if (more && (_busy || _isEnd || query != _submitted)) return;
    final request = ++_request;
    final page = more ? _page + 1 : 1;
    setState(() { _busy = true; _error = null; if (!more) _results = []; });
    try {
      // → 외부 API: 카카오 책 검색
      final result = await _api.search(query, page: page);
      if (!mounted || request != _request || !_owner) return;
      final books = more ? [..._results] : <ShelfBook>[];
      for (final book in result.books) {
        if (!books.any((item) => sameReferenceBook(item, book))) books.add(book);
      }
      setState(() { _results = books; _page = page; _isEnd = result.isEnd; _submitted = query; });
    } catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = error is BookSearchException
        ? error.message : '책을 검색하지 못했어요. 다시 해 주세요.');
      }
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _book
  /// 목적: 책 한 칸(표지·제목·저자, 서재 상태)을 그린다. 누르면 고른다.
  /// 인자: book — 책
  Widget _book(ShelfBook book) {
    final selected = _selected != null && sameReferenceBook(_selected!, book);
    final stored = widget.shelf.where((entry) => sameReferenceBook(entry.book, book)).toList();
    return Semantics(selected: selected, button: true, label: '${book.title}, ${book.author}, 추천 기준으로 선택',
      child: InkWell(onTap: () => setState(() => _selected = book), borderRadius: BorderRadius.circular(10),
        child: Padding(padding: const EdgeInsets.all(6), child: Column(children: [
          Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6), border: Border.all(color: selected ? AppColors.primary : Colors.transparent, width: 2)),
            child: Stack(children: [
              BookCover(title: book.title, url: book.cover, width: 62),
              if (selected) const Positioned(top: 0, right: 0,
                child: Icon(Icons.check_circle, size: 18, color: AppColors.primary)),
            ])),
          const SizedBox(height: 7),
          Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.ink)),
          const SizedBox(height: 4),
          Text(book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: Color(0xFF8A877D))),
          if (stored.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
            child: Text(stored.first.completed ? '다 읽은 책' : '읽는 중', style: const TextStyle(fontSize: 10, color: AppColors.primary))),
        ]))));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: build
  /// 목적: 손잡이·제목, 탭, 검색창, 오류·빈 안내, 책 격자, 더 보기, 아래 고르기
  ///       버튼을 그린다. 키보드가 올라오면 그만큼 위로 올린다.
  @override Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final available = math.max(0.0, media.size.height - media.viewInsets.bottom - media.padding.top - 24);
    final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final books = _searchTab ? _results : widget.shelf.map((entry) => entry.book).toList();
    return Padding(padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(height: math.min(media.size.height * .80, available),
        child: SafeArea(top: false, child: Column(children: [
          Expanded(child: CustomScrollView(controller: _scroll, slivers: [
            SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(22, 12, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(
                  color: const Color(0xFFD5D1C7), borderRadius: BorderRadius.circular(4)))),
                const SizedBox(height: 12),
                Row(children: [const Expanded(child: Text('어떤 책으로 추천받을까요?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.ink))),
                  IconButton(tooltip: '닫기', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, size: 20))]),
                const Text('예전에 읽은 책도, 아직 안 읽은 책도 괜찮아.', style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF8A877D))),
                const SizedBox(height: 16),
                // 내 책장 / 책 검색 탭
                Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(
                  color: const Color(0xFFECE9DE), borderRadius: AppShapes.radiusLarge),
                  child: Row(children: [for (final search in [false, true]) Expanded(child: Semantics(
                    selected: _searchTab == search, child: TextButton(
                      style: TextButton.styleFrom(backgroundColor: _searchTab == search ? Colors.white : Colors.transparent,
                        foregroundColor: AppColors.ink, minimumSize: const Size(0, 40)),
                      onPressed: () => setState(() => _searchTab = search), child: Text(search ? '책 검색' : '내 책장'))))])),
                if (_searchTab) ...[
                  const SizedBox(height: 14),
                  TextField(controller: _query, maxLength: 100, onChanged: _changed,
                    onSubmitted: (_) => _search(), textInputAction: TextInputAction.search,
                    decoration: InputDecoration(hintText: '책 제목이나 작가를 검색해 봐', counterText: '',
                      filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      suffixIcon: IconButton(tooltip: '검색', onPressed: () => _search(), icon: const Icon(Icons.search, color: AppColors.primary)),
                      border: OutlineInputBorder(borderRadius: AppShapes.radiusMedium, borderSide: const BorderSide(color: Color(0xFFDED6C7))))),
                ],
              ]))),
            if (_error != null) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(20),
              child: Column(children: [Text(_error!, style: const TextStyle(color: AppColors.ink)),
                TextButton(onPressed: () => _search(more: _page > 0 && _results.isNotEmpty), child: const Text('다시 검색'))]))),
            if (books.isEmpty && !_busy && _error == null) SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 35), child: Text(_searchTab
                ? _submitted.isEmpty ? '기준으로 삼고 싶은 책을 찾아봐.' : '검색한 책을 찾지 못했어요. 다른 제목으로 찾아볼까요?'
                : '아직 책장이 비어 있어요. 책 검색에서 기준 책을 골라 주세요.',
                textAlign: TextAlign.center, style: const TextStyle(color: AppColors.ink, height: 1.7)))),
            // 책 격자
            SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 16), sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate((_, index) => _book(books[index]), childCount: books.length),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 130,
                mainAxisExtent: 115 + 100 * textScale, crossAxisSpacing: 6, mainAxisSpacing: 8))),
            if (_busy) const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 2)))),
            if (_searchTab && !_busy && !_isEnd && _error == null) SliverToBoxAdapter(child: TextButton(
              onPressed: () => _search(more: true), child: const Text('검색 결과 더 보기'))),
            const SliverToBoxAdapter(child: SizedBox(height: 14)),
          ])),
          Padding(padding: const EdgeInsets.fromLTRB(22, 10, 22, 18), child: SizedBox(width: double.infinity,
            // → 로직 이동: showRecommendationReferencePicker()(고른 책을 돌려주며 닫기)
            child: FilledButton(onPressed: _selected == null || !_owner ? null : () {
              FocusScope.of(context).unfocus(); Navigator.pop(context, _selected);
            }, style: FilledButton.styleFrom(backgroundColor: AppColors.primary, minimumSize: const Size.fromHeight(48)),
              child: const Text('이 책으로 추천받기')))),
        ]))));
  }
}
