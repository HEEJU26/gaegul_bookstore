import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/design/design_scale.dart';

/// 작성: 2026-12-15 01:20 · 박건준
/// 함수: main
/// 목적: 반응형 틀(`DesignScaleFrame`)이 폭에 맞춘 배율로 그리고, 글자 배율을
///       1.3으로 묶고, 넓은 화면에서 내용을 480으로 두는지 확인한다(15g).
void main() {
  /// 화면 크기와 시스템 글자 배율을 정하고 틀 안에 probe를 띄운다
  Future<MediaQueryData> pumpFrame(WidgetTester tester, Size size, {double text = 1, VoidCallback? onTap}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    late MediaQueryData seen;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => DesignScaleFrame(child: child),
      home: Builder(builder: (context) {
        seen = MediaQuery.of(context);
        return Scaffold(body: Align(alignment: Alignment.topRight,
          child: TextButton(onPressed: onTap, child: const Text('오른쪽 끝'))));
      })));
    return seen;
  }

  test('배율은 폭 ÷ 402를 0.88~1.10으로 묶는다', () {
    expect(DesignScale.scaleFor(402), 1);
    expect(DesignScale.scaleFor(360), closeTo(360 / 402, 1e-9));
    expect(DesignScale.scaleFor(300), .88);
    expect(DesignScale.scaleFor(800), 1.10);
    expect(DesignScale.dp(20, 1.05), closeTo(21, 1e-9));
  });

  testWidgets('폰 폭 360·430에서는 안쪽 폭이 402이고 오른쪽 끝도 눌린다', (tester) async {
    for (final width in [360.0, 430.0]) {
      var taps = 0;
      final media = await pumpFrame(tester, Size(width, 640), onTap: () => taps++);
      expect(media.size.width, closeTo(402, .001), reason: '폭 $width');
      await tester.tap(find.text('오른쪽 끝'));
      expect(taps, 1, reason: '폭 $width');
      final box = tester.getRect(find.text('오른쪽 끝'));
      expect(box.right, lessThanOrEqualTo(width + .001), reason: '화면 밖으로 나가지 않는다');
    }
  });

  testWidgets('시스템 글자 2배는 1.3배로 묶는다', (tester) async {
    final media = await pumpFrame(tester, const Size(402, 874), text: 2);
    expect(media.textScaler.scale(10), closeTo(13, .001));
  });

  testWidgets('넓은 화면(폭 800)은 내용 폭 480으로 가운데 둔다', (tester) async {
    final media = await pumpFrame(tester, const Size(800, 874));
    expect(media.size.width, 480);
    final scaffold = tester.getRect(find.byType(Scaffold));
    expect(scaffold.width, closeTo(480 * 1.10, .01));
    expect(scaffold.center.dx, closeTo(400, .01));
  });
}
