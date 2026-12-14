import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/server/server_api.dart';

/// 작성: 2026-11-29 17:09 · 박건준
/// 함수: main
/// 목적: 서버 호출의 요청 id와 오류 안내 문구 바꾸기를 확인한다.
void main() {
  test('요청 id는 UUID v4다', () {
    final id = ServerApi.newRequestId();
    expect(id, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(ServerApi.newRequestId(), isNot(id));
  });

  test('서버가 보낸 한국어 문구는 그대로 쓴다(kill switch, 호출 제한)', () {
    expect(ServerApi.describe('unavailable', '개굴이가 잠깐 쉬는 중이야. 조금 뒤에 다시 와 줘.').message,
        '개굴이가 잠깐 쉬는 중이야. 조금 뒤에 다시 와 줘.');
    expect(ServerApi.describe('resource-exhausted', '조금 천천히! 잠시 뒤에 다시 해 주세요.').message,
        '조금 천천히! 잠시 뒤에 다시 해 주세요.');
  });

  test('영어 문구나 빈 문구는 코드별 기본 문구로 바꾼다', () {
    expect(ServerApi.describe('resource-exhausted', 'RESOURCE_EXHAUSTED').message, '조금 천천히! 잠시 뒤에 다시 해 주세요.');
    expect(ServerApi.describe('unavailable', 'UNAVAILABLE').message, contains('인터넷 연결'));
    expect(ServerApi.describe('internal', null).message, '개굴이가 잠깐 헤맸어요. 잠시 뒤에 다시 해 주세요.');
    expect(ServerApi.describe('data-loss', null).message, ServerApi.fallbackMessage);
  });

  test('로그인 오류는 다시 로그인해야 한다고 알린다', () {
    final error = ServerApi.describe('unauthenticated', 'UNAUTHENTICATED');
    expect(error.needsLogin, isTrue);
    expect(error.message, contains('로그인'));
  });

  test('플러그인 값은 JSON 모양으로 바꾼다', () {
    final value = ServerApi.jsonValue(<Object?, Object?>{'a': [<Object?, Object?>{'b': 1}]});
    expect(value, isA<Map<String, dynamic>>());
    expect(((value as Map)['a'] as List).first, isA<Map<String, dynamic>>());
  });
}
