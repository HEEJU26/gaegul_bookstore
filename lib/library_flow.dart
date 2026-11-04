import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'kakao_book_api.dart';
import 'shelf_repository.dart';
import 'reading_pages.dart';
import 'library_navigation.dart';
import 'bookmark_completion.dart';
import 'library_home.dart';
import 'home_route_visibility.dart';
import 'app_bottom_bar.dart';
import 'book_entry_scene.dart';
import 'reading_hub.dart';

const _paper = Color(0xFFFAF7F0);
const _ink = Color(0xFF6B553F);
const _sage = Color(0xFF98AA7D);

final _repository = ShelfRepository();
CollectionReference<Map<String, dynamic>> _shelf(String uid) => _repository.books(uid);

Widget _art(String name, {BoxFit fit = BoxFit.contain}) => Image.asset('assets/images/$name.png', fit: fit,
  errorBuilder: (_, __, ___) => name.startsWith('frog')
    ? const Icon(Icons.pets_outlined, size: 72, color: _sage) : const SizedBox.shrink());
Widget _cover(String url, {double width = 74}) => SizedBox(width: width, height: width * 1.42,
  child: url.isEmpty ? const ColoredBox(color: Color(0xFFE4E8D5), child: Icon(Icons.menu_book, color: _sage))
    : Image.network(url.replaceFirst('http://', 'https://'), fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(Icons.menu_book, color: _sage)));

class LibraryShell extends StatefulWidget {
  const LibraryShell({super.key, required this.onLogin, required this.onLogout});
  final Future<void> Function() onLogin, onLogout;
  @override State<LibraryShell> createState() => _LibraryShellState();
}
class _LibraryShellState extends State<LibraryShell> {
  final _nav = GlobalKey<NavigatorState>();
  final _routeObserver = RouteObserver<ModalRoute<dynamic>>();
  final _completions = BookmarkCompletionQueue();
  final _storyPresentation = StoryPresentationController();
  int _tab = 0;
  bool _archiveStories = false;
  int _archiveEntry = 0;
  String? _uid;
  StreamSubscription<User?>? _auth;
  @override void initState() {
    super.initState(); _uid = FirebaseAuth.instance.currentUser?.uid;
    _auth = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (!mounted || u?.uid == _uid) return;
      _completions.clear();
      _nav.currentState?.popUntil((r) => r.isFirst);
      setState(() { _uid = u?.uid; _tab = 0; });
      _rebuild.value++;
    });
  }
  @override void dispose() { _auth?.cancel(); _completions.dispose(); _storyPresentation.dispose(); _rebuild.dispose(); super.dispose(); }
  void _select(int tab, {bool stories = false}) {
    _nav.currentState?.popUntil((r) => r.isFirst);
    setState(() { _tab = tab; _archiveStories = tab == 1 && stories; _archiveEntry++; });
    _rebuild.value++;
  }
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: _paper,
    body: LibraryNavigationScope(onHome: () => _select(0), onRecords: () => _select(1),
      onStories: () => _select(1, stories: true), completions: _completions,
      storyPresentation: _storyPresentation,
      child: NavigatorPopHandler<Object?>(
      onPopWithResult: (_) { _nav.currentState?.maybePop(); },
      child: Navigator(key: _nav, observers: [_routeObserver], onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) =>
        AnimatedBuilder(animation: Listenable.merge([_rebuild]), builder: (context, _) => _root(context)))))),
    bottomNavigationBar: ValueListenableBuilder<bool>(valueListenable: _storyPresentation,
      builder: (_, fullPage, __) => fullPage ? const SizedBox.shrink()
        : AppBottomBar(selectedIndex: _tab, onSelected: _select)),
  );
  final _rebuild = ValueNotifier<int>(0);
  Widget _root(BuildContext context) {
    if (_tab == 2) return ReadingMyPage(key: ValueKey(_uid), uid: _uid,
      onBack: () => _select(0), onLogin: widget.onLogin, onLogout: widget.onLogout,
      onAllStories: () => _select(1, stories: true));
    return ReadingHub(key: ValueKey('hub-$_uid-$_tab-$_archiveEntry'), uid: _uid, archive: _tab == 1, initialArchiveStories: _archiveStories,
      onLogin: () { widget.onLogin(); }, onArchive: () => _select(1), onProfile: () => _select(2),
      onFirstRegister: () {
        final uid = _uid;
        if (uid == null) { widget.onLogin(); return; }
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
          ShelfSearchPage(uid: uid, returnHomeAfterRegister: true)));
      },
      onRegister: () {
        if (_uid == null) { widget.onLogin(); return; }
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ShelfSearchPage(uid: _uid!)));
      },
      onBook: (id) {
        if (_uid == null) return;
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => HubBookDetail(uid: _uid!, bookId: id)));
      });
  }
}

class ShelfHome extends StatelessWidget {
  const ShelfHome({super.key, required this.uid, required this.onLogin,
    required this.completions, required this.active, this.onProfile});
  final String? uid;
  final Future<void> Function() onLogin;
  final BookmarkCompletionQueue completions;
  final bool active;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) => LibraryHomePage(
    uid: uid, queue: completions, active: active,
    onLogin: () { onLogin(); },
    onProfile: onProfile ?? () {},
    onRegister: () {
      if (uid == null) { onLogin(); return; }
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ShelfSearchPage(uid: uid!)));
    },
    onBook: (id) {
      if (uid == null || FirebaseAuth.instance.currentUser?.uid != uid) return;
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ShelfBookPage(uid: uid!, bookId: id)));
    },
    onReview: (book) {
      if (uid == null || FirebaseAuth.instance.currentUser?.uid != book.uid) return;
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
        ReviewWorkspace(uid: book.uid, reviewId: book.reviewId, initialCoverUrl: book.coverUrl)));
    },
  );
}

class ShelfSearchPage extends StatefulWidget {
  const ShelfSearchPage({super.key, required this.uid, this.returnHomeAfterRegister = false});
  final String uid;
  final bool returnHomeAfterRegister;
  @override State<ShelfSearchPage> createState() => _ShelfSearchPageState();
}
class _ShelfSearchPageState extends State<ShelfSearchPage> {
  final _input = TextEditingController();
  final _api = KakaoBookApi();
  final Map<String, KakaoBookPage> _cache = {};
  List<ShelfBook> _books = [];
  List<String> _history = [];
  ShelfBook? _selected;
  bool _busy = false, _searched = false, _isEnd = true;
  int _page = 1, _total = 0;
  String _query = '';
  String? _error;

  String get _historyKey => 'kakao_book_search_history_${widget.uid}';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _input.dispose();
    _api.close();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList(_historyKey) ?? [];
      if (mounted && !_searched) setState(() => _history = history.take(50).toList());
    } catch (_) {
      // 최근 검색을 읽지 못해도 카카오 검색/책 등록은 가능합니다.
    }
  }

  Future<void> _remember(String query) async {
    if (!mounted) return;
    final history = [query, ..._history].take(50).toList();
    setState(() => _history = history);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, history);
    } catch (_) {
      // 개인 기기의 최근 검색 저장 실패는 책 등록을 막지 않습니다.
    }
  }

  Future<void> _search({String? keyword, bool more = false}) async {
    if (_busy) return;
    final query = more ? _query : (keyword ?? _input.text).trim();
    if (query.isEmpty) return;
    final page = more ? _page + 1 : 1;
    if (more && _isEnd) return;
    if (keyword != null) _input.text = keyword;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _searched = true;
      if (!more) {
        _query = query;
        _selected = null;
        _books = [];
        _isEnd = true;
        _total = 0;
      }
    });
    try {
      final cacheKey = '$query/$page';
      final result = _cache[cacheKey] ?? await _api.search(query, page: page);
      if (_cache.length >= 20) _cache.remove(_cache.keys.first);
      _cache[cacheKey] = result;
      if (!mounted) return;
      setState(() {
        final unique = <String, ShelfBook>{
          if (more) for (final book in _books) book.id: book,
          for (final book in result.books) book.id: book,
        };
        _books = unique.values.toList();
        _page = page;
        _total = result.totalCount;
        _isEnd = result.isEnd;
      });
      if (!more) await _remember(query);
    } on BookSearchException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '책 검색에 연결하지 못했어요. 인터넷 연결을 확인해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmBook(ShelfBook book) async {
    final done = await Navigator.push<bool>(context,
      MaterialPageRoute(builder: (_) => ShelfConfirmPage(uid: widget.uid, book: book,
        returnHomeAfterRegister: widget.returnHomeAfterRegister)));
    if (done == true && mounted) Navigator.pop(context);
  }

  Future<void> _manual() async {
    final book = await Navigator.push<ShelfBook>(context,
      MaterialPageRoute(builder: (_) => _ManualBookPage(initialTitle: _input.text.trim())));
    if (book != null && mounted) await _confirmBook(book);
  }

  Widget _beforeSearch() => const SizedBox.expand();

  Widget _results() {
    if (!_searched) return _beforeSearch();
    if (_books.isEmpty) {
      if (_busy || _error != null) return const SizedBox.shrink();
      return const Center(child: Text('검색 결과가 없어요. 제목이나 저자 이름을 바꿔 검색해 주세요.', textAlign: TextAlign.center));
    }
    return ListView.builder(
      itemCount: _books.length + (_isEnd ? 0 : 1),
      itemBuilder: (context, i) {
        if (i == _books.length) {
          return TextButton(onPressed: _busy ? null : () => _search(more: true), child: const Text('검색 결과 더 보기'));
        }
        final book = _books[i];
        final selected = _selected?.id == book.id;
        final details = [book.author, book.publisher].where((s) => s.isNotEmpty).join(' · ');
        return Padding(padding: const EdgeInsets.only(bottom: 12), child: Material(
          color: selected ? const Color(0xFFFAFAFA) : _paper,
          elevation: selected ? 2 : 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: selected ? const Color(0xFFA79F91) : Colors.transparent)),
          child: InkWell(borderRadius: BorderRadius.circular(16),
            onTap: _busy ? null : () => setState(() => _selected = book),
            child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
              _cover(book.cover, width: 46), const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(book.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 5),
                Text(details, style: const TextStyle(fontSize: 11, color: _ink)),
              ])),
            ]))),
        ));
      });
  }

  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: _paper,
    appBar: AppBar(title: const Text('책 등록', style: TextStyle(fontSize: 16, color: _sage)),
      centerTitle: true, backgroundColor: _paper, surfaceTintColor: Colors.transparent),
    body: SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(22), child: Column(children: [
      TextField(controller: _input, maxLength: 100, enabled: !_busy,
        onSubmitted: (_) => _search(), textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: '도서명 또는 저자를 입력해 주세요', counterText: '',
          filled: true, fillColor: const Color(0xFFF0EFEB),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
          suffixIcon: IconButton(onPressed: _busy ? null : () => _search(),
            tooltip: '책 검색', icon: const Icon(Icons.search, size: 20)))),
      const SizedBox(height: 16),
      if (_busy) const LinearProgressIndicator(color: _sage),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
      if (_books.isNotEmpty) Align(alignment: Alignment.centerLeft,
        child: Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(
          '검색 결과 $_total권 · 등록할 책을 골라 주세요', style: const TextStyle(fontSize: 11, color: _ink)))),
      Expanded(child: _results()),
      if (_searched) TextButton(onPressed: _busy ? null : _manual, child: const Text('찾는 책이 없나요? 직접 등록하기')),
      const Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 10, color: _ink)),
      const SizedBox(height: 8),
      if (_searched) SizedBox(width: double.infinity, child: FilledButton(
        onPressed: _selected == null || _busy ? null : () => _confirmBook(_selected!),
        style: FilledButton.styleFrom(backgroundColor: _sage, minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: const Text('등록하기'))),
    ]))),
  );
}

class ShelfConfirmPage extends StatefulWidget {
  const ShelfConfirmPage({super.key, required this.uid, required this.book,
    this.returnHomeAfterRegister = false});
  final String uid; final ShelfBook book;
  final bool returnHomeAfterRegister;
  @override State<ShelfConfirmPage> createState() => _ShelfConfirmPageState();
}
class _ShelfConfirmPageState extends State<ShelfConfirmPage> {
  bool _busy = false, _done = false;
  String? _error;
  bool _alreadyRegistered = false;
  @override void initState() { super.initState(); _register(); }
  void _home() {
    final navigation = LibraryNavigationScope.maybeOf(context);
    if (navigation != null) { navigation.open(LibraryDestination.home); }
    else { Navigator.pop(context, true); }
  }
  Future<void> _register() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final created = await _repository.register(widget.uid, widget.book);
      if (mounted) setState(() { _done = true; _alreadyRegistered = !created; });
    } catch (e) {
      if (mounted) setState(() => _error = '책 등록: ${ReadingApi.error(e)}');
    } finally { if (mounted) setState(() => _busy = false); }
    if (mounted && _done && widget.returnHomeAfterRegister) {
      // Wait until PopScope sees the completed write before leaving this route.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid &&
            ModalRoute.of(context)?.isCurrent == true) _home();
      });
    }
  }
  @override Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(backgroundColor: _paper,
      appBar: AppBar(title: const Text('책 등록', style: TextStyle(fontSize: 15, color: _sage)),
        centerTitle: true, backgroundColor: _paper, surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: !_busy),
      body: ListView(padding: const EdgeInsets.fromLTRB(26, 48, 26, 24), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(width: 55, height: 72, child: _art('frog_reading')),
          const SizedBox(width: 12),
          Expanded(child: Container(padding: const EdgeInsets.all(19),
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFA99D8E)),
              borderRadius: BorderRadius.circular(27)),
            child: Text(_done
              ? (_alreadyRegistered ? '이미 내 서재에 있는 책이야!\n읽던 이야기를 이어가 볼까?'
                : '「${widget.book.title}」를 서재에 담았어!\n다 읽으면 이야기해 줘')
              : (_busy ? '책을 서재에 담고 있어…' : '책을 담지 못했어. 다시 해 볼까?'),
              textAlign: TextAlign.center, style: const TextStyle(color: _ink, height: 1.5)))),
        ]),
        const SizedBox(height: 35),
        Center(child: _cover(widget.book.cover, width: 120)),
        const SizedBox(height: 16),
        Text(widget.book.title, textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 9),
        Text([widget.book.author, widget.book.publisher].where((v) => v.isNotEmpty).join(' · '),
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: _ink)),
        const SizedBox(height: 30),
        if (_busy) const Center(child: CircularProgressIndicator(color: _sage)),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
        if (!_busy) Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 8, children: [
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('다시 고르기')),
          FilledButton(onPressed: _done ? _home : _register,
            style: FilledButton.styleFrom(backgroundColor: _sage),
            child: Text(_done ? '서재로 가기' : '다시 등록하기')),
        ]),
      ])));
}

class ShelfBookPage extends StatefulWidget {
  const ShelfBookPage({super.key, required this.uid, required this.bookId});
  final String uid, bookId;
  @override State<ShelfBookPage> createState() => _ShelfBookPageState();
}
class _ShelfBookPageState extends State<ShelfBookPage> {
  bool _busy = false; String? _error;
  Future<void> _finish() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    var stage = '완독 저장';
    try {
      final book = await _repository.complete(widget.uid, widget.bookId);
      if (!mounted) return;
      stage = '대화 기록 준비';
      final reviewId = book['reviewId'] as String;
      // start는 기존 기록이 있으면 그대로 재사용합니다. AI는 답장을 보낼 때 호출합니다.
      await ReadingApi.call({'action': 'start', 'reviewId': reviewId,
        'requestId': reviewId, 'bookTitle': book['title'], 'author': book['author']});
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        throw StateError('로그인 계정이 바뀌었어요. 홈에서 다시 열어 주세요.');
      }
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
        ReviewWorkspace(uid: widget.uid, reviewId: reviewId, initialCoverUrl: book['cover'] as String? ?? '')));
    } catch (e) { if (mounted) setState(() => _error = '$stage: ${ReadingApi.error(e)}'); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  void _later() {
    final navigation = LibraryNavigationScope.maybeOf(context);
    if (navigation != null) { navigation.open(LibraryDestination.home); }
    else { Navigator.maybePop(context); }
  }
  @override Widget build(BuildContext context) => HubBookDetail(uid: widget.uid, bookId: widget.bookId);
}

class _ManualBookPage extends StatefulWidget {
  const _ManualBookPage({required this.initialTitle});
  final String initialTitle;
  @override State<_ManualBookPage> createState() => _ManualBookPageState();
}
class _ManualBookPageState extends State<_ManualBookPage> {
  late final _title = TextEditingController(text: widget.initialTitle);
  final _author = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override void dispose() { _title.dispose(); _author.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: _paper,
    appBar: AppBar(title: const Text('책 직접 등록'), backgroundColor: _paper),
    body: Form(key: _form, child: ListView(padding: const EdgeInsets.all(24), children: [
      const Text('검색에 없는 책도 내 서재에 담을 수 있어요.'), const SizedBox(height: 24),
      TextFormField(controller: _title, maxLength: 150, decoration: const InputDecoration(labelText: '책 제목'),
        validator: (v) => v == null || v.trim().isEmpty ? '책 제목을 입력해 주세요.' : null),
      TextFormField(controller: _author, maxLength: 100, decoration: const InputDecoration(labelText: '저자 (선택)')),
      const SizedBox(height: 24), FilledButton(onPressed: () {
        if (!_form.currentState!.validate()) return;
        final title = _title.text.trim(); final author = _author.text.trim();
        Navigator.pop(context, ShelfBook(id: 'manual:$title|$author', title: title, author: author, cover: '', publisher: '직접 등록'));
      }, child: const Text('이 책 선택')),
    ])));
}
