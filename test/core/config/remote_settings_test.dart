import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/config/remote_settings.dart';

/// 작성: 2026-11-29 16:14 · 박건준
/// 수정: 2026-12-01 15:45 · 박건준
/// 함수: main
/// 목적: Remote Config 템플릿과 앱 안 기본값이 같고, AI 모델 키가 남지 않았는지
///       확인한다(앱 AI 직접 호출 0).
void main() {
  test('Remote Config 템플릿의 키와 기본값은 앱 안 기본값과 같고 AI 모델 키는 없다', () {
    final template = jsonDecode(File('remoteconfig.template.json').readAsStringSync())
        as Map<String, dynamic>;
    final parameters = template['parameters'] as Map<String, dynamic>? ?? const {};
    final values = {
      for (final entry in parameters.entries)
        entry.key: (entry.value as Map)['defaultValue']['value'],
    };
    expect(values, RemoteSettings.defaults);
    expect(parameters.keys.where((k) => k.startsWith('ai_model')), isEmpty);
  });
}
