import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/config/ai_config.dart';

/// 작성: 2026-11-29 16:14 · 박건준
/// 함수: main
/// 목적: AI 모델 이름의 Remote Config 키·기본값을 확인한다.
void main() {
  test('Remote Config 템플릿의 키와 기본값은 앱 안 기본값과 같다', () {
    final template = jsonDecode(File('remoteconfig.template.json').readAsStringSync())
        as Map<String, dynamic>;
    final parameters = template['parameters'] as Map<String, dynamic>;
    final values = {
      for (final entry in parameters.entries)
        entry.key: (entry.value as Map)['defaultValue']['value'],
    };
    expect(values, AiModels.defaults);
  });

  test('Firebase가 준비되지 않으면 기능별 모델은 앱 안 기본값을 쓴다', () {
    expect([AiModels.chat, AiModels.draft, AiModels.recipe, AiModels.recommendation],
        everyElement(geminiModel));
  });
}
