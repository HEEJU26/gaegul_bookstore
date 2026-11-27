import '../../features/library/kakao_book_api.dart';
import '../../features/conversation/conversation_kind.dart';

String readingText(Object? value) => value is String ? value.trim() : '';

String readingKey(String value) => value.toLowerCase().replaceAll(
  RegExp(r'''[\s.,!?;:'"“”‘’「」『』()\[\]{}<>《》〈〉·\-_/\\]'''), '',
);

List<String> readingAuthors(String value) => value.split(RegExp(r'[,;、]'))
    .map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().toList();

/// Firebase에 쓰지 않는 화면용 모델입니다. 기존 문서의 필드는 그대로 둡니다.
class HistoryDocument {
  const HistoryDocument(this.id, this.data, {this.updatedAt});
  final String id;
  final Map<String, dynamic> data;
  final DateTime? updatedAt;
}

class HistoryBook {
  const HistoryBook({required this.documentId, required this.book,
    required this.reviewId, required this.completed, this.updatedAt});
  final String documentId, reviewId;
  final ShelfBook book;
  final bool completed;
  final DateTime? updatedAt;
}

class ReadingStory {
  const ReadingStory({required this.reviewId, required this.bookTitle,
    required this.author, required this.title, required this.body,
    required this.status, required this.coverUrl, this.bookId = '', this.updatedAt});
  final String reviewId, bookTitle, author, title, body, status, coverUrl, bookId;
  final DateTime? updatedAt;
  bool get completed => status == 'completed';
  bool get freeConversation => isFreeConversation(reviewId);
  String get statusLabel => completed ? '책갈피에 저장' : status == 'draft' ? '초안 작성 중' : '대화 중';
}

class ReadingSeed {
  const ReadingSeed({required this.bookId, required this.title,
    required this.author, this.reviewText = '', this.updatedAt});
  final String bookId, title, author, reviewText;
  final DateTime? updatedAt;
}

class ReadingHistory {
  const ReadingHistory({this.stories = const [], this.books = const []});
  final List<ReadingStory> stories;
  final List<HistoryBook> books;
  List<ReadingStory> get saved => stories.where((s) => s.completed).toList();

  factory ReadingHistory.merge({required List<HistoryDocument> reviews,
    required List<HistoryDocument> shelf}) {
    final books = shelf.map((doc) {
      final d = doc.data;
      return HistoryBook(documentId: doc.id, reviewId: readingText(d['reviewId']),
        completed: d['status'] == 'completed', updatedAt: doc.updatedAt,
        book: ShelfBook(id: readingText(d['bookId']), title: readingText(d['title']),
          author: readingText(d['author']), cover: readingText(d['cover']),
          publisher: readingText(d['publisher'])));
    }).toList();
    final stories = reviews.map((doc) {
      final d = doc.data;
      final title = readingText(d['bookTitle']);
      final author = readingText(d['author']);
      final linked = books.where((b) => b.reviewId == doc.id).toList();
      HistoryBook? match;
      if (isFreeConversation(doc.id)) {
        // A free chat is a story, never an implicitly registered/read book.
        match = null;
      } else if (linked.length == 1) {
        match = linked.single;
      } else if (linked.isEmpty && readingKey(title).isNotEmpty) {
        // 예전 수동 작성 기록: 제목/저자가 정확하고 후보가 하나일 때만 연결합니다.
        final exact = books.where((b) => readingKey(b.book.title) == readingKey(title)
          && (author.isEmpty || readingKey(b.book.author) == readingKey(author))).toList();
        if (exact.length == 1) match = exact.single;
      }
      final linkedCover = match?.book.cover ?? '';
      return ReadingStory(reviewId: doc.id, bookTitle: title.isEmpty ? '제목 없는 책' : title,
        author: author.isEmpty ? (match?.book.author ?? '') : author,
        title: readingText(d['title']), body: readingText(d['body']),
        status: readingText(d['status']), updatedAt: doc.updatedAt,
        bookId: match?.book.id ?? '',
        coverUrl: linkedCover.isNotEmpty ? linkedCover : readingText(d['cover']));
    }).toList()..sort((a, b) => _recent(a.updatedAt, b.updatedAt));
    return ReadingHistory(stories: List.unmodifiable(stories), books: List.unmodifiable(books));
  }

  /// 완독한 책과 저장 완료 독후감만 추천 근거로 삼습니다.
  /// 이미 읽은 책에 독후감이 있으면 그 기록을 우선 사용합니다.
  List<ReadingSeed> get seeds {
    final result = <ReadingSeed>[];
    final ids = <String>{};
    final titles = <String>{};
    void add(ReadingSeed seed) {
      final titleKey = '${readingKey(seed.title)}|${readingKey(seed.author)}';
      if (seed.title.isEmpty || (seed.bookId.isNotEmpty && ids.contains(seed.bookId))
          || titles.contains(titleKey)) {
        return;
      }
      if (seed.bookId.isNotEmpty) ids.add(seed.bookId);
      titles.add(titleKey);
      result.add(seed);
    }
    for (final story in saved) {
      if (story.freeConversation) continue;
      add(ReadingSeed(bookId: story.bookId, title: story.bookTitle, author: story.author,
        reviewText: '${story.title} ${story.body}', updatedAt: story.updatedAt));
    }
    for (final item in books.where((b) => b.completed)) {
      add(ReadingSeed(bookId: item.book.id, title: item.book.title,
        author: item.book.author, updatedAt: item.updatedAt));
    }
    result.sort((a, b) => _recent(a.updatedAt, b.updatedAt));
    return result;
  }

  bool alreadyHas(ShelfBook candidate) {
    bool same(String id, String title, String author) {
      if (id.isNotEmpty && id == candidate.id) return true;
      return readingKey(title) == readingKey(candidate.title) &&
          (author.isEmpty || candidate.author.isEmpty || readingKey(author) == readingKey(candidate.author));
    }
    return books.any((b) => same(b.book.id, b.book.title, b.book.author)) ||
        saved.any((s) => !s.freeConversation && same(s.bookId, s.bookTitle, s.author));
  }
}

int _recent(DateTime? a, DateTime? b) =>
    (b?.millisecondsSinceEpoch ?? 0).compareTo(a?.millisecondsSinceEpoch ?? 0);
