import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'app_bottom_bar.dart';
import 'app_navigation.dart';
import 'app_tab.dart';
import '../core/design/app_colors.dart';
import '../features/calendar/calendar_page.dart';
import '../features/conversation/reading_pages.dart';
import '../features/home/reading_hub.dart';
import '../features/library/library_flow.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:05 · 박건준
/// 클래스: AppShell
/// 목적: 로그인·가입을 마친 뒤의 앱 본 화면 틀.
///       - 하단 탭(`AppTab` 목록)을 그리고 탭 전환을 맡는다
///       - 안쪽 화면은 자체 Navigator에 쌓아 하단 탭을 유지한다
///       - 안쪽 화면에 탭 전환 연결점(`AppNavigationScope`)을 준다
///       - 로그인 계정이 바뀌면 쌓인 화면을 비우고 홈으로 돌아간다
/// 근거: `features/library/library_flow.dart`에 있던 `LibraryShell`을
///       옮기고 이름을 바꿨다(2026-11-29)
class AppShell extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 04:06 · 박건준
  /// 함수: AppShell
  /// 목적: 앱 셸을 만든다.
  /// 인자: onLogin — 로그인이 필요할 때 부른다(`HomePage`부터 다시 시작)
  ///       onLogout — 로그아웃할 때 부른다
  ///       rootBuilder — 탭 첫 화면을 대신 그린다. null이면 앱 화면(15h:
  ///       Firestore 없이 탭 동작을 확인할 때 넘긴다)
  const AppShell({super.key, required this.onLogin, required this.onLogout, this.rootBuilder});
  final Future<void> Function() onLogin, onLogout;
  final Widget Function(BuildContext context, AppTab tab)? rootBuilder;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 탭·Navigator 상태를 가진 `_AppShellState`를 만든다.
  @override State<AppShell> createState() => _AppShellState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-14 03:50 · 박건준
/// 클래스: _AppShellState
/// 목적: 선택된 탭, 안쪽 Navigator, 로그인 상태 구독을 관리한다.
class _AppShellState extends State<AppShell> {
  /// 안쪽 화면을 쌓는 Navigator 열쇠
  final _nav = GlobalKey<NavigatorState>();

  /// 안쪽 Navigator의 화면 전환 관찰자
  final _routeObserver = RouteObserver<ModalRoute<dynamic>>();

  /// 이야기 화면의 전체 화면(하단 탭 숨김) 요청 모음
  final _storyPresentation = StoryPresentationController();

  /// 선택된 탭
  AppTab _tab = AppTab.home;

  /// 기록 보관소를 이야기 탭으로 열지 여부
  bool _archiveStories = false;

  /// 이야기 탭에서 맨 위에 두고 강조할 책 id(하루 카드 저장 뒤). 없으면 null
  String? _archiveFocus;

  /// 탭을 누를 때마다 늘려 홈·보관소 화면을 새로 만든다
  int _archiveEntry = 0;

  /// 지금 로그인한 사용자 id. 로그아웃이면 null
  String? _uid;

  /// 로그인 상태 구독
  StreamSubscription<User?>? _auth;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:05 · 박건준
  /// 함수: initState
  /// 목적: 로그인 상태를 구독한다. 계정이 바뀌면 쌓인 화면을 비우고 홈
  ///       탭으로 돌아간다.
  @override void initState() {
    super.initState(); _uid = FirebaseAuth.instance.currentUser?.uid;
    _auth = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (!mounted || u?.uid == _uid) return;
      _nav.currentState?.popUntil((r) => r.isFirst);
      setState(() { _uid = u?.uid; _tab = AppTab.home; });
      _rebuild.value++;
    });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:30 · 박건준
  /// 함수: dispose
  /// 목적: 구독과 제어기들을 정리한다.
  @override void dispose() { _auth?.cancel(); _storyPresentation.dispose(); _rebuild.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:50 · 박건준
  /// 함수: _select
  /// 목적: 탭을 바꾼다. 안쪽 화면을 첫 화면까지 닫고 새 탭 화면을 그린다.
  /// 인자: tab — 바꿀 탭
  ///       stories — 기록 보관소를 이야기 탭으로 열면 true
  ///       focusBookId — 이야기 탭에서 맨 위에 두고 강조할 책 id(15d)
  void _select(AppTab tab, {bool stories = false, String? focusBookId}) {
    _nav.currentState?.popUntil((r) => r.isFirst);
    setState(() {
      _tab = tab; _archiveStories = tab == AppTab.records && stories; _archiveEntry++;
      _archiveFocus = _archiveStories ? focusBookId : null;
    });
    _rebuild.value++;
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:29 · 박건준
  /// 함수: build
  /// 목적: 탭 전환 연결점 아래 안쪽 Navigator를 두고 하단 탭을 그린다.
  ///       - 바깥에서 읽은 키보드 높이를 연결점으로 내려 준다. 안쪽 화면의
  ///         본문은 `Scaffold`가 키보드 높이를 0으로 지운다(15j)
  ///       - 밀려 들어오는 화면·시트도 안쪽 Navigator에 쌓여 탭이 그대로
  ///         보이고, 시트의 어두운 막은 탭 위까지만 덮는다(15h, D20)
  ///       - 완독 화면(전체 화면 요청)이거나 키보드가 올라와 있으면 탭을
  ///         숨긴다(15h, D20)
  ///       - 뒤로 가기는 안쪽 Navigator부터 닫는다
  ///       - 다른 탭을 누르면 쌓인 화면을 닫는다(`_select`). 대화 화면은
  ///         닫힐 때 세션을 마친다(`endSession`)
  /// 근거: 탭마다 Navigator를 따로 두지 않는다. 다른 탭을 누르면 지금 탭
  ///       화면을 떠나야 해서(15h 프롬프트 S1) 쌓아 둘 화면이 없다
  @override Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom; // 바깥(실제) 키보드 높이
    return Scaffold(backgroundColor: AppColors.background,
    body: AppNavigationScope(onHome: () => _select(AppTab.home), onRecords: () => _select(AppTab.records),
      onStories: () => _select(AppTab.records, stories: true),
      onStoriesFor: (bookId) => _select(AppTab.records, stories: true, focusBookId: bookId),
      storyPresentation: _storyPresentation, keyboardInset: keyboard,
      child: NavigatorPopHandler<Object?>(
      onPopWithResult: (_) { _nav.currentState?.maybePop(); },
      child: Navigator(key: _nav, observers: [_routeObserver], onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) =>
        AnimatedBuilder(animation: Listenable.merge([_rebuild]), builder: (context, _) => _root(context)))))),
    // 완독 화면이 전체 화면을 원하거나 키보드가 올라오면 하단 탭을 숨긴다
    bottomNavigationBar: ValueListenableBuilder<bool>(valueListenable: _storyPresentation,
      builder: (context, fullPage, _) => fullPage || keyboard > 0
        ? const SizedBox.shrink() : AppBottomBar(selected: _tab, onSelected: _select)),
  );
  }

  /// 바꿀 때마다 안쪽 첫 화면(`_root`)을 다시 그리는 신호
  final _rebuild = ValueNotifier<int>(0);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 04:06 · 박건준
  /// 함수: _root
  /// 목적: 선택된 탭의 첫 화면을 만든다.
  ///       - 홈·기록 보관소: `ReadingHub`(보관소는 `archive: true`)
  ///       - 달력: `CalendarPage`(월 보기·날짜별 하루 카드)
  ///       - 마이페이지: `ReadingMyPage`
  ///       - `rootBuilder`가 있으면 그것이 그린다
  /// 인자: context — 안쪽 Navigator 아래 위치
  /// 반환: 탭 첫 화면
  Widget _root(BuildContext context) {
    final custom = widget.rootBuilder; // 탭 첫 화면을 대신 그리는 함수(없으면 null)
    if (custom != null) return custom(context, _tab);
    switch (_tab) {
      case AppTab.calendar:
        // → 로직 이동: CalendarPage()
        return CalendarPage(key: ValueKey('calendar-$_uid'), uid: _uid);
      case AppTab.myPage:
        // → 로직 이동: ReadingMyPage()
        return ReadingMyPage(key: ValueKey(_uid), uid: _uid,
          onLogin: widget.onLogin, onLogout: widget.onLogout,
          onAllStories: () => _select(AppTab.records, stories: true));
      case AppTab.home:
      case AppTab.records:
        break;
    }
    // → 로직 이동: ReadingHub()
    return ReadingHub(key: ValueKey('hub-$_uid-${_tab.name}-$_archiveEntry'), uid: _uid,
      archive: _tab == AppTab.records, initialArchiveStories: _archiveStories, archiveFocusBookId: _archiveFocus,
      onLogin: () { widget.onLogin(); }, onArchive: () => _select(AppTab.records),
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
