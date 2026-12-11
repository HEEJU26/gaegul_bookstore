import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/conversation/gaegul_tone.dart';

/// 작성: 2026-11-27 21:27 · 박건준
/// 함수: main
/// 목적: 개굴이 성격 목록과 저장값 읽기를 확인한다.
void main() {
  test('성격은 개굴이·F 개굴이·T 개굴이 3종이고 저장 값은 그대로다', () {
    expect(GaegulTone.all.map((tone) => tone.id), ['basic', 'soft', 'fact']);
    expect(GaegulTone.all.map((tone) => tone.name), ['개굴이', 'F 개굴이', 'T 개굴이']);
    expect(GaegulTone.fact.withWa, 'T 개굴이와');
  });

  test('지운 나라면개굴(mirror)이나 모르는 저장값은 기본 개굴이로 돌아간다', () {
    expect(GaegulTone.byId('mirror'), GaegulTone.basic);
    expect(GaegulTone.byId('unknown'), GaegulTone.basic);
    expect(GaegulTone.byId(null), GaegulTone.basic);
    expect(GaegulTone.byId('fact'), GaegulTone.fact);
  });
}
