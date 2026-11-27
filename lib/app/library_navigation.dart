import 'package:flutter/material.dart';
import 'bookmark_completion.dart';

enum LibraryDestination { home, records, stories }

/// 중첩 Navigator 안의 화면에서도 실제 하단 탭을 바꾸는 연결점입니다.
class LibraryNavigationScope extends InheritedWidget {
  const LibraryNavigationScope({super.key, required this.onHome,
    required this.onRecords, required super.child, this.onStories, this.completions,
    this.storyPresentation});
  final VoidCallback onHome, onRecords;
  final VoidCallback? onStories;
  final BookmarkCompletionQueue? completions;
  final StoryPresentationController? storyPresentation;

  static LibraryNavigationScope? maybeOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<LibraryNavigationScope>();

  void open(LibraryDestination destination) {
    switch (destination) {
      case LibraryDestination.home:
        onHome();
        return;
      case LibraryDestination.stories:
        (onStories ?? onRecords)();
        return;
      case LibraryDestination.records:
        onRecords();
        return;
    }
  }

  @override
  bool updateShouldNotify(covariant LibraryNavigationScope oldWidget) =>
    oldWidget.onHome != onHome || oldWidget.onRecords != onRecords ||
    oldWidget.completions != completions || oldWidget.onStories != onStories ||
    oldWidget.storyPresentation != storyPresentation;
}

/// Each mounted story owns its own full-page request. Notifications are deferred
/// so a child's build/dispose never calls setState on the enclosing Scaffold.
class StoryPresentationController extends ValueNotifier<bool> {
  StoryPresentationController() : super(false);
  final Set<Object> _owners = {};
  bool _scheduled = false, _disposed = false;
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
  @override void dispose() { _disposed = true; _owners.clear(); super.dispose(); }
}

class StoryPageMode extends StatefulWidget {
  const StoryPageMode({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;
  @override State<StoryPageMode> createState() => _StoryPageModeState();
}
class _StoryPageModeState extends State<StoryPageMode> {
  final _owner = Object();
  StoryPresentationController? _controller;
  @override Widget build(BuildContext context) {
    final next = LibraryNavigationScope.maybeOf(context)?.storyPresentation;
    if (_controller != next) {
      _controller?.setFullPage(_owner, false);
      _controller = next;
    }
    _controller?.setFullPage(_owner, widget.active);
    return widget.child;
  }
  @override void dispose() { _controller?.setFullPage(_owner, false); super.dispose(); }
}
