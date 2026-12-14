import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/widgets/loading_progress_scene.dart';

/// 작성: 2026-12-14 09:10 · 박건준
/// 함수: main
/// 목적: 막대형 로딩의 기다림 꼴(`waiting`: 천천히 90%, 결과가 오면 끝까지 채운
///       뒤 알림)과 작은 꼴(`compact`: 제목 없이 막대·안내)을 확인한다(15e).
void main() {
  /// 막대의 지금 채움 값
  double bar(WidgetTester tester) =>
      tester.widget<LinearProgressIndicator>(find.byKey(const ValueKey('loading-progress-bar'))).value!;

  /// 결과가 왔는지에 따라 기다림 로딩을 그린다
  Widget scene({required bool done, VoidCallback? onFinished, bool compact = false, String title = '제목'}) =>
      MaterialApp(home: Scaffold(body: Center(child: LoadingProgressScene.waiting(title: title,
          message: '기다리는 중 · · ·', done: done, onFinished: onFinished, compact: compact))));

  testWidgets('기다림: 60초 동안 90%까지 차고, 끝나기 전에는 알리지 않는다', (tester) async {
    var finished = 0;
    await tester.pumpWidget(scene(done: false, onFinished: () => finished++));
    await tester.pump(const Duration(seconds: 10));
    final early = bar(tester);
    expect(early, greaterThan(.2));
    expect(early, lessThan(.9));
    await tester.pump(const Duration(seconds: 51));
    expect(bar(tester), closeTo(.9, .001));
    expect(finished, 0);
  });

  testWidgets('기다림: 결과가 오면 끝까지 채운 뒤 한 번 알린다', (tester) async {
    var finished = 0;
    await tester.pumpWidget(scene(done: false, onFinished: () => finished++));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(scene(done: true, onFinished: () => finished++));
    await tester.pump(const Duration(milliseconds: 200));
    expect(bar(tester), lessThan(1));
    expect(finished, 0);
    await tester.pumpAndSettle();
    expect(bar(tester), 1);
    expect(finished, 1);
  });

  testWidgets('작은 꼴은 제목 없이 막대와 안내만 그린다', (tester) async {
    await tester.pumpWidget(scene(done: false, compact: true, title: ''));
    expect(find.byKey(const ValueKey('loading-progress-bar')), findsOneWidget);
    expect(find.text('기다리는 중 · · ·'), findsOneWidget);
    expect(find.text('제목'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
