import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gaegul_bookshop/features/conversation/book_conversation_context.dart';
import 'package:gaegul_bookshop/features/library/kakao_book_api.dart';

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: 대화할 책의 판본 고르기와 책 배경 자료를 확인한다.
void main() {
  // 등록한 판본과 제목만 같은 다른 판본
  const edition = ShelfBook(id: '9781234567890', title: '같은 제목', author: '작가 가', cover: '',
    publisher: '출판사 가', contents: '작가가 삶을 돌아보는 글이다.');
  const other = ShelfBook(id: '9781234567891', title: '같은 제목', author: '작가 나', cover: '', publisher: '출판사 나');

  test('ISBN으로 등록한 판본을 찾고 제목만 같은 책을 고르지 않는다', () {
    final selected = matchConversationBook(edition.toMap(), [other, edition]);
    expect(selected?.id, edition.id);
  });

  test('저자 없이 제목만으로는 고르지 않고 판본이 여럿이면 추측하지 않는다', () {
    expect(matchConversationBook({'title': '같은 제목'}, [other, edition]), isNull);
    expect(matchConversationBook({'title': '같은 제목', 'author': '작가 다'}, [other, edition]), isNull);
    const reprint = ShelfBook(id: 'different', title: '같은 제목', author: '작가 가', cover: '', publisher: '다른 출판사');
    expect(matchConversationBook({'title': '같은 제목', 'author': '작가 가'}, [edition, reprint]), isNull);
  });

  test('확인된 책 소개는 자료로만 넘기고 책 전문이나 쪽 정보가 있다고 하지 않는다', () async {
    final client = MockClient((request) async {
      expect(request.url.queryParameters['target'], 'isbn');
      expect(request.url.queryParameters['query'], edition.id);
      return http.Response(jsonEncode({'documents': [{
        'title': edition.title, 'authors': [edition.author], 'publisher': edition.publisher,
        'isbn': edition.id, 'contents': edition.contents,
      }], 'meta': {'is_end': true, 'total_count': 1}}), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final api = KakaoBookApi(client: client, restApiKey: 'test-key');
    final context = await BookConversationContextLoader(api: api).load(edition.toMap());
    final model = jsonDecode(context.modelData) as Map;
    expect(context.grounded, isTrue);
    expect(context.synopsis, edition.contents);
    expect(model['fullTextAvailable'], isFalse);
    expect(model['pageMappingAvailable'], isFalse);
    client.close();
  });

  test('책 검색이 실패하면 사실대로 안내하고 지어낸 소개로 바꾸지 않는다', () async {
    final client = MockClient((_) async => http.Response('', 503));
    final context = await BookConversationContextLoader(api: KakaoBookApi(
      client: client, restApiKey: 'test-key')).load(edition.toMap());
    expect(context.lookupFailed, isTrue);
    expect(context.grounded, isFalse);
    expect(context.synopsis, isEmpty);
    expect(context.notice, contains('가져오지 못했어'));
    client.close();
  });
}
