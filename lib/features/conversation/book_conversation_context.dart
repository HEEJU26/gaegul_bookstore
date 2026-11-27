import 'dart:convert';
import '../library/kakao_book_api.dart';

/// 작성: 기존 개발팀
/// 함수: _text
/// 목적: 책 문서 필드가 문자열이면 앞뒤 공백을 지워 돌려준다.
/// 인자: book — 책 문서 필드
///       key — 필드 이름
/// 반환: 문자열이 아니면 빈 문자열
String _text(Map<String, dynamic> book, String key) => book[key] is String ? (book[key] as String).trim() : '';

/// 작성: 기존 개발팀
/// 함수: _identity
/// 목적: 제목·저자·출판사 비교용 열쇠를 만든다(소문자, 영문·숫자·한글만).
/// 인자: text — 비교할 글
/// 반환: 비교용 문자열
String _identity(String text) => text.toLowerCase().replaceAll(RegExp(r'[^0-9a-z가-힣]'), '');

/// 작성: 기존 개발팀
/// 함수: matchConversationBook
/// 목적: 대화할 책과 같은 판본을 카카오 검색 결과에서 고른다.
///       - ISBN(책 id)이 같은 책이 하나면 그 책
///       - 아니면 제목·저자(출판사가 있으면 출판사까지)가 모두 같은 책이
///         하나일 때만 그 책
///       제목만 같다고 다른 저자·번역본·출판사의 책을 고르지 않는다.
/// 인자: source — 서재 책 또는 이야기의 책 정보
///       candidates — 카카오 검색 결과
/// 반환: 고른 책. 하나로 정해지지 않으면 null
ShelfBook? matchConversationBook(Map<String, dynamic> source, Iterable<ShelfBook> candidates) {
  final id = _text(source, 'bookId'), title = _identity(_text(source, 'title'));
  final author = _identity(_text(source, 'author')), publisher = _identity(_text(source, 'publisher'));
  if (id.isNotEmpty) {
    final exact = candidates.where((candidate) => candidate.id == id).toList();
    if (exact.length == 1) return exact.single;
  }
  if (title.isEmpty || author.isEmpty) return null;
  final matches = candidates.where((candidate) => _identity(candidate.title) == title &&
      _identity(candidate.author) == author &&
      (publisher.isEmpty || _identity(candidate.publisher) == publisher)).toList();
  return matches.length == 1 ? matches.single : null;
}

/// 작성: 기존 개발팀
/// 클래스: BookConversationContext
/// 목적: 대화 AI에 넘기는 책 배경 자료(제목·저자·출판사·ISBN·책 소개·읽음
///       상태).
class BookConversationContext {
  /// 작성: 기존 개발팀
  /// 함수: BookConversationContext
  /// 목적: 배경 자료 값을 만든다.
  /// 인자: title — 제목
  ///       author — 저자
  ///       publisher — 출판사
  ///       synopsis — 확인된 판본의 카카오 책 소개(HTML 태그 제거). 없으면 빈
  ///       문자열
  ///       isbn — ISBN 또는 책 id
  ///       completed — 다 읽은 책이면 true
  ///       lookupFailed — 카카오 검색이 실패했으면 true
  const BookConversationContext({required this.title, required this.author,
    this.publisher = '', this.synopsis = '', this.isbn = '', this.completed = false,
    this.lookupFailed = false});
  final String title, author, publisher, synopsis, isbn;
  final bool completed, lookupFailed;

  /// 작성: 기존 개발팀
  /// 함수: grounded
  /// 목적: 확인된 책 소개가 있는지 알려 준다.
  bool get grounded => synopsis.isNotEmpty;

  /// 작성: 기존 개발팀
  /// 함수: notice
  /// 목적: 책 소개가 없을 때 대화 화면에 보일 안내 문구를 만든다.
  /// 반환: 소개가 있으면 빈 문자열. 검색 실패와 소개 부족을 다르게 안내한다
  String get notice => grounded ? '' : lookupFailed
      ? '책 소개를 가져오지 못했어. 네가 알려 준 장면 안에서 이야기할게.'
      : '확인할 수 있는 책 소개가 적어. 네가 읽은 장면을 알려 주면 그 안에서 이야기할게.';

  /// 작성: 기존 개발팀
  /// 함수: modelData
  /// 목적: AI에 넘길 배경 자료 JSON을 만든다. 책 전문과 쪽 정보는 없다고 함께
  ///       알린다.
  String get modelData => jsonEncode({
    'title': title, 'author': author, 'publisher': publisher, 'isbn': isbn,
    'verifiedBookIntroduction': synopsis,
    'source': grounded ? 'Kakao book catalog: matched edition' : 'No verified introduction available',
    'fullTextAvailable': false, 'pageMappingAvailable': false,
    'readingStatus': completed ? 'completed' : 'reading_or_unknown',
  });
}

/// 작성: 기존 개발팀
/// 클래스: BookConversationContextLoader
/// 목적: 카카오 책 검색으로 대화할 책의 판본과 소개를 찾아 배경 자료를 만든다.
class BookConversationContextLoader {
  /// 작성: 기존 개발팀
  /// 함수: BookConversationContextLoader
  /// 목적: 배경 자료 불러오기를 만든다.
  /// 인자: api — 카카오 검색 클라이언트. 넘기지 않으면 응답 대기 8초짜리를
  ///       새로 만들고 `load`가 끝나면 닫는다
  BookConversationContextLoader({KakaoBookApi? api})
      : _api = api ?? KakaoBookApi(timeout: const Duration(seconds: 8)), _ownsApi = api == null;
  final KakaoBookApi _api;

  /// 직접 만든 검색 클라이언트면 true
  final bool _ownsApi;

  /// 작성: 기존 개발팀
  /// 함수: load
  /// 목적: 배경 자료를 만든다.
  ///       1. 책 id가 ISBN13이면 ISBN으로 검색해 같은 판본을 찾는다
  ///       2. 못 찾았고 제목이 100자 이하면 제목으로 검색해 찾는다
  ///       3. 찾으면 그 판본의 소개를 쓰고, 못 찾으면 소개 없이 만든다
  /// 인자: source — 서재 책 또는 이야기의 책 정보
  /// 반환: 배경 자료. 검색이 실패하면 `lookupFailed: true`
  Future<BookConversationContext> load(Map<String, dynamic> source) async {
    final title = _text(source, 'title'), author = _text(source, 'author');
    final id = _text(source, 'bookId');
    BookConversationContext result({ShelfBook? book, bool failed = false}) => BookConversationContext(
      title: title, author: author, publisher: book?.publisher ?? _text(source, 'publisher'),
      isbn: book?.id ?? id, completed: source['status'] == 'completed', lookupFailed: failed,
      synopsis: (book?.contents ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim());
    try {
      if (RegExp(r'^\d{13}$').hasMatch(id)) {
        // → 외부 API: 카카오 책 검색
        final page = await _api.search(id, target: 'isbn');
        final book = matchConversationBook(source, page.books);
        if (book != null) return result(book: book);
      }
      if (title.isEmpty || title.length > 100) return result();
      // → 외부 API: 카카오 책 검색
      final page = await _api.search(title, target: 'title');
      return result(book: matchConversationBook(source, page.books));
    } on BookSearchException {
      return result(failed: true);
    } finally {
      if (_ownsApi) _api.close();
    }
  }
}
