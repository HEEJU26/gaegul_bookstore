import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Firebase에는 이 책 정보만 저장합니다. 검색 키는 저장하지 않습니다.
class ShelfBook {
  const ShelfBook({
    required this.id,
    required this.title,
    required this.author,
    required this.cover,
    required this.publisher,
    this.contents = '',
  });

  final String id, title, author, cover, publisher;
  // 소개는 추천 화면에서만 사용하며 기존 Firestore 문서에는 추가하지 않습니다.
  final String contents;

  factory ShelfBook.fromJson(Map<String, dynamic> data) {
    String value(String key, int limit) {
      final raw = data[key];
      final text = raw is String ? raw.trim() : '';
      return text.length <= limit ? text : text.substring(0, limit);
    }

    final title = value('title', 500);
    final authors = data['authors'];
    final joined = authors is List
        ? authors.whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty).join(', ')
        : '';
    final author = joined.length <= 1000 ? joined : joined.substring(0, 1000);
    final publisher = value('publisher', 500);
    final tokens = value('isbn', 100).toUpperCase().split(RegExp(r'\s+'));
    String? isbn, isbn10;
    for (final token in tokens) {
      if (RegExp(r'^\d{13}$').hasMatch(token)) isbn ??= token;
      if (RegExp(r'^\d{9}[\dX]$').hasMatch(token)) isbn10 ??= token;
    }
    if (isbn == null && isbn10 != null) {
      // ISBN10과 ISBN13으로 각각 검색해도 같은 책으로 등록합니다.
      final digits = '978${isbn10.substring(0, 9)}';
      var sum = 0;
      for (var i = 0; i < digits.length; i++) {
        sum += int.parse(digits[i]) * (i.isEven ? 1 : 3);
      }
      isbn = '$digits${(10 - sum % 10) % 10}';
    }
    final fallback = jsonEncode([title, author, publisher, value('url', 3000)]);
    return ShelfBook(
      id: isbn ?? 'kakao:${sha256.convert(utf8.encode(fallback))}',
      title: title,
      author: author,
      cover: value('thumbnail', 3000).replaceFirst('http://', 'https://'),
      publisher: publisher,
      contents: value('contents', 2000),
    );
  }

  Map<String, dynamic> toMap() => {
    'bookId': id,
    'title': title,
    'author': author,
    'cover': cover,
    'publisher': publisher,
  };

  String get documentId {
    // 이미 등록된 책의 짧은 ID는 이전 코드와 동일하게 유지합니다.
    final encoded = base64Url.encode(utf8.encode(id)).replaceAll('=', '');
    return encoded.length <= 1400
        ? encoded
        : 'long_${sha256.convert(utf8.encode(id))}';
  }
}

class KakaoBookPage {
  const KakaoBookPage({required this.books, required this.isEnd, required this.totalCount});
  final List<ShelfBook> books;
  final bool isEnd;
  final int totalCount;
}

class BookSearchException implements Exception {
  const BookSearchException(this.message);
  final String message;
  @override
  String toString() => message;
}

class KakaoBookApi {
  KakaoBookApi({
    http.Client? client,
    String? restApiKey,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _key = (restApiKey ?? const String.fromEnvironment('KAKAO_REST_API_KEY')).trim();

  final http.Client _client;
  final bool _ownsClient;
  final String _key;
  final Duration timeout;

  Future<KakaoBookPage> search(String keyword, {int page = 1, String? target}) async {
    final query = keyword.trim();
    if (query.isEmpty) {
      return const KakaoBookPage(books: [], isEnd: true, totalCount: 0);
    }
    if (query.length > 100) throw const BookSearchException('검색어는 100자까지 입력해 주세요.');
    if (page < 1 || page > 50) throw const BookSearchException('검색 페이지 범위를 벗어났어요.');
    if (target != null && !{'title', 'isbn', 'publisher', 'person'}.contains(target)) {
      throw const BookSearchException('지원하지 않는 검색 방식이에요.');
    }
    if (_key.isEmpty || _key.startsWith('PUT_')) {
      throw const BookSearchException('카카오 검색 키가 아직 설정되지 않았어요. 동봉한 START_HERE.md의 2번을 확인해 주세요.');
    }
    final uri = Uri.https('dapi.kakao.com', '/v3/search/book', {
      'query': query,
      'size': '20',
      'page': '$page',
      'sort': 'accuracy',
      if (target != null) 'target': target,
    });
    late http.Response response;
    try {
      response = await _client.get(uri, headers: {'Authorization': 'KakaoAK $_key'}).timeout(timeout);
    } on TimeoutException {
      throw const BookSearchException('책 검색 응답이 늦어지고 있어요. 잠시 후 다시 검색해 주세요.');
    } on http.ClientException {
      throw const BookSearchException('카카오 검색에 연결하지 못했어요. 인터넷 연결을 확인해 주세요.');
    }
    switch (response.statusCode) {
      case 200:
        break;
      case 401:
        throw const BookSearchException('카카오 검색 키를 확인해 주세요. 네이티브 앱 키가 아닌 REST API 키가 필요해요. (401)');
      case 403:
        throw const BookSearchException('카카오 검색 권한이 거절됐어요. 앱의 REST API 키와 사용 설정을 확인해 주세요. (403)');
      case 429:
        throw const BookSearchException('카카오 검색 요청 한도에 도달했어요. 잠시 후 다시 시도해 주세요. (429)');
      default:
        throw BookSearchException('카카오 검색 응답 오류 (${response.statusCode}). 잠시 후 다시 시도해 주세요.');
    }
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map || json['documents'] is! List || json['meta'] is! Map) {
        throw const FormatException();
      }
      final documents = json['documents'] as List;
      final meta = json['meta'] as Map;
      final unique = <String, ShelfBook>{};
      for (final document in documents) {
        if (document is! Map) continue;
        final book = ShelfBook.fromJson(Map<String, dynamic>.from(document));
        if (book.title.isNotEmpty) unique.putIfAbsent(book.id, () => book);
      }
      return KakaoBookPage(
        books: List.unmodifiable(unique.values),
        isEnd: meta['is_end'] != false || page >= 50 || documents.isEmpty,
        totalCount: meta['total_count'] is int ? meta['total_count'] as int : unique.length,
      );
    } on FormatException {
      throw const BookSearchException('카카오 검색 결과를 읽지 못했어요. 잠시 후 다시 시도해 주세요.');
    } on TypeError {
      throw const BookSearchException('카카오 검색 결과의 형식이 달라졌어요. 앱 업데이트가 필요해요.');
    }
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
