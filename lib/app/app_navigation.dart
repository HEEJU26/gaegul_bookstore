import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:07 · 박건준
/// 클래스: AppDestination
/// 목적: 안쪽 화면에서 하단 탭을 바꿀 때 고르는 목적지.
///       `records`는 기록 보관소 책장 탭, `stories`는 이야기 탭이다.
enum AppDestination { home, records, stories }

/// 작성: 기존 개발팀
/// 수정: 2026-12-15 10:29 · 박건준
/// 클래스: AppNavigationScope
/// 목적: 중첩 Navigator 안의 화면에서도 실제 하단 탭을 바꿀 수 있게 하는
///       연결점. 앱 셸(`AppShell`)이 위에 두고, 안쪽 화면은 `maybeOf`로
///       찾아 쓴다. 전체 화면 모드 제어기도 함께 넘긴다. 이야기 탭은 책
///       하나를 맨 위에 두고 잠깐 강조해 열 수 있다(`openStoriesFor`, 15d).
///       키보드 높이도 내려 준다(`keyboardInsetOf`, 15j): 앱 셸의
///       `Scaffold`가 본문을 키보드만큼 줄이며 본문의 키보드 높이를 0으로
///       지우기 때문이다.
class AppNavigationScope extends InheritedWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:50 · 박건준
  /// 함수: AppNavigationScope
  /// 목적: 탭 이동 연결점을 만든다.
  /// 인자: onHome — 홈 탭으로 바꾼다
  ///       onRecords — 기록 보관소 책장 탭으로 바꾼다
  ///       child — 연결점 아래 화면
  ///       onStories — 기록 보관소 이야기 탭으로 바꾼다. null이면 `onRecords`
  ///       onStoriesFor — 이야기 탭을 열며 책 id의 묶음을 맨 위에 두고 잠깐
  ///       강조한다. null이면 `onStories`
  ///       storyPresentation — 이야기 화면의 전체 화면(하단 탭 숨김) 제어기
  ///       keyboardInset — 앱 셸 바깥에서 읽은 키보드 높이(15j). 기본 0
  const AppNavigationScope({super.key, required this.onHome,
    required this.onRecords, required super.child, this.onStories, this.onStoriesFor,
    this.storyPresentation, this.keyboardInset = 0});
  final VoidCallback onHome, onRecords;
  final VoidCallback? onStories;
  final ValueChanged<String>? onStoriesFor;
  final StoryPresentationController? storyPresentation;
  final double keyboardInset;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:07 · 박건준
  /// 함수: maybeOf
  /// 목적: 위쪽에 있는 연결점을 찾는다. 의존 관계는 만들지 않는다.
  /// 인자: context — 찾기 시작할 위치
  /// 반환: 연결점. 앱 셸 밖(테스트 등)이면 null
  static AppNavigationScope? maybeOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<AppNavigationScope>();

  /// 작성: 2026-12-15 10:29 · 박건준
  /// 함수: keyboardInsetOf
  /// 목적: 키보드 높이를 읽는다. 앱 셸 안이면 셸이 내려 준 바깥 값과 이
  ///       위치의 값 중 큰 것, 셸 밖(테스트 등)이면 이 위치의 값이다. 값이
  ///       바뀌면 부른 화면을 다시 그린다(15j).
  /// 인자: context — 읽을 위치
  /// 반환: 키보드 높이(논리 픽셀). 키보드가 없으면 0
  static double keyboardInsetOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppNavigationScope>();
    return math.max(scope?.keyboardInset ?? 0, MediaQuery.viewInsetsOf(context).bottom);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:07 · 박건준
  /// 함수: open
  /// 목적: 목적지에 맞는 탭 전환 함수를 부른다.
  /// 인자: destination — 바꿀 탭
  void open(AppDestination destination) {
    // → 로직 이동: AppShell._select()
    switch (destination) {
      case AppDestination.home:
        onHome();
        return;
      case AppDestination.stories:
        (onStories ?? onRecords)();
        return;
      case AppDestination.records:
        onRecords();
        return;
    }
  }

  /// 작성: 2026-12-14 03:50 · 박건준
  /// 함수: openStoriesFor
  /// 목적: 기록 보관소 이야기 탭을 열고 그 책의 이야기 묶음을 맨 위에 두어
  ///       잠깐 강조한다(하루 카드 [이야기 저장하기] 뒤, 15d). 책 id가 비었거나
  ///       연결점이 책을 받지 않으면 이야기 탭만 연다.
  /// 인자: bookId — 서재 책 문서 id
  void openStoriesFor(String bookId) {
    // → 로직 이동: AppShell._select()
    if (bookId.isEmpty || onStoriesFor == null) {
      open(AppDestination.stories);
    } else {
      onStoriesFor!(bookId);
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:29 · 박건준
  /// 함수: updateShouldNotify
  /// 목적: 넘기는 함수·제어기·키보드 높이 중 하나라도 바뀌면 아래 화면에
  ///       알린다.
  /// 인자: oldWidget — 이전 연결점
  /// 반환: 바뀐 것이 있으면 true
  @override
  bool updateShouldNotify(covariant AppNavigationScope oldWidget) =>
    oldWidget.onHome != onHome || oldWidget.onRecords != onRecords ||
    oldWidget.onStories != onStories || oldWidget.onStoriesFor != onStoriesFor ||
    oldWidget.storyPresentation != storyPresentation || oldWidget.keyboardInset != keyboardInset;
}

/// 작성: 기존 개발팀
/// 클래스: StoryPresentationController
/// 목적: 이야기 화면이 전체 화면(하단 탭 숨김)을 원하는지 모아서 알린다.
///       - 화면마다 자기 몫의 요청을 따로 가진다. 하나라도 원하면 true
///       - 알림은 다음 프레임으로 미뤄, 안쪽 화면의 build·dispose 중에
///         바깥 `Scaffold`의 `setState`가 불리지 않게 한다
class StoryPresentationController extends ValueNotifier<bool> {
  /// 작성: 기존 개발팀
  /// 함수: StoryPresentationController
  /// 목적: 처음에는 전체 화면이 아닌 상태(false)로 만든다.
  StoryPresentationController() : super(false);
  /// 지금 전체 화면을 원하는 화면들
  final Set<Object> _owners = {};
  /// `_scheduled`: 다음 프레임 알림을 이미 예약했으면 true.
  /// `_disposed`: 정리된 뒤에는 요청을 무시한다
  bool _scheduled = false, _disposed = false;
  /// 작성: 기존 개발팀
  /// 함수: setFullPage
  /// 목적: 한 화면의 전체 화면 요청을 켜거나 끄고, 바뀌었으면 다음 프레임에
  ///       값을 갱신한다.
  /// 인자: owner — 요청한 화면을 가리는 객체
  ///       fullPage — 전체 화면을 원하면 true
  void setFullPage(Object owner, bool fullPage) {
    if (_disposed) return;
    final changed = fullPage ? _owners.add(owner) : _owners.remove(owner);
    if (!changed || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) value = _owners.isNotEmpty;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }
  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 요청을 비우고 이후 요청을 무시하도록 표시한다.
  @override void dispose() { _disposed = true; _owners.clear(); super.dispose(); }
}

/// 작성: 기존 개발팀
/// 클래스: StoryPageMode
/// 목적: 감싼 화면이 보이는 동안 전체 화면 요청을 켜고 끄는 래퍼.
class StoryPageMode extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: StoryPageMode
  /// 목적: 래퍼를 만든다.
  /// 인자: active — 전체 화면을 원하면 true
  ///       child — 감쌀 화면
  const StoryPageMode({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;
  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 요청 주인 객체를 가진 `_StoryPageModeState`를 만든다.
  @override State<StoryPageMode> createState() => _StoryPageModeState();
}
/// 작성: 기존 개발팀
/// 클래스: _StoryPageModeState
/// 목적: 연결점의 제어기가 바뀌면 이전 제어기 요청을 끄고 새 제어기에 건다.
class _StoryPageModeState extends State<StoryPageMode> {
  /// 이 화면의 요청을 가리는 객체
  final _owner = Object();
  /// 지금 요청을 건 제어기. 앱 셸 밖이면 null
  StoryPresentationController? _controller;
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:07 · 박건준
  /// 함수: build
  /// 목적: 그릴 때마다 현재 `active` 값을 제어기에 알리고 `child`를 그대로
  ///       그린다.
  @override Widget build(BuildContext context) {
    final next = AppNavigationScope.maybeOf(context)?.storyPresentation;
    if (_controller != next) {
      _controller?.setFullPage(_owner, false);
      _controller = next;
    }
    _controller?.setFullPage(_owner, widget.active);
    return widget.child;
  }
  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 화면이 사라질 때 전체 화면 요청을 끈다.
  @override void dispose() { _controller?.setFullPage(_owner, false); super.dispose(); }
}
