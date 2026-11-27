import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gaegul_bookshop/features/conversation/book_conversation_context.dart';
import 'package:gaegul_bookshop/features/library/kakao_book_api.dart';

void main() {
  const edition = ShelfBook(id: '9781234567890', title: '같은 제목', author: '작가 가', cover: '',
    publisher: '출판사 가', contents: '작가가 삶을 돌아보는 글이다.');
  const other = ShelfBook(id: '9781234567891', title: '같은 제목', author: '작가 나', cover: '', publisher: '출판사 나');

  test('ISBN identifies the registered edition instead of a same-title book', () {
    final selected = matchConversationBook(edition.toMap(), [other, edition]);
    expect(selected?.id, edition.id);
  });

  test('title without author is insufficient and ambiguous editions are not guessed', () {
    expect(matchConversationBook({'title': '같은 제목'}, [other, edition]), isNull);
    expect(matchConversationBook({'title': '같은 제목', 'author': '작가 다'}, [other, edition]), isNull);
    const reprint = ShelfBook(id: 'different', title: '같은 제목', author: '작가 가', cover: '', publisher: '다른 출판사');
    expect(matchConversationBook({'title': '같은 제목', 'author': '작가 가'}, [edition, reprint]), isNull);
  });

  test('verified book introduction is supplied as data, never as full text or page mapping', () async {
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

  test('catalog failures leave an honest notice and never substitute an invented synopsis', () async {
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
