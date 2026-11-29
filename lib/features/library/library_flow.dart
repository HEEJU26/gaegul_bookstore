import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'kakao_book_api.dart';
import 'shelf_repository.dart';
import '../conversation/reading_pages.dart';
import '../../app/library_navigation.dart';
import '../../app/app_bottom_bar.dart';
import '../home/reading_hub.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 변수: _repository
/// 목적: 책 등록 확인 화면이 쓰는 서재 저장소.
final _repository = ShelfRepository();

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 함수: _art
/// 목적: `assets/images/{name}.png` 그림을 그린다. 개굴이 그림이 없으면
///       아이콘, 그 밖의 그림이 없으면 빈칸으로 대신한다.
/// 인자: name — 확장자 뺀 파일 이름
///       fit — 맞춤 방식
Widget _art(String name, {BoxFit fit = BoxFit.contain}) => Image.asset('assets/images/$name.png', fit: fit,
  errorBuilder: (_, _, _) => name.startsWith('frog')
    ? const Icon(Icons.pets_outlined, size: 72, color: AppColors.sage) : const SizedBox.shrink());

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 함수: _cover
/// 목적: 책 표지를 그린다. 주소가 없거나 읽지 못하면 책 아이콘으로 대신한다.
/// 인자: url — 표지 주소
///       width — 너비(논리 픽셀). 높이는 너비의 1.42배
Widget _cover(String url, {double width = 74}) => SizedBox(width: width, height: width * 1.42,
  child: url.isEmpty ? const ColoredBox(color: Color(0xFFE4E8D5), child: Icon(Icons.menu_book, color: AppColors.sage))
    : Image.network(url.replaceFirst('http://', 'https://'), fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Icon(Icons.menu_book, color: AppColors.sage)));

/// 작성: 기존 개발팀
/// 클래스: LibraryShell
/// 목적: 로그인·가입을 마친 뒤의 앱 본 화면 틀.
///       - 하단 탭(홈·기록 보관소·마이페이지)을 그리고 탭 전환을 맡는다
///       - 안쪽 화면은 자체 Navigator에 쌓아 하단 탭을 유지한다
///       - 안쪽 화면에 탭 전환 연결점(`LibraryNavigationScope`)을 준다
///       - 로그인 계정이 바뀌면 쌓인 화면을 비우고 홈으로 돌아간다
class LibraryShell extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: LibraryShell
  /// 목적: 앱 셸을 만든다.
  /// 인자: onLogin — 로그인이 필요할 때 부른다(`HomePage`부터 다시 시작)
  ///       onLogout — 로그아웃할 때 부른다
  const LibraryShell({super.key, required this.onLogin, required this.onLogout});
  final Future<void> Function() onLogin, onLogout;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 탭·Navigator 상태를 가진 `_LibraryShellState`를 만든다.
  @override State<LibraryShell> createState() => _LibraryShellState();
}

/// 작성: 기존 개발팀
/// 클래스: _LibraryShellState
/// 목적: 선택된 탭, 안쪽 Navigator, 로그인 상태 구독을 관리한다.
class _LibraryShellState extends State<LibraryShell> {
  /// 안쪽 화면을 쌓는 Navigator 열쇠
  final _nav = GlobalKey<NavigatorState>();

  /// 안쪽 Navigator의 화면 전환 관찰자
  final _routeObserver = RouteObserver<ModalRoute<dynamic>>();

  /// 이야기 화면의 전체 화면(하단 탭 숨김) 요청 모음
  final _storyPresentation = StoryPresentationController();

  /// 선택된 탭(0 홈, 1 기록 보관소, 2 마이페이지)
  int _tab = 0;

  /// 기록 보관소를 이야기 탭으로 열지 여부
  bool _archiveStories = false;

  /// 탭을 누를 때마다 늘려 홈·보관소 화면을 새로 만든다
  int _archiveEntry = 0;

  /// 지금 로그인한 사용자 id. 로그아웃이면 null
  String? _uid;

  /// 로그인 상태 구독
  StreamSubscription<User?>? _auth;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:30 · 박건준
  /// 함수: initState
  /// 목적: 로그인 상태를 구독한다. 계정이 바뀌면 쌓인 화면을 비우고 홈
  ///       탭으로 돌아간다.
  @override void initState() {
    super.initState(); _uid = FirebaseAuth.instance.currentUser?.uid;
    _auth = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (!mounted || u?.uid == _uid) return;
      _nav.currentState?.popUntil((r) => r.isFirst);
      setState(() { _uid = u?.uid; _tab = 0; });
      _rebuild.value++;
    });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:30 · 박건준
  /// 함수: dispose
  /// 목적: 구독과 제어기들을 정리한다.
  @override void dispose() { _auth?.cancel(); _storyPresentation.dispose(); _rebuild.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _select
  /// 목적: 탭을 바꾼다. 안쪽 화면을 첫 화면까지 닫고 새 탭 화면을 그린다.
  /// 인자: tab — 바꿀 탭 번호
  ///       stories — 기록 보관소를 이야기 탭으로 열면 true
  void _select(int tab, {bool stories = false}) {
    _nav.currentState?.popUntil((r) => r.isFirst);
    setState(() { _tab = tab; _archiveStories = tab == 1 && stories; _archiveEntry++; });
    _rebuild.value++;
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 탭 전환 연결점 아래 안쪽 Navigator를 두고, 이야기 전체 화면이
  ///       아닐 때만 하단 탭을 그린다. 뒤로 가기는 안쪽 Navigator부터 닫는다.
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: AppColors.background,
    body: LibraryNavigationScope(onHome: () => _select(0), onRecords: () => _select(1),
      onStories: () => _select(1, stories: true),
      storyPresentation: _storyPresentation,
      child: NavigatorPopHandler<Object?>(
      onPopWithResult: (_) { _nav.currentState?.maybePop(); },
      child: Navigator(key: _nav, observers: [_routeObserver], onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) =>
        AnimatedBuilder(animation: Listenable.merge([_rebuild]), builder: (context, _) => _root(context)))))),
    // 이야기 화면이 전체 화면을 원하면 하단 탭을 숨긴다
    bottomNavigationBar: ValueListenableBuilder<bool>(valueListenable: _storyPresentation,
      builder: (_, fullPage, _) => fullPage ? const SizedBox.shrink()
        : AppBottomBar(selectedIndex: _tab, onSelected: _select)),
  );

  /// 바꿀 때마다 안쪽 첫 화면(`_root`)을 다시 그리는 신호
  final _rebuild = ValueNotifier<int>(0);

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:34 · 박건준
  /// 함수: _root
  /// 목적: 선택된 탭의 첫 화면을 만든다. 마이페이지는 `ReadingMyPage`, 홈과
  ///       기록 보관소는 `ReadingHub`(보관소는 `archive: true`)다.
  /// 인자: context — 안쪽 Navigator 아래 위치
  /// 반환: 탭 첫 화면
  Widget _root(BuildContext context) {
    if (_tab == 2) {
      // → 로직 이동: ReadingMyPage()
      return ReadingMyPage(key: ValueKey(_uid), uid: _uid,
      onLogin: widget.onLogin, onLogout: widget.onLogout,
      onAllStories: () => _select(1, stories: true));
    }
    // → 로직 이동: ReadingHub()
    return ReadingHub(key: ValueKey('hub-$_uid-$_tab-$_archiveEntry'), uid: _uid, archive: _tab == 1, initialArchiveStories: _archiveStories,
      onLogin: () { widget.onLogin(); }, onArchive: () => _select(1), onProfile: () => _select(2),
      onFirstRegister: () {
        final uid = _uid;
        if (uid == null) { widget.onLogin(); return; }
        // → 로직 이동: ShelfSearchPage()
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
          ShelfSearchPage(uid: uid, returnHomeAfterRegister: true)));
      },
      onRegister: () {
        if (_uid == null) { widget.onLogin(); return; }
        // → 로직 이동: ShelfSearchPage()
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ShelfSearchPage(uid: _uid!)));
      },
      onBook: (id) {
        if (_uid == null) return;
        // → 로직 이동: HubBookDetail()
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => HubBookDetail(uid: _uid!, bookId: id)));
      });
  }
}

/// 작성: 기존 개발팀
/// 클래스: ShelfSearchPage
/// 목적: 책 등록 화면. 카카오로 책을 검색해 한 권을 고르고 등록 확인 화면으로
///       넘긴다. 검색에 없는 책은 직접 등록 화면으로 넘긴다. 최근 검색어는
///       기기에만 저장한다.
class ShelfSearchPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ShelfSearchPage
  /// 목적: 책 등록 화면을 만든다.
  /// 인자: uid — 책을 등록할 사용자 id
  ///       returnHomeAfterRegister — 등록을 마치면 바로 홈 탭으로 돌아가면 true
  ///       (첫 책 등록)
  const ShelfSearchPage({super.key, required this.uid, this.returnHomeAfterRegister = false});
  final String uid;
  final bool returnHomeAfterRegister;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 검색 상태를 가진 `_ShelfSearchPageState`를 만든다.
  @override State<ShelfSearchPage> createState() => _ShelfSearchPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _ShelfSearchPageState
/// 목적: 검색어, 검색 결과(쪽 단위 이어 보기), 고른 책, 최근 검색어를
///       관리한다.
class _ShelfSearchPageState extends State<ShelfSearchPage> {
  /// 검색어 입력칸
  final _input = TextEditingController();

  /// 카카오 책 검색 클라이언트
  final _api = KakaoBookApi();

  /// 같은 검색어·쪽 결과 캐시(최대 20개, 오래된 것부터 버린다)
  final Map<String, KakaoBookPage> _cache = {};

  /// 지금까지 받은 검색 결과(같은 책은 하나만)
  List<ShelfBook> _books = [];

  /// 최근 검색어(최대 50개, 최근순)
  List<String> _history = [];

  /// 등록할 책으로 고른 책
  ShelfBook? _selected;

  /// `_busy`: 검색 중. `_searched`: 한 번이라도 검색했다. `_isEnd`: 더 볼 쪽이
  /// 없다
  bool _busy = false, _searched = false, _isEnd = true;

  /// `_page`: 마지막으로 받은 쪽. `_total`: 전체 검색 결과 수
  int _page = 1, _total = 0;

  /// 지금 결과의 검색어. 더 보기에 쓴다
  String _query = '';

  /// 마지막 검색 오류 문구
  String? _error;

  /// 작성: 기존 개발팀
  /// 함수: _historyKey
  /// 목적: 최근 검색어를 기기에 저장할 열쇠. 사용자마다 따로 둔다.
  String get _historyKey => 'kakao_book_search_history_${widget.uid}';

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 화면을 열면 최근 검색어를 읽는다.
  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 입력칸과 검색 연결을 정리한다.
  @override
  void dispose() {
    _input.dispose();
    _api.close();
    super.dispose();
  }

  /// 작성: 기존 개발팀
  /// 함수: _loadHistory
  /// 목적: 기기에 저장된 최근 검색어를 읽는다. 이미 검색을 시작했으면 덮어쓰지
  ///       않는다.
  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList(_historyKey) ?? [];
      if (mounted && !_searched) setState(() => _history = history.take(50).toList());
    } catch (_) {
    // 최근 검색을 읽지 못해도 카카오 검색과 책 등록은 할 수 있다
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _remember
  /// 목적: 검색어를 최근 검색어 맨 앞에 넣고 기기에 저장한다(최대 50개).
  /// 인자: query — 검색어
  Future<void> _remember(String query) async {
    if (!mounted) return;
    final history = [query, ..._history].take(50).toList();
    setState(() => _history = history);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, history);
    } catch (_) {
    // 기기의 최근 검색 저장 실패는 책 등록을 막지 않는다
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _search
  /// 목적: 카카오에서 책을 검색한다. 새 검색은 결과를 비우고 1쪽부터, 더
  ///       보기는 같은 검색어의 다음 쪽을 이어 붙인다.
  /// 인자: keyword — 최근 검색어를 눌렀을 때의 검색어. null이면 입력칸 글
  ///       more — 다음 쪽 더 보기면 true
  /// 반환: 없음. 실패하면 `_error`에 문구를 채운다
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
      // → 외부 API: 카카오 책 검색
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

  /// 작성: 기존 개발팀
  /// 함수: _confirmBook
  /// 목적: 등록 확인 화면을 열고, 등록을 마치고 돌아오면 이 화면도 닫는다.
  /// 인자: book — 등록할 책
  Future<void> _confirmBook(ShelfBook book) async {
    // → 로직 이동: ShelfConfirmPage()
    final done = await Navigator.push<bool>(context,
      MaterialPageRoute(builder: (_) => ShelfConfirmPage(uid: widget.uid, book: book,
        returnHomeAfterRegister: widget.returnHomeAfterRegister)));
    if (done == true && mounted) Navigator.pop(context);
  }

  /// 작성: 기존 개발팀
  /// 함수: _manual
  /// 목적: 직접 등록 화면을 열고, 입력한 책이 있으면 등록 확인으로 넘긴다.
  Future<void> _manual() async {
    // → 로직 이동: _ManualBookPage()
    final book = await Navigator.push<ShelfBook>(context,
      MaterialPageRoute(builder: (_) => _ManualBookPage(initialTitle: _input.text.trim())));
    if (book != null && mounted) await _confirmBook(book);
  }

  /// 작성: 기존 개발팀
  /// 함수: _beforeSearch
  /// 목적: 검색 전 빈 영역.
  Widget _beforeSearch() => const SizedBox.expand();

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _results
  /// 목적: 검색 결과 목록을 그린다. 결과가 더 있으면 끝에 더 보기 버튼을 둔다.
  /// 반환: 검색 전 빈칸, 결과 없음 안내, 또는 결과 목록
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
        // 책 한 권: 표지, 제목, 저자·출판사. 누르면 등록할 책으로 고른다
        return Padding(padding: const EdgeInsets.only(bottom: 12), child: Material(
          color: selected ? const Color(0xFFFAFAFA) : AppColors.background,
          elevation: selected ? 2 : 0,
          shape: RoundedRectangleBorder(borderRadius: AppShapes.radiusMedium,
            side: BorderSide(color: selected ? const Color(0xFFA79F91) : Colors.transparent)),
          child: InkWell(borderRadius: AppShapes.radiusMedium,
            onTap: _busy ? null : () => setState(() => _selected = book),
            child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
              _cover(book.cover, width: 46), const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(book.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 5),
                Text(details, style: const TextStyle(fontSize: 11, color: AppColors.inkBrown)),
              ])),
            ]))),
        ));
      });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 검색창, 진행 표시·오류, 결과 목록, 직접 등록·등록하기 버튼을 그린다.
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: AppColors.background,
    appBar: AppBar(title: const Text('책 등록', style: TextStyle(fontSize: 16, color: AppColors.sage)),
      centerTitle: true, backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent),
    body: SafeArea(top: false, child: Padding(padding: const EdgeInsets.all(22), child: Column(children: [
      // 검색창
      TextField(controller: _input, maxLength: 100, enabled: !_busy,
        onSubmitted: (_) => _search(), textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: '도서명 또는 저자를 입력해 주세요', counterText: '',
          filled: true, fillColor: const Color(0xFFF0EFEB),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: OutlineInputBorder(borderRadius: AppShapes.radiusLarge, borderSide: BorderSide.none),
          suffixIcon: IconButton(onPressed: _busy ? null : () => _search(),
            tooltip: '책 검색', icon: const Icon(Icons.search, size: 20)))),
      const SizedBox(height: 16),
      if (_busy) const LinearProgressIndicator(color: AppColors.sage),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
      if (_books.isNotEmpty) Align(alignment: Alignment.centerLeft,
        child: Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(
          '검색 결과 $_total권 · 등록할 책을 골라 주세요', style: const TextStyle(fontSize: 11, color: AppColors.inkBrown)))),
      Expanded(child: _results()),
      if (_searched) TextButton(onPressed: _busy ? null : _manual, child: const Text('찾는 책이 없나요? 직접 등록하기')),
      // 카카오 책 검색 출처 표시
      const Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 10, color: AppColors.inkBrown)),
      const SizedBox(height: 8),
      if (_searched) SizedBox(width: double.infinity, child: FilledButton(
        onPressed: _selected == null || _busy ? null : () => _confirmBook(_selected!),
        style: FilledButton.styleFrom(backgroundColor: AppColors.sage, minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: AppShapes.radiusSmall)), child: const Text('등록하기'))),
    ]))),
  );
}

/// 작성: 기존 개발팀
/// 클래스: ShelfConfirmPage
/// 목적: 책 등록 확인 화면. 열자마자 책을 서재에 등록하고 결과를 개굴이
///       말풍선으로 알린다. 첫 책 등록이면 등록 뒤 바로 홈으로 돌아간다.
class ShelfConfirmPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ShelfConfirmPage
  /// 목적: 등록 확인 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       book — 등록할 책
  ///       returnHomeAfterRegister — 등록을 마치면 바로 홈 탭으로 가면 true
  const ShelfConfirmPage({super.key, required this.uid, required this.book,
    this.returnHomeAfterRegister = false});
  final String uid; final ShelfBook book;
  final bool returnHomeAfterRegister;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 등록 진행 상태를 가진 `_ShelfConfirmPageState`를 만든다.
  @override State<ShelfConfirmPage> createState() => _ShelfConfirmPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _ShelfConfirmPageState
/// 목적: 등록 진행·완료·실패 상태를 관리한다.
class _ShelfConfirmPageState extends State<ShelfConfirmPage> {
  /// `_busy`: 등록 중. `_done`: 등록을 마쳤다(새 책이든 이미 있던 책이든)
  bool _busy = false, _done = false;

  /// 등록 실패 문구
  String? _error;

  /// 이미 서재에 있던 책이면 true
  bool _alreadyRegistered = false;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 화면을 열자마자 등록을 시작한다.
  @override void initState() { super.initState(); _register(); }

  /// 작성: 기존 개발팀
  /// 함수: _home
  /// 목적: 홈 탭으로 돌아간다. 앱 셸 밖이면 `true`로 이 화면만 닫는다.
  void _home() {
    final navigation = LibraryNavigationScope.maybeOf(context);
    // → 로직 이동: LibraryShell._select()
    if (navigation != null) { navigation.open(LibraryDestination.home); }
    else { Navigator.pop(context, true); }
  }

  /// 작성: 기존 개발팀
  /// 함수: _register
  /// 목적: 책을 서재에 등록하고, 첫 책 등록이면 다음 프레임에 홈으로 돌아간다.
  ///       돌아가기 전 로그인 계정과 이 화면이 맨 위인지 다시 확인한다.
  /// 반환: 없음. 실패하면 `_error`에 문구를 채운다
  Future<void> _register() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      // → 로직 이동: ShelfRepository.register()
      final created = await _repository.register(widget.uid, widget.book);
      if (mounted) setState(() { _done = true; _alreadyRegistered = !created; });
    } catch (e) {
      if (mounted) setState(() => _error = '책 등록: ${ReadingApi.error(e)}');
    } finally { if (mounted) setState(() => _busy = false); }
    if (mounted && _done && widget.returnHomeAfterRegister) {
      // 쓰기가 끝난 것을 PopScope가 반영한 다음 프레임에 이 화면을 떠난다
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid &&
            ModalRoute.of(context)?.isCurrent == true) {
          _home();
        }
      });
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 개굴이 말풍선(진행·결과), 책 표지·정보, 다시 고르기·서재로 가기
  ///       버튼을 그린다. 등록 중에는 뒤로 가기를 막는다.
  @override Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('책 등록', style: TextStyle(fontSize: 15, color: AppColors.sage)),
        centerTitle: true, backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: !_busy),
      body: ListView(padding: const EdgeInsets.fromLTRB(26, 48, 26, 24), children: [
        // 개굴이와 결과 말풍선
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
              textAlign: TextAlign.center, style: const TextStyle(color: AppColors.inkBrown, height: 1.5)))),
        ]),
        const SizedBox(height: 35),
        Center(child: _cover(widget.book.cover, width: 120)),
        const SizedBox(height: 16),
        Text(widget.book.title, textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 9),
        Text([widget.book.author, widget.book.publisher].where((v) => v.isNotEmpty).join(' · '),
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: AppColors.inkBrown)),
        const SizedBox(height: 30),
        if (_busy) const Center(child: CircularProgressIndicator(color: AppColors.sage)),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
          child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
        // 등록 뒤: 다시 고르기, 서재로 가기(실패하면 다시 등록하기)
        if (!_busy) Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 8, children: [
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('다시 고르기')),
          FilledButton(onPressed: _done ? _home : _register,
            style: FilledButton.styleFrom(backgroundColor: AppColors.sage),
            child: Text(_done ? '서재로 가기' : '다시 등록하기')),
        ]),
      ])));
}

/// 작성: 기존 개발팀
/// 클래스: _ManualBookPage
/// 목적: 검색에 없는 책을 제목·저자로 직접 등록하는 화면. 입력한 책을
///       돌려주며 닫힌다.
class _ManualBookPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: _ManualBookPage
  /// 목적: 직접 등록 화면을 만든다.
  /// 인자: initialTitle — 검색창에 쓰던 글. 제목 칸에 미리 채운다
  const _ManualBookPage({required this.initialTitle});
  final String initialTitle;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 입력칸을 가진 `_ManualBookPageState`를 만든다.
  @override State<_ManualBookPage> createState() => _ManualBookPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _ManualBookPageState
/// 목적: 제목·저자 입력과 검사를 관리한다.
class _ManualBookPageState extends State<_ManualBookPage> {
  /// 제목 입력칸(최대 150자, 필수)
  late final _title = TextEditingController(text: widget.initialTitle);

  /// 저자 입력칸(최대 100자, 선택)
  final _author = TextEditingController();

  /// 제목 검사에 쓰는 폼 열쇠
  final _form = GlobalKey<FormState>();

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 입력칸을 정리한다.
  @override void dispose() { _title.dispose(); _author.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 제목·저자 입력칸과 선택 버튼을 그린다. 선택하면 `manual:제목|저자`
  ///       id를 가진 책을 돌려준다.
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: AppColors.background,
    appBar: AppBar(title: const Text('책 직접 등록'), backgroundColor: AppColors.background),
    body: Form(key: _form, child: ListView(padding: const EdgeInsets.all(24), children: [
      const Text('검색에 없는 책도 내 서재에 담을 수 있어요.'), const SizedBox(height: 24),
      TextFormField(controller: _title, maxLength: 150, decoration: const InputDecoration(labelText: '책 제목'),
        validator: (v) => v == null || v.trim().isEmpty ? '책 제목을 입력해 주세요.' : null),
      TextFormField(controller: _author, maxLength: 100, decoration: const InputDecoration(labelText: '저자 (선택)')),
      const SizedBox(height: 24), FilledButton(onPressed: () {
        if (!_form.currentState!.validate()) return;
        final title = _title.text.trim(); final author = _author.text.trim();
        // → 로직 이동: ShelfSearchPage._manual()
        Navigator.pop(context, ShelfBook(id: 'manual:$title|$author', title: title, author: author, cover: '', publisher: '직접 등록'));
      }, child: const Text('이 책 선택')),
    ])));
}
