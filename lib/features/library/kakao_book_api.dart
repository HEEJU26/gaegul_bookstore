import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/server/server_api.dart';

/// 작성: 기존 개발팀
/// 클래스: ShelfBook
/// 목적: 책 한 권의 정보(카카오 검색 결과 또는 직접 등록). Firestore에는
///       `toMap`의 필드만 저장하고 검색 키는 저장하지 않는다.
class ShelfBook {
  /// 작성: 기존 개발팀
  /// 함수: ShelfBook
  /// 목적: 책 정보 값을 만든다.
  /// 인자: id — 책 id. ISBN13, 없으면 `kakao:` + 해시, 직접 등록은 `manual:`
  ///       title — 제목
  ///       author — 저자(여럿이면 `, `로 이음)
  ///       cover — 표지 주소(https)
  ///       publisher — 출판사
  ///       contents — 책 소개. 없으면 빈 문자열
  const ShelfBook({
    required this.id,
    required this.title,
    required this.author,
    required this.cover,
    required this.publisher,
    this.contents = '',
  });

  final String id, title, author, cover, publisher;

  /// 책 소개. 추천 화면에서만 쓰며 Firestore 문서에는 넣지 않는다
  final String contents;

  /// 작성: 기존 개발팀
  /// 함수: ShelfBook.fromJson
  /// 목적: 카카오 검색 결과 문서 하나를 책 정보로 바꾼다.
  ///       - 문자열은 앞뒤 공백을 지우고 필드별 길이로 자른다
  ///       - ISBN13을 id로 쓴다. ISBN10만 있으면 ISBN13으로 바꿔 같은 책이
  ///         같은 id가 되게 한다
  ///       - ISBN이 없으면 제목·저자·출판사·주소의 SHA-256으로 id를 만든다
  ///       - 표지 주소는 https로 바꾼다
  /// 인자: data — 카카오 응답의 `documents` 항목
  /// 반환: 책 정보
  /// 근거: 미확인 — 필드별 길이 상한(제목 500, 저자 1000, 소개 2000 등)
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
      // ISBN10과 ISBN13 중 무엇으로 찾아도 같은 책으로 등록되게 ISBN13으로 바꾼다
      final digits = '978${isbn10.substring(0, 9)}';
      // ISBN13 검증 숫자: 자리마다 1과 3을 번갈아 곱한 합으로 계산한다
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

  /// 작성: 기존 개발팀
  /// 함수: toMap
  /// 목적: Firestore `books` 문서에 쓸 책 필드를 만든다(소개는 빼고).
  /// 반환: `bookId`, `title`, `author`, `cover`, `publisher`
  Map<String, dynamic> toMap() => {
    'bookId': id,
    'title': title,
    'author': author,
    'cover': cover,
    'publisher': publisher,
  };

  /// 작성: 기존 개발팀
  /// 함수: documentId
  /// 목적: 책 id로 Firestore 문서 id를 만든다. 이미 등록된 책의 짧은 id는
  ///       예전 코드와 같은 방식으로 유지한다.
  /// 반환: id의 base64url(패딩 제거). 1400자를 넘으면 `long_` + SHA-256
  String get documentId {
    final encoded = base64Url.encode(utf8.encode(id)).replaceAll('=', '');
    return encoded.length <= 1400
        ? encoded
        : 'long_${sha256.convert(utf8.encode(id))}';
  }
}

/// 작성: 기존 개발팀
/// 클래스: KakaoBookPage
/// 목적: 카카오 책 검색 한 쪽의 결과.
class KakaoBookPage {
  /// 작성: 기존 개발팀
  /// 함수: KakaoBookPage
  /// 목적: 검색 결과 값을 만든다.
  /// 인자: books — 이번 쪽의 책(같은 id는 하나만)
  ///       isEnd — 더 볼 쪽이 없으면 true
  ///       totalCount — 전체 검색 결과 수
  const KakaoBookPage({required this.books, required this.isEnd, required this.totalCount});
  final List<ShelfBook> books;
  final bool isEnd;
  final int totalCount;
}

/// 작성: 기존 개발팀
/// 클래스: BookSearchException
/// 목적: 책 검색 실패를 화면 문구와 함께 알리는 예외.
class BookSearchException implements Exception {
  /// 작성: 기존 개발팀
  /// 함수: BookSearchException
  /// 목적: 예외를 만든다.
  /// 인자: message — 화면에 그대로 보여 줄 안내 문구
  const BookSearchException(this.message);
  final String message;

  /// 작성: 기존 개발팀
  /// 함수: toString
  /// 목적: 예외를 문자열로 바꾸면 안내 문구가 나오게 한다.
  @override
  String toString() => message;
}

/// 작성: 2026-11-29 17:09 · 박건준
/// 함수: BookSearchCall
/// 목적: 책 검색 요청 하나를 보내고 카카오 응답 모양(`documents`, `meta`)의
///       맵을 받는 함수 모양. 기본은 서버 함수 `kakaoSearch`다. 테스트에서만
///       바꿔 넣는다.
typedef BookSearchCall = Future<Map<String, dynamic>> Function(Map<String, dynamic> data);

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 17:09 · 박건준
/// 클래스: KakaoBookApi
/// 목적: 카카오 책 검색 클라이언트. 서버 프록시(`kakaoSearch`)를 거쳐 검색한다.
///       카카오 키는 서버(Secret Manager)에만 있고 앱에는 없다.
/// 근거: 기획 — 최종기획서 5장 "카카오 사용 원칙", 05단계 "카카오 프록시"
class KakaoBookApi {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 17:09 · 박건준
  /// 함수: KakaoBookApi
  /// 목적: 검색 클라이언트를 만든다.
  /// 인자: call — 검색 요청을 보낼 함수. 넘기지 않으면 서버 `kakaoSearch`
  ///       timeout — 응답 대기 시간. 기본 15초
  KakaoBookApi({BookSearchCall? call, this.timeout = const Duration(seconds: 15)})
      : _call = call;

  /// 바꿔 넣은 검색 함수. null이면 서버 함수를 부른다
  final BookSearchCall? _call;

  /// 응답 대기 시간
  final Duration timeout;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 17:09 · 박건준
  /// 함수: search
  /// 목적: 책을 검색한다. 한 쪽에 20권, 정확도순(서버가 정한다).
  /// 인자: keyword — 검색어(100자 이하). 비면 빈 결과
  ///       page — 쪽 번호(1~50)
  ///       target — 검색 대상(`title`, `isbn`, `publisher`, `person`). null이면
  ///       전체
  /// 반환: 검색 결과. 입력 오류·서버 거절(쉬는 중·호출 제한·설정 문제)·연결
  ///       실패·형식 오류는 안내 문구를 담은 `BookSearchException`
  /// 근거: 표준 — 카카오 책 검색 API는 쪽 번호 1~50, 한 쪽 최대 50건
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
    final data = <String, dynamic>{'query': query, 'page': page, 'target': ?target};
    late Map<String, dynamic> json;
    try {
      // → 로직 이동: ServerApi.call()
      json = await (_call ?? _server)(data);
    } on ServerException catch (e) {
      throw BookSearchException(e.message);
    } on TimeoutException {
      throw const BookSearchException('책 검색 응답이 늦어지고 있어요. 잠시 후 다시 검색해 주세요.');
    }
    try {
      if (json['documents'] is! List || json['meta'] is! Map) {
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

  /// 작성: 2026-11-29 17:09 · 박건준
  /// 함수: _server
  /// 목적: 서버 함수 `kakaoSearch`로 검색 요청을 보낸다.
  /// 인자: data — 검색어·쪽 번호·검색 대상
  /// 반환: 카카오 응답 모양의 맵
  Future<Map<String, dynamic>> _server(Map<String, dynamic> data) =>
      ServerApi.call('kakaoSearch', data, timeout: timeout);

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 17:09 · 박건준
  /// 함수: close
  /// 목적: 예전에 HTTP 클라이언트를 닫던 자리. 서버 호출로 바뀌어 닫을 것이
  ///       없지만, 부르는 쪽(검색·추천 화면)을 그대로 두려고 남긴다.
  void close() {}
}
