import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/server/server_api.dart';
import 'package:gaegulbook/features/library/kakao_book_api.dart';

/// 작성: 2026-11-29 17:09 · 박건준
/// 함수: main
/// 목적: 책 검색이 서버(`kakaoSearch`)를 거치고, 입력 검사·결과 읽기·오류
///       안내가 예전과 같은지 확인한다. 서버 호출은 가짜로 바꾼다.
void main() {
  test('검색어·쪽 번호·검색 대상만 서버에 보내고 같은 책은 한 번만 돌려준다', () async {
    Map<String, dynamic>? sent;
    final api = KakaoBookApi(call: (data) async {
      sent = data;
      return {'documents': [
        {'title': '어린 왕자', 'authors': ['생텍쥐페리'], 'publisher': '민음사', 'isbn': '8937460440 9788937460449'},
        {'title': '어린 왕자', 'authors': ['생텍쥐페리'], 'publisher': '민음사', 'isbn': '9788937460449'},
        {'title': '', 'isbn': '9780000000000'},
      ], 'meta': {'is_end': false, 'total_count': 42}};
    });
    final page = await api.search('  어린 왕자 ', page: 2, target: 'title');
    expect(sent, {'query': '어린 왕자', 'page': 2, 'target': 'title'});
    expect(page.books.single.id, '9788937460449');
    expect(page.isEnd, isFalse);
    expect(page.totalCount, 42);
  });

  test('빈 검색어는 서버를 부르지 않고 빈 결과를 돌려준다', () async {
    var called = false;
    final page = await KakaoBookApi(call: (_) async { called = true; return {}; }).search('   ');
    expect(called, isFalse);
    expect(page.books, isEmpty);
    expect(page.isEnd, isTrue);
  });

  test('입력이 틀리면 서버를 부르기 전에 안내한다', () async {
    final api = KakaoBookApi(call: (_) async => fail('서버를 부르면 안 된다'));
    await expectLater(api.search('a' * 101), throwsA(isA<BookSearchException>()));
    await expectLater(api.search('책', page: 51), throwsA(isA<BookSearchException>()));
    await expectLater(api.search('책', target: 'author'), throwsA(isA<BookSearchException>()));
  });

  test('서버 거절은 서버 안내 문구 그대로 보여 준다', () async {
    final api = KakaoBookApi(call: (_) async =>
        throw ServerApi.describe('unavailable', '개굴이가 잠깐 쉬는 중이야. 조금 뒤에 다시 와 줘.'));
    await expectLater(api.search('책'), throwsA(isA<BookSearchException>()
        .having((e) => e.message, 'message', '개굴이가 잠깐 쉬는 중이야. 조금 뒤에 다시 와 줘.')));
  });

  test('결과 모양이 다르면 읽지 못했다고 안내한다', () async {
    final api = KakaoBookApi(call: (_) async => {'documents': 'x'});
    await expectLater(api.search('책'), throwsA(isA<BookSearchException>()
        .having((e) => e.message, 'message', contains('읽지 못했어요'))));
  });
}
