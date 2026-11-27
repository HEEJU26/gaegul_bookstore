import '../../core/data/reading_history.dart';

enum ArchiveFilter { all, reviews, unwritten }

/// 조회한 책과 독후감을 묶는 화면 전용 모델입니다. Firestore에 저장하지 않습니다.
class ArchiveEntry {
  const ArchiveEntry({this.shelfBook, this.story});

  final HistoryBook? shelfBook;
  final ReadingStory? story;

  String get id => shelfBook != null
    ? 'book:${shelfBook!.documentId}' : 'review:${story!.reviewId}';
  String get title => shelfBook?.book.title ?? story?.bookTitle ?? '제목 없는 책';
  String get author {
    final value = shelfBook?.book.author ?? '';
    return value.isNotEmpty ? value : story?.author ?? '';
  }
  String get publisher => shelfBook?.book.publisher ?? '';
  String get cover {
    final value = shelfBook?.book.cover ?? '';
    return value.isNotEmpty ? value : story?.coverUrl ?? '';
  }
  // 기존 흐름에서는 완독한 뒤에 대화/독후감을 시작합니다.
  bool get finishedReading => (shelfBook?.completed ?? false) || story != null;
  bool get hasReview => story?.completed ?? false;
  bool get unwritten => finishedReading && !hasReview;
  String get readingLabel => finishedReading ? '완독' : '읽는 중';
  String get writingHint => hasReview || !finishedReading ? ''
    : story?.status == 'draft' ? '작성 중인 이야기를 이어 써 보세요'
    : story?.status == 'chat' ? '개굴이와 나누던 대화를 이어가요'
    : '아직 이야기를 적지 않았어요';
  DateTime? get updatedAt {
    final a = shelfBook?.updatedAt;
    final b = story?.updatedAt;
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }
}

List<ArchiveEntry> archiveEntries(ReadingHistory history) {
  final usedReviews = <String>{};
  final reviewIds = history.stories.map((story) => story.reviewId).toSet();
  final entries = <ArchiveEntry>[];
  for (final book in history.books) {
    ReadingStory? story;
    final direct = history.stories.where((s) => s.reviewId == book.reviewId).toList();
    final directBookCount = history.books.where((b) => b.reviewId == book.reviewId).length;
    if (direct.length == 1 && directBookCount == 1) {
      story = direct.single;
    } else if (direct.isEmpty && book.book.id.isNotEmpty &&
        !reviewIds.contains(book.reviewId) &&
        history.books.where((b) => b.book.id == book.book.id).length == 1) {
      // ReadingHistory가 이미 확인한 예전 기록의 연결만 재사용합니다.
      // 다른 책에 명시적으로 연결된 독후감은 가져오지 않습니다.
      final legacy = history.stories.where((s) => s.bookId == book.book.id &&
        !usedReviews.contains(s.reviewId) &&
        !history.books.any((b) => b.reviewId == s.reviewId)).toList();
      if (legacy.length == 1) story = legacy.single;
    }
    if (story != null) usedReviews.add(story.reviewId);
    entries.add(ArchiveEntry(shelfBook: book, story: story));
  }
  for (final story in history.stories) {
    if (!usedReviews.contains(story.reviewId)) entries.add(ArchiveEntry(story: story));
  }
  entries.sort((a, b) {
    final recent = (b.updatedAt?.millisecondsSinceEpoch ?? 0)
      .compareTo(a.updatedAt?.millisecondsSinceEpoch ?? 0);
    return recent != 0 ? recent : a.id.compareTo(b.id);
  });
  return entries;
}

String _searchKey(String value) => value.toLowerCase().replaceAll(RegExp(r'\s+'), '');

List<ArchiveEntry> filterArchive(List<ArchiveEntry> entries,
    {ArchiveFilter filter = ArchiveFilter.all, String query = ''}) {
  final needle = _searchKey(query);
  return entries.where((entry) {
    if (filter == ArchiveFilter.reviews && !entry.hasReview) return false;
    if (filter == ArchiveFilter.unwritten && !entry.unwritten) return false;
    if (needle.isEmpty) return true;
    // 필드 사이를 이어 붙여 생기는 엉뚱한 검색 일치를 피합니다.
    return [entry.title, entry.author, entry.story?.title ?? '', entry.story?.body ?? '']
      .any((value) => _searchKey(value).contains(needle));
  }).toList();
}
