import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/design/app_colors.dart';
import 'package:gaegulbook/core/widgets/pick_chip.dart';

/// 작성: 2026-12-14 09:15 · 박건준
/// 수정: 2026-12-15 08:28 · 박건준
/// 함수: main
/// 목적: 공용 고르기 칩이 고른 모양(연초록 바탕·주색 테두리)과 고르지 않은
///       모양(흰 바탕·회색 테두리)을 그리고, 누를 수 있는 칩만 누름을 받는지
///       확인한다(15e).
void main() {
  /// 칩의 바탕 Material
  Material material(WidgetTester tester, String label) => tester.widget<Material>(
      find.ancestor(of: find.text(label), matching: find.byType(Material)).first);

  testWidgets('고른 칩은 선택된 칸 모양, 아닌 칩은 흰 바탕에 회색 테두리', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Wrap(children: [
      PickChip(label: '소설', selected: true, onTap: () => taps++),
      PickChip(label: '에세이', onTap: () => taps++),
      const PickChip(label: '보통', small: true),
    ]))));
    final on = material(tester, '소설');
    expect(on.color, AppColors.pickFill);
    expect((on.shape as RoundedRectangleBorder).side.color, AppColors.primary);
    final off = material(tester, '에세이');
    expect(off.color, Colors.white);
    expect((off.shape as RoundedRectangleBorder).side.color, AppColors.chipBorder);
    await tester.tap(find.text('에세이'));
    await tester.tap(find.text('보통'));
    expect(taps, 1);
  });
}
