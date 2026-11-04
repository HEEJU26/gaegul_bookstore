import 'package:flutter/material.dart';

/// 홈이 다른 화면에 가려져 있을 때 책 꽂기 효과를 미리 재생하지 않습니다.
class HomeRouteVisibility extends StatefulWidget {
  const HomeRouteVisibility({super.key, required this.observer, required this.builder});
  final RouteObserver<ModalRoute<dynamic>> observer;
  final Widget Function(BuildContext context, bool active) builder;
  @override
  State<HomeRouteVisibility> createState() => _HomeRouteVisibilityState();
}

class _HomeRouteVisibilityState extends State<HomeRouteVisibility>
    with RouteAware, WidgetsBindingObserver {
  ModalRoute<dynamic>? _route;
  bool _current = false, _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    widget.observer.unsubscribe(this);
    _route = route;
    if (route != null) widget.observer.subscribe(this, route);
    _current = route?.isCurrent ?? false;
  }
  void _setCurrent(bool value) { if (mounted) setState(() => _current = value); }
  @override
  void didPush() => _setCurrent(_route?.isCurrent ?? false);
  @override
  void didPushNext() => _setCurrent(false);
  @override
  void didPopNext() => _setCurrent(true);
  @override
  void didPop() => _setCurrent(false);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) setState(() => _foreground = state == AppLifecycleState.resumed);
  }
  @override
  void dispose() {
    widget.observer.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => widget.builder(context, _current && _foreground);
}
