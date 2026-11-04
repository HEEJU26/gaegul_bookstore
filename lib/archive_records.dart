import 'package:cloud_firestore/cloud_firestore.dart';
import 'conversation_kind.dart';

String archiveText(Object? value) => value is String ? value.trim() : '';
DateTime? archiveDate(Object? value) => value is Timestamp ? value.toDate().toLocal()
  : value is DateTime ? value.toLocal() : null;
String _key(String value) => value.toLowerCase().replaceAll(RegExp(r'\s+'), '');

class ArchiveDocument {
  const ArchiveDocument(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;
  String text(String field) => archiveText(data[field]);
  DateTime? date(String field) => archiveDate(data[field]);
  DateTime? get recordedAt => date('createdAt') ?? date('updatedAt');
  DateTime? get updatedAt => date('updatedAt') ?? date('createdAt');
}

class ArchiveStoryGroup {
  const ArchiveStoryGroup({required this.key, required this.title, required this.author,
    required this.stories, this.book, this.freeConversation = false});
  final String key, title, author;
  final ArchiveDocument? book;
  /// Ordered by creation time; editing an old story does not move its page.
  final List<ArchiveDocument> stories;
  final bool freeConversation;
  bool get completedBook => book?.text('status') == 'completed';
  bool get readingBook => book != null && !completedBook;
  String get cover => book?.text('cover') ?? '';
  String get colorSeed => book?.text('reviewId') ?? stories.first.id;
  DateTime? get latestAt => stories.map((s) => s.updatedAt)
    .whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
  ArchiveDocument get representative {
    final candidates = completedBook
      ? stories.where((s) => s.text('status') == 'completed').toList() : <ArchiveDocument>[];
    final rows = candidates.isEmpty ? [...stories] : candidates;
    rows.sort((a, b) => _recent(a.updatedAt, b.updatedAt));
    return rows.first;
  }
}

int _recent(DateTime? a, DateTime? b) =>
  (b?.millisecondsSinceEpoch ?? 0).compareTo(a?.millisecondsSinceEpoch ?? 0);

/// Use the original review link first, then an unambiguous title/author match.
/// No optional bookNotes/sessions read is needed to display the archive.
List<ArchiveStoryGroup> groupArchiveStories({required List<ArchiveDocument> books,
    required List<ArchiveDocument> reviews}) {
  final groups = <String, List<ArchiveDocument>>{};
  final bookLinks = <String, ArchiveDocument?>{};
  for (final story in reviews) {
    final free = isFreeConversation(story.id);
    ArchiveDocument? book;
    if (!free) {
      final direct = books.where((b) => b.text('reviewId') == story.id).toList();
      if (direct.length == 1) {
        book = direct.single;
      } else if (direct.isEmpty && story.text('bookTitle').isNotEmpty) {
        final exact = books.where((b) => _key(b.text('title')) == _key(story.text('bookTitle')) &&
          _key(b.text('author')) == _key(story.text('author'))).toList();
        if (exact.length == 1) book = exact.single;
      }
    }
    final groupKey = free ? 'free-conversations' : book != null ? 'book:${book.id}'
      : 'unlinked:${_key(story.text('bookTitle'))}|${_key(story.text('author'))}';
    groups.putIfAbsent(groupKey, () => []).add(story);
    bookLinks[groupKey] = book;
  }
  final result = <ArchiveStoryGroup>[];
  for (final entry in groups.entries) {
    final stories = entry.value..sort((a, b) {
      final order = (a.recordedAt?.millisecondsSinceEpoch ?? 0)
        .compareTo(b.recordedAt?.millisecondsSinceEpoch ?? 0);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    final book = bookLinks[entry.key];
    final free = entry.key == 'free-conversations';
    final title = book?.text('title') ?? stories.first.text('bookTitle');
    result.add(ArchiveStoryGroup(key: entry.key, book: book,
      title: free ? '개굴이와 자유 이야기' : title.isEmpty ? '책 이름 없는 이야기' : title,
      author: book?.text('author') ?? stories.first.text('author'),
      stories: List.unmodifiable(stories), freeConversation: free));
  }
  result.sort((a, b) {
    final order = _recent(a.latestAt, b.latestAt);
    return order == 0 ? a.key.compareTo(b.key) : order;
  });
  return List.unmodifiable(result);
}

String archiveStoryTitle(ArchiveDocument story) => story.text('title').isNotEmpty
  ? story.text('title') : story.text('status') == 'chat' ? '나누던 이야기 이어가기' : '제목 없는 이야기';
String archiveUserWords(ArchiveDocument story) {
  final messages = story.data['messages'];
  if (messages is! List) return '';
  for (final message in messages.reversed.whereType<Map>()) {
    if (message['role'] == 'user' && archiveText(message['content']).isNotEmpty) return archiveText(message['content']);
  }
  return '';
}
String archiveFrogWords(ArchiveDocument story) {
  final messages = story.data['messages'];
  if (messages is! List) return '';
  for (final message in messages.reversed.whereType<Map>()) {
    if (message['role'] == 'assistant' && archiveText(message['content']).isNotEmpty) return archiveText(message['content']);
  }
  return '';
}
String archiveHighlight(ArchiveDocument story) {
  final body = story.data['body'];
  final marks = story.data['highlights'];
  if (body is! String || marks is! List) return '';
  for (final mark in marks.whereType<Map>()) {
    final start = mark['start'], end = mark['end'];
    if (start is int && end is int && start >= 0 && end > start && end <= body.length) {
      return body.substring(start, end).trim();
    }
  }
  return '';
}
String archivePreview(ArchiveDocument story) {
  final highlight = archiveHighlight(story);
  if (highlight.isNotEmpty) return highlight;
  if (story.text('body').isNotEmpty) return story.text('body');
  final user = archiveUserWords(story);
  return user.isEmpty ? '개굴이와 첫 이야기를 나눠 보세요.' : user;
}
