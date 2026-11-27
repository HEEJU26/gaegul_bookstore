import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/widgets/app_artwork.dart';
import '../../core/widgets/book_cover.dart';
import '../../core/data/reading_history.dart';
import 'record_archive_model.dart';

const _background = Color(0xFFFAF7F0);
const _text = Color(0xFF494A40);
const _green = Color(0xFF8D9F70);

/// Firebase 조회와 분리한 기록보관소 화면입니다.
/// 검색은 전달받은 본인 기록에서만 처리합니다.
class StoryArchiveView extends StatefulWidget {
  const StoryArchiveView({super.key, required this.history, required this.onOpen,
    required this.onBack, this.displayName = '', this.loading = false,
    this.error, this.notice, this.onRetry, this.signedIn = true, this.onLogin});

  final ReadingHistory history;
  final ValueChanged<ArchiveEntry> onOpen;
  final VoidCallback onBack;
  final String displayName;
  final bool loading, signedIn;
  final String? error, notice;
  final VoidCallback? onRetry, onLogin;

  @override
  State<StoryArchiveView> createState() => _StoryArchiveViewState();
}

class _StoryArchiveViewState extends State<StoryArchiveView> {
  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  late List<ArchiveEntry> _entries;
  ArchiveFilter _filter = ArchiveFilter.all;
  bool _searching = false;
  List<String> _recent = [];
  String? _historyUid;
  StreamSubscription<User?>? _historyAuth;
  int _loadVersion = 0;
  bool _historyLoading = true;

  Future<void> _loadRecent() async {
    final version = ++_loadVersion;
    final uid = widget.signedIn ? FirebaseAuth.instance.currentUser?.uid : null;
    if (mounted) setState(() { _historyUid = uid; _recent = []; _historyLoading = true; });
    try {
      final rows = uid == null ? <String>[] : await _ArchiveSearchHistory.read(uid);
      if (mounted && version == _loadVersion) setState(() { _recent = rows; _historyLoading = false; });
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _historyLoading = false);
    }
  }
  Future<void> _rememberQuery(String query, {bool remove = false}) async {
    final uid = _historyUid;
    final text = query.trim();
    if (uid == null || !widget.signedIn || FirebaseAuth.instance.currentUser?.uid != uid || text.isEmpty) return;
    try {
      final rows = await _ArchiveSearchHistory.change(uid, text, remove: remove);
      if (mounted && uid == _historyUid && FirebaseAuth.instance.currentUser?.uid == uid) {
        setState(() => _recent = rows);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('검색 기록을 저장하지 못했어요. 검색은 계속 이용할 수 있어요.')));
      }
    }
  }
  void _submitSearch([String? recent]) {
    if (recent != null) {
      _query.value = TextEditingValue(text: recent,
      selection: TextSelection.collapsed(offset: recent.length));
    }
    _searchFocus.unfocus();
    _queryChanged(_query.text);
    unawaited(_rememberQuery(_query.text));
  }
  Widget _recentSearches() => Padding(padding: const EdgeInsets.fromLTRB(24, 4, 16, 20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('최근 검색 기록', style: TextStyle(fontSize: 12, color: Color(0xFF92938B))),
      const SizedBox(height: 10),
      if (_historyLoading) const Padding(padding: EdgeInsets.all(12),
        child: Text('검색 기록 불러오는 중…', style: TextStyle(fontSize: 12, color: _text)))
      else if (_recent.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 14),
        child: Text('최근 검색 기록이 없어요.', style: TextStyle(fontSize: 12, color: Color(0xFF92938B))))
      else for (final query in _recent) Row(children: [
        Expanded(child: InkWell(onTap: () => _submitSearch(query),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Row(children: [
            const Icon(Icons.history, size: 17, color: Color(0xFF92938B)),
            const SizedBox(width: 18),
            Expanded(child: Text(query, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: _text))),
          ])))),
        IconButton(tooltip: '$query 검색 기록 삭제',
          onPressed: () => _rememberQuery(query, remove: true),
          icon: const Icon(Icons.close, size: 17, color: Color(0xFF92938B))),
      ]),
    ]));

  @override
  void initState() {
    super.initState();
    _entries = archiveEntries(widget.history);
    _loadRecent();
    _historyAuth = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted || user?.uid == _historyUid) return;
      _query.clear();
      _loadRecent();
    });
  }

  @override
  void didUpdateWidget(covariant StoryArchiveView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.history != widget.history) _entries = archiveEntries(widget.history);
    if (oldWidget.signedIn != widget.signedIn) _loadRecent();
  }

  @override
  void dispose() {
    _historyAuth?.cancel();
    _query.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openSearch() {
    _scrollTop();
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searching) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    _searchFocus.unfocus();
    _query.clear();
    _scrollTop();
    setState(() => _searching = false);
  }

  void _queryChanged(String value) {
    _scrollTop();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final results = filterArchive(_entries,
      filter: _searching ? ArchiveFilter.all : _filter,
      query: _searching ? _query.text : '');
    return PopScope<void>(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searching) _closeSearch();
      },
      child: Material(color: _background,
        child: SafeArea(bottom: false, child: Column(children: [
          _header(),
          Expanded(child: CustomScrollView(controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (_searching) SliverToBoxAdapter(child: _searchBar())
              else ...[
                SliverToBoxAdapter(child: _greeting()),
                SliverToBoxAdapter(child: _filters()),
              ],
              if (widget.notice != null && widget.error == null)
                SliverToBoxAdapter(child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                  child: Text(widget.notice!, style: const TextStyle(
                    fontSize: 12, color: _text, height: 1.5)))),
              ..._content(results),
            ],
          )),
        ])),
      ),
    );
  }

  Widget _header() => SizedBox(height: 58, child: Row(children: [
    const SizedBox(width: 6),
    IconButton(key: const ValueKey('archive-back'),
      tooltip: _searching ? '검색 닫기' : '홈으로',
      onPressed: _searching ? _closeSearch : widget.onBack,
      icon: const Icon(Icons.chevron_left, size: 27, color: _text)),
    const Expanded(child: Text('기록 보관소', textAlign: TextAlign.center,
      style: TextStyle(fontSize: 15, letterSpacing: 1.2,
        fontWeight: FontWeight.w500, color: _green))),
    if (!_searching) IconButton(key: const ValueKey('archive-search-open'),
      tooltip: '내 이야기 검색', onPressed: widget.signedIn ? _openSearch : null,
      icon: const Icon(Icons.search, size: 23, color: _text))
    else const SizedBox(width: 48),
    const SizedBox(width: 6),
  ]));

  Widget _greeting() {
    final name = widget.displayName.trim();
    return Padding(padding: const EdgeInsets.fromLTRB(24, 12, 22, 12),
      child: Row(children: [
        Expanded(child: Text.rich(TextSpan(children: [
          const TextSpan(text: '지금까지,\n'),
          TextSpan(text: name.isEmpty ? '내가' : '$name님이',
            style: const TextStyle(color: _green, fontWeight: FontWeight.w700)),
          const TextSpan(text: ' 읽은 책들이에요.'),
        ]), style: const TextStyle(fontSize: 14, height: 1.5,
          fontWeight: FontWeight.w500, color: _text))),
        const SizedBox(width: 12),
        OptionalArtwork(paths: const [AppArtwork.archiveFrog, AppArtwork.readingFrog],
          width: 108, height: 100,
          fallback: const Icon(Icons.auto_stories_outlined, size: 64, color: _green)),
      ]));
  }

  Widget _filters() => Padding(padding: const EdgeInsets.symmetric(horizontal: 18),
    child: DecoratedBox(decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFEAE7E0), width: 2))),
      child: Row(children: ArchiveFilter.values.map((filter) {
        final selected = _filter == filter;
        final label = switch (filter) {
          ArchiveFilter.all => '전체',
          ArchiveFilter.reviews => '독후감',
          ArchiveFilter.unwritten => '미작성',
        };
        return Expanded(child: Semantics(selected: selected, button: true, label: label,
          onTap: () { _scrollTop(); setState(() => _filter = filter); },
          child: ExcludeSemantics(child: InkWell(
            key: ValueKey('archive-filter-${filter.name}'),
            onTap: () { _scrollTop(); setState(() => _filter = filter); },
            child: Container(padding: const EdgeInsets.symmetric(vertical: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border(bottom: BorderSide(
                width: 2, color: selected ? const Color(0xFFAAA9A0) : Colors.transparent))),
              child: Text(label, style: TextStyle(fontSize: 12, color: _text,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400)),
            ),
          )),
        ));
      }).toList()),
    ));

  Widget _searchBar() => Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
    child: TextField(key: const ValueKey('archive-search-field'),
      controller: _query, focusNode: _searchFocus,
      textInputAction: TextInputAction.search, maxLength: 200,
      onChanged: _queryChanged, onSubmitted: (_) => _submitSearch(),
      style: const TextStyle(fontSize: 13, color: _text), cursorColor: _green,
      decoration: InputDecoration(hintText: '책 제목이나 내가 쓴 이야기를 검색해요',
        hintStyle: const TextStyle(color: Color(0xFF989992), fontSize: 12),
        counterText: '', filled: true, fillColor: const Color(0xFFEFEEEB),
        contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: Color(0xFFB7C39F))),
        suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_query.text.isNotEmpty) IconButton(tooltip: '검색어 지우기',
            icon: const Icon(Icons.close, size: 18, color: _text),
            onPressed: () { _query.clear(); _queryChanged(''); _searchFocus.requestFocus(); }),
          IconButton(tooltip: '검색', onPressed: () => _submitSearch(),
            icon: const Icon(Icons.search, size: 20, color: _text)),
        ]),
      ),
    ));

  List<Widget> _content(List<ArchiveEntry> results) {
    if (!widget.signedIn) {
      return [_message('로그인하면 내 이야기를 모아 볼 수 있어요.',
      action: widget.onLogin, actionLabel: '로그인하기')];
    }
    if (widget.error != null) {
      return [_message(widget.error!,
      action: widget.onRetry, actionLabel: '다시 불러오기')];
    }
    if (widget.loading) {
      return [const SliverFillRemaining(hasScrollBody: false,
      child: Center(child: CircularProgressIndicator(color: _green)))];
    }
    // 검색어가 없으면 계정별 최근 검색 기록을 표시합니다.
    if (_searching && _query.text.trim().isEmpty) {
      return [SliverToBoxAdapter(child: _recentSearches())];
    }
    if (results.isEmpty) {
      final message = _searching ? '검색한 이야기가 없어요.\n다른 단어로 찾아보세요.'
        : switch (_filter) {
          ArchiveFilter.all => '아직 등록한 책이 없어요.\n홈에서 첫 책을 등록해 보세요.',
          ArchiveFilter.reviews => '완성한 독후감이 아직 없어요.\n개굴이와 나눈 이야기를 저장해 보세요.',
          ArchiveFilter.unwritten => '아직 이야기를 쓰지 않은 완독 책이 없어요.',
        };
      return [_message(message)];
    }
    return [SliverPadding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
      sliver: SliverList(delegate: SliverChildBuilderDelegate((context, index) {
        final entry = results[index];
        return Padding(padding: const EdgeInsets.only(bottom: 10),
          child: _ArchiveCard(key: ValueKey(entry.id), entry: entry,
            onTap: () {
              _searchFocus.unfocus();
              if (_searching) unawaited(_rememberQuery(_query.text));
              widget.onOpen(entry);
            }));
      }, childCount: results.length)),
    )];
  }

  Widget _message(String text, {VoidCallback? action, String actionLabel = ''}) =>
    SliverFillRemaining(hasScrollBody: false, child: Center(child: Padding(
      padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min,
        children: [Text(text, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, height: 1.7, color: _text)),
          if (action != null) ...[const SizedBox(height: 16),
            TextButton(onPressed: action, child: Text(actionLabel))],
        ]),
    )));
}

class _ArchiveCard extends StatelessWidget {
  const _ArchiveCard({super.key, required this.entry, required this.onTap});
  final ArchiveEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final metadata = [entry.author, entry.publisher].where((v) => v.isNotEmpty).join(' / ');
    return Semantics(button: true,
      label: '${entry.title}, ${entry.readingLabel}${entry.hasReview ? ', 독후감 보기' : ''}',
      child: Material(color: const Color(0xFFFFFDFA),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFECE4D6))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            BookCover(title: entry.title, url: entry.cover, width: 46),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(entry.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, height: 1.45,
                  fontWeight: FontWeight.w600, color: _text)),
              if (metadata.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(metadata, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, height: 1.45, color: Color(0xFF99978E))),
              ],
              const SizedBox(height: 8),
              Container(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
                decoration: BoxDecoration(
                  color: entry.finishedReading ? const Color(0xFF9BAB7E) : const Color(0xFFE7BDBD),
                  borderRadius: BorderRadius.circular(20)),
                child: Text(entry.readingLabel,
                  style: TextStyle(fontSize: 10, height: 1.2,
                    color: entry.finishedReading ? Colors.white : const Color(0xFF785B58)))),
              if (entry.writingHint.isNotEmpty) ...[
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerRight,
                  child: Text(entry.writingHint, textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 9, height: 1.4, color: Color(0xFF9C988E)))),
              ],
            ])),
            if (entry.hasReview) ...[const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: Color(0xFF877B69), size: 22)],
          ]),
        )),
      ),
    );
  }
}

/// 기기 내 계정별 검색 기록. 연속 삭제/검색 요청을 순서대로 저장합니다.
class _ArchiveSearchHistory {
  static Future<void> _tail = Future<void>.value();
  static Future<List<String>> _run(String uid,
      List<String> Function(List<String>)? change) {
    final result = _tail.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final key = 'archive_story_search_history_$uid';
      var rows = (prefs.getStringList(key) ?? []).where((s) => s.trim().isNotEmpty).take(10).toList();
      if (change != null) {
        // 탈퇴/계정 변경 뒤 대기 중인 저장 요청이 기록을 되살리지 않도록 합니다.
        if (FirebaseAuth.instance.currentUser?.uid != uid) return <String>[];
        rows = change(rows);
        if (!await prefs.setStringList(key, rows)) throw StateError('검색 기록 저장 실패');
      }
      return rows;
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
  static Future<List<String>> read(String uid) => _run(uid, null);
  static Future<List<String>> change(String uid, String query, {required bool remove}) =>
    _run(uid, (rows) {
      final rest = rows.where((s) => s.toLowerCase() != query.toLowerCase());
      return (remove ? rest : [query, ...rest]).take(10).toList();
    });
}
