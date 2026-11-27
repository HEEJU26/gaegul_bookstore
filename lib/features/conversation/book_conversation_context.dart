import 'dart:convert';
import '../library/kakao_book_api.dart';

String _text(Map<String, dynamic> book, String key) => book[key] is String ? (book[key] as String).trim() : '';
String _identity(String text) => text.toLowerCase().replaceAll(RegExp(r'[^0-9a-z가-힣]'), '');

/// ISBN wins. A title-only match is never enough to silently choose a different
/// author, translation or publisher for a conversation.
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

class BookConversationContext {
  const BookConversationContext({required this.title, required this.author,
    this.publisher = '', this.synopsis = '', this.isbn = '', this.completed = false,
    this.lookupFailed = false});
  final String title, author, publisher, synopsis, isbn;
  final bool completed, lookupFailed;
  bool get grounded => synopsis.isNotEmpty;
  String get notice => grounded ? '' : lookupFailed
      ? '책 소개를 가져오지 못했어. 네가 알려 준 장면 안에서 이야기할게.'
      : '확인할 수 있는 책 소개가 적어. 네가 읽은 장면을 알려 주면 그 안에서 이야기할게.';
  String get modelData => jsonEncode({
    'title': title, 'author': author, 'publisher': publisher, 'isbn': isbn,
    'verifiedBookIntroduction': synopsis,
    'source': grounded ? 'Kakao book catalog: matched edition' : 'No verified introduction available',
    'fullTextAvailable': false, 'pageMappingAvailable': false,
    'readingStatus': completed ? 'completed' : 'reading_or_unknown',
  });
}

class BookConversationContextLoader {
  BookConversationContextLoader({KakaoBookApi? api})
      : _api = api ?? KakaoBookApi(timeout: const Duration(seconds: 8)), _ownsApi = api == null;
  final KakaoBookApi _api;
  final bool _ownsApi;

  Future<BookConversationContext> load(Map<String, dynamic> source) async {
    final title = _text(source, 'title'), author = _text(source, 'author');
    final id = _text(source, 'bookId');
    BookConversationContext result({ShelfBook? book, bool failed = false}) => BookConversationContext(
      title: title, author: author, publisher: book?.publisher ?? _text(source, 'publisher'),
      isbn: book?.id ?? id, completed: source['status'] == 'completed', lookupFailed: failed,
      synopsis: (book?.contents ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim());
    try {
      if (RegExp(r'^\d{13}$').hasMatch(id)) {
        final page = await _api.search(id, target: 'isbn');
        final book = matchConversationBook(source, page.books);
        if (book != null) return result(book: book);
      }
      if (title.isEmpty || title.length > 100) return result();
      final page = await _api.search(title, target: 'title');
      return result(book: matchConversationBook(source, page.books));
    } on BookSearchException {
      return result(failed: true);
    } finally {
      if (_ownsApi) _api.close();
    }
  }
}
