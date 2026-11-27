import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gaegul_bookshop/features/library/kakao_book_api.dart';
import 'package:gaegul_bookshop/core/data/reading_history.dart';
import 'package:gaegul_bookshop/features/recommendation/reference_recommendation_data.dart';
import 'package:gaegul_bookshop/features/recommendation/reference_recommendation_service.dart';
import 'package:gaegul_bookshop/features/recommendation/recommendation_edition_filter.dart';

/// 작성: 기존 개발팀
/// 함수: book
/// 목적: 테스트용 책 정보를 만든다.
/// 인자: id — 책 id
///       title — 제목
///       author — 저자
///       contents — 책 소개(분야 추정에 쓴다)
ShelfBook book(String id, String title, {String author = '기준 작가', String contents = '한국 장편소설'}) =>
  ShelfBook(id: id, title: title, author: author, cover: '', publisher: '출판사', contents: contents);

/// 작성: 기존 개발팀
/// 함수: response
/// 목적: 카카오 책 검색 응답을 흉내 낸다.
/// 인자: books — 돌려줄 책
///       isEnd — 마지막 쪽이면 true
http.Response response(List<ShelfBook> books, {bool isEnd = true}) => http.Response.bytes(
  utf8.encode(jsonEncode({'meta': {'is_end': isEnd, 'total_count': books.length},
    'documents': books.map((book) => {'isbn': book.id, 'title': book.title, 'authors': [book.author],
      'publisher': book.publisher, 'contents': book.contents, 'thumbnail': ''}).toList()})), 200);

/// 작성: 기존 개발팀
/// 함수: echoReasons
/// 목적: AI 이유 작성을 흉내 낸다. 확인된 이유를 그대로 돌려준다.
/// 인자: input — 이유 작성 자료
Future<String> echoReasons(Map<String, dynamic> input) async => jsonEncode({
  'reasons': (input['books'] as List).map((row) => {'id': row['id'], 'reason': row['verified_reason']}).toList(),
});

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: 취향 저격 추천(기준 책, 같은 작가·비슷한 장르, 판본 거르기, AI 이유)을
///       확인한다.
void main() {
  test('최근 세 권은 완독 날짜만 사용하고 등록 순서, 중복 판본, 읽는 중인 책은 제외한다', () {
    final recent = recentRecommendationBooks([
      ReferenceShelfEntry(book: book('a', '오래 읽은 책'), completed: true, completedAt: DateTime(2026, 1, 1), registeredAt: DateTime(2026, 10, 31)),
      ReferenceShelfEntry(book: book('b', '두 번째'), completed: true, completedAt: DateTime(2026, 10, 20)),
      ReferenceShelfEntry(book: book('c', '첫 번째'), completed: true, completedAt: DateTime(2026, 10, 30)),
      ReferenceShelfEntry(book: book('new-edition', '첫 번째'), completed: true, completedAt: DateTime(2026, 10, 29)),
      ReferenceShelfEntry(book: book('d', '세 번째'), completed: true, completedAt: DateTime(2026, 10, 10)),
      ReferenceShelfEntry(book: book('e', '아직 읽는 중'), completed: false, completedAt: DateTime(2026, 10, 31)),
      ReferenceShelfEntry(book: book('f', '완독 날짜 없음'), completed: true, registeredAt: DateTime(2026, 10, 31)),
    ]);
    expect(recent.map((book) => book.title), ['첫 번째', '두 번째', '세 번째']);
    expect(recentRecommendationBooks([]), isEmpty);
  });

  test('기준 한 권의 정확한 저자로 검색하고 번역자·소장 책·중복 판본·기준 책을 제외한다', () async {
    final seed = book('9780000000001', '기준 책');
    final owned = book('9780000000002', '이미 책장에 있는 책');
    final client = MockClient((request) async {
      expect(request.url.queryParameters['query'], seed.author);
      expect(request.url.queryParameters['target'], 'person');
      return response([seed, owned, book('9780000000003', '다음 책'),
        book('9780000000004', '다음 책'), book('9780000000005', '번역자만 일치', author: '다른 작가')]);
    });
    Map<String, dynamic>? payload;
    final service = ReferenceRecommendationService(api: KakaoBookApi(client: client, restApiKey: 'test-only'),
      currentUid: () => 'owner', reasonWriter: (input) async { payload = input; return echoReasons(input); });
    final result = await service.recommend(uid: 'owner', references: [seed],
      kind: ReferenceRecommendationKind.sameAuthor, history: const ReadingHistory(), owned: [owned]);
    expect(result.books.map((item) => item.book.title), ['다음 책']);
    expect(result.books.single.reference.id, seed.id);
    expect(result.books.single.reason, contains('같은 작가'));
    expect((payload!['books'] as List).length, 1);
    expect(result.books.single.book.toMap().keys.toSet(), {'bookId', 'title', 'author', 'cover', 'publisher'});
    service.close(); client.close();
  });

  test('비슷한 장르는 실제 소개로 확인하고 다른 분야와 분류 불명 후보를 제외한다', () async {
    final seed = book('9780000000001', '소설 기준');
    final client = MockClient((request) async {
      expect(request.url.queryParameters['target'], isNull);
      expect(request.url.queryParameters['query'], ReferenceGenre.novel.query);
      return response([book('9780000000011', '새로운 소설'),
        book('9780000000012', '분야가 다른 책', contents: '경제와 경영'),
        book('9780000000013', '분야 불명', contents: '')]);
    });
    final service = ReferenceRecommendationService(api: KakaoBookApi(client: client, restApiKey: 'test-only'),
      currentUid: () => 'owner', reasonWriter: echoReasons);
    final similar = await service.recommend(uid: 'owner', references: [seed],
      kind: ReferenceRecommendationKind.similarGenre, history: const ReadingHistory(), owned: []);
    expect(similar.books.map((item) => item.book.title), ['새로운 소설']);
    service.close(); client.close();
  });

  test('분야를 모르면 선택을 요청하고 사용자가 고른 분야로 실제 검색한다', () async {
    final seed = book('9780000000001', '분류 없는 책', contents: '제공된 설명이 짧아요.');
    var searches = 0;
    final client = MockClient((request) async {
      searches++; expect(request.url.queryParameters['query'], ReferenceGenre.science.query);
      return response([book('9780000000020', '새로운 발견', contents: '과학과 물리학')]);
    });
    final service = ReferenceRecommendationService(api: KakaoBookApi(client: client, restApiKey: 'test-only'),
      currentUid: () => 'owner', reasonWriter: echoReasons);
    final missing = await service.recommend(uid: 'owner', references: [seed],
      kind: ReferenceRecommendationKind.similarGenre, history: const ReadingHistory(), owned: []);
    expect(searches, 0); expect(missing.unclassified.single.id, seed.id);
    final selected = await service.recommend(uid: 'owner', references: [seed],
      categoryOverrides: {seed.documentId: ReferenceGenre.science},
      kind: ReferenceRecommendationKind.similarGenre, history: const ReadingHistory(), owned: []);
    expect(searches, 1); expect(selected.books.single.book.title, '새로운 발견');
    service.close(); client.close();
  });

  test('Gemini는 확정된 후보의 이유만 변경하며 가짜 ID·순서·도서 정보는 채택하지 않는다', () {
    final seed = book('source', '기준');
    final items = [for (var i = 1; i <= 2; i++) ReferenceRecommendedBook(book: book('$i', '후보 $i'),
      reference: seed, kind: ReferenceRecommendationKind.sameAuthor, reason: '검증된 이유 $i')];
    final result = applyReferenceReasons(jsonEncode({'reasons': [
      {'id': 'fake', 'reason': '후보에 없는 책'}, {'id': '2', 'reason': '두 번째 이유', 'title': '바뀌면 안 됨'},
      {'id': '1', 'reason': '첫 번째 이유'}, {'id': '1', 'reason': '중복 이유'},
    ]}), items);
    expect(result.map((item) => item.book.id), ['1', '2']);
    expect(result.map((item) => item.book.title), ['후보 1', '후보 2']);
    expect(result.map((item) => item.reason), ['첫 번째 이유', '두 번째 이유']);
    expect(() => applyReferenceReasons('[]', items), throwsFormatException);
    expect(() => applyReferenceReasons('{"reasons":[{"id":"fake","reason":"가짜"}]}', items), throwsFormatException);
    final payload = jsonEncode(referenceReasonInput(items));
    expect(payload, isNot(contains('messages'))); expect(payload, isNot(contains('reviewText')));
  });

  test('AI 설명 실패는 확인된 후보를 유지하고 검색 실패는 오류로 표시한다', () async {
    final seed = book('9780000000001', '기준 책');
    var failSearch = false;
    final client = MockClient((_) async => failSearch ? http.Response('private error', 401)
      : response([book('9780000000021', '새 책')]));
    final service = ReferenceRecommendationService(api: KakaoBookApi(client: client, restApiKey: 'test-only'),
      currentUid: () => 'owner', reasonWriter: (_) async => throw const FormatException('bad AI output'));
    final fallback = await service.recommend(uid: 'owner', references: [seed],
      kind: ReferenceRecommendationKind.sameAuthor, history: const ReadingHistory(), owned: []);
    expect(fallback.books.single.book.title, '새 책'); expect(fallback.warning, isNotNull);
    expect(fallback.books.single.reason, contains('같은 작가'));
    failSearch = true;
    final failure = await service.recommend(uid: 'owner', references: [seed],
      kind: ReferenceRecommendationKind.sameAuthor, history: const ReadingHistory(), owned: []);
    expect(failure.books, isEmpty); expect(failure.warning, contains('401'));
    expect(failure.warning, isNot(contains('private error')));
    service.close(); client.close();
  });

  test('최근 세 권은 각 기준의 결과를 섞고 취소된 요청은 AI 호출 전에 멈춘다', () async {
    var active = true, aiCalls = 0;
    final seeds = [for (var i = 1; i <= 3; i++) book('source-$i', '기준 $i', author: '작가$i')];
    final client = MockClient((request) async {
      final author = request.url.queryParameters['query']!;
      final index = int.parse(author.substring(2));
      return response([for (var i = 0; i < 3; i++) book('97800000000$index$i', '새 책 $index-$i', author: author)]);
    });
    final service = ReferenceRecommendationService(api: KakaoBookApi(client: client, restApiKey: 'test-only'),
      currentUid: () => 'owner', reasonWriter: (input) async { aiCalls++; return echoReasons(input); });
    final result = await service.recommend(uid: 'owner', references: seeds,
      kind: ReferenceRecommendationKind.sameAuthor, history: const ReadingHistory(), owned: [], isCurrent: () => active);
    expect(result.books.length, 6);
    expect(result.books.take(3).map((item) => item.reference.title), ['기준 1', '기준 2', '기준 3']);
    active = false;
    await expectLater(service.recommend(uid: 'owner', references: seeds,
      kind: ReferenceRecommendationKind.sameAuthor, history: const ReadingHistory(), owned: [], isCurrent: () => active),
      throwsA(isA<ReferenceRequestCancelled>()));
    expect(aiCalls, 1);
    await expectLater(service.recommend(uid: 'other-user', references: seeds,
      kind: ReferenceRecommendationKind.sameAuthor, history: const ReadingHistory(), owned: []), throwsStateError);
    service.close(); client.close();
  });

  test('추천은 두 탭만 제공하고 특별 상품 표기를 제목에서만 걸러낸다', () {
    expect(ReferenceRecommendationKind.values.map((kind) => kind.label), ['같은 작가', '비슷한 장르']);
    for (final title in [
      '모순(스페셜 에디션)', '모순 스페셜에디션', '비행운 [리커버 에디션]',
      '어린 왕자(30주년 기념판)', '책 이름(특별판)', '책 이름(한정판)',
      '내면 근력(큰글자책)', '내면 근력 (큰 글씨 도서)', '이야기(대활자본)',
      '모순 1~2 세트', '새 이야기 박스 세트', '전집 1', '한 권 + 굿즈 패키지',
      'A Story (Special Edition)', "A Story (Collector's Edition)",
      'A Story (Collectors’ Edition)', 'A Story (Large Print)', 'A Story (Box Set)',
    ]) {
      expect(isSpecialRecommendationEdition(book('variant', title)), isTrue, reason: title);
    }
    for (final title in ['특별한 하루', '마인드세트', '해리 포터 1', '세트 이론 입문', '소설(개정판)', '소설(양장본)']) {
      expect(isSpecialRecommendationEdition(book('normal', title)), isFalse, reason: title);
    }
    expect(isSpecialRecommendationEdition(book('normal', '일반판 제목',
      contents: '이 책의 스페셜 에디션과 큰글자책도 출간되었다.')), isFalse);
  });

  test('판본을 비교할 때만 표시를 빼고 실제 부제·권수·다른 저자는 보존한다', () {
    final normal = book('normal', '모순');
    expect(sameRecommendedWork(normal, book('special', '모순(스페셜 에디션)')), isTrue);
    expect(sameRecommendedWork(normal, book('special', '모순 스페셜 에디션')), isTrue);
    expect(sameRecommendedWork(normal, book('revised', '모순 (개정판)')), isTrue);
    expect(sameRecommendedWork(normal, book('different', '모순', author: '다른 저자')), isFalse);
    expect(sameRecommendedWork(book('v1', '이야기 (1)'), book('v2', '이야기 (2)')), isFalse);
    expect(sameRecommendedWork(book('a', '제목(첫 번째 이야기)'), book('b', '제목(다른 이야기)')), isFalse);
    expect(normal.title, '모순');
    expect(book('special', '모순(스페셜 에디션)').title, '모순(스페셜 에디션)');
  });

  test('특별판으로 채워진 첫 페이지를 넘겨 일반판을 찾고 읽은 다른 판본과 세트는 AI 입력에서도 제외한다', () async {
    final seed = book('9780000000001', '기준 책');
    final owned = book('9780000000091', '이미 읽은 책 (스페셜 에디션)');
    final pages = <int>[];
    Map<String, dynamic>? payload;
    final client = MockClient((request) async {
      final page = int.parse(request.url.queryParameters['page']!);
      pages.add(page);
      if (page == 1) {
        return response([
        book('9780000000030', '다음 이야기 (스페셜 에디션)'),
        book('9780000000031', '다음 이야기 (큰글자책)'),
        book('9780000000032', '새로운 세상 세트'),
      ], isEnd: false);
      }
      return response([
        book('9780000000033', '다음 이야기'),
        book('9780000000034', '이미 읽은 책'),
        book('9780000000035', '세 번째 책'),
        book('9780000000036', '세 번째 책(개정판)'),
      ]);
    });
    final service = ReferenceRecommendationService(api: KakaoBookApi(client: client, restApiKey: 'test-only'),
      currentUid: () => 'owner', reasonWriter: (input) async { payload = input; return echoReasons(input); });
    final result = await service.recommend(uid: 'owner', references: [seed],
      kind: ReferenceRecommendationKind.sameAuthor, history: const ReadingHistory(), owned: [owned]);
    expect(pages, [1, 2]);
    expect(result.books.map((item) => item.book.title), ['다음 이야기', '세 번째 책']);
    expect(result.books.first.book.id, '9780000000033');
    final candidates = (payload!['books'] as List).map((row) => (row['candidate'] as Map)['title']).toList();
    expect(candidates, ['다음 이야기', '세 번째 책']);
    service.close(); client.close();
  });
}
