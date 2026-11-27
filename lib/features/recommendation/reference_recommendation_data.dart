import 'dart:convert';
import '../library/kakao_book_api.dart';
import '../../core/data/reading_history.dart';

enum ReferenceRecommendationKind { sameAuthor, similarGenre }

extension ReferenceRecommendationKindLabel on ReferenceRecommendationKind {
  String get label => switch (this) {
    ReferenceRecommendationKind.sameAuthor => '같은 작가',
    ReferenceRecommendationKind.similarGenre => '비슷한 장르',
  };
}

enum ReferenceGenre { novel, essay, poetry, humanities, psychology, growth, society, science, history, economy, art, children }

extension ReferenceGenreLabel on ReferenceGenre {
  String get label => switch (this) {
    ReferenceGenre.novel => '소설', ReferenceGenre.essay => '에세이',
    ReferenceGenre.poetry => '시', ReferenceGenre.humanities => '인문·철학',
    ReferenceGenre.psychology => '심리', ReferenceGenre.growth => '자기계발',
    ReferenceGenre.society => '사회과학', ReferenceGenre.science => '과학',
    ReferenceGenre.history => '역사', ReferenceGenre.economy => '경제·경영',
    ReferenceGenre.art => '예술', ReferenceGenre.children => '어린이',
  };
  String get query => switch (this) {
    ReferenceGenre.poetry => '시집', ReferenceGenre.humanities => '인문 철학',
    ReferenceGenre.economy => '경제 경영', ReferenceGenre.children => '어린이 동화',
    _ => label,
  };
}

/// Kakao does not supply a category field. These are transparent keyword-based
/// estimates from the book's title/introduction, never an invented catalog label.
ReferenceGenre? inferReferenceGenre(ShelfBook book) {
  final text = '${book.title} ${book.contents}'.toLowerCase();
  const strong = <ReferenceGenre, List<String>>{
    ReferenceGenre.novel: ['장편소설', '장편 소설', '단편소설', '단편 소설', '소설집', '한국소설', '일본소설', '소설가'],
    ReferenceGenre.essay: ['에세이', '산문집', '수필집'],
    ReferenceGenre.poetry: ['시집', '시선집', '시 전집'],
    ReferenceGenre.children: ['그림책', '어린이를 위한', '어린이 동화', '아동문학'],
  };
  for (final entry in strong.entries) {
    if (entry.value.any(text.contains)) return entry.key;
  }
  const words = <ReferenceGenre, List<String>>{
    ReferenceGenre.novel: ['소설', '미스터리', '판타지'],
    ReferenceGenre.essay: ['산문', '수필'],
    ReferenceGenre.humanities: ['인문학', '철학', '철학자'],
    ReferenceGenre.psychology: ['심리학', '심리 상담', '심리상담'],
    ReferenceGenre.growth: ['자기계발', '자기 계발', '시간 관리', '성공 습관'],
    ReferenceGenre.society: ['사회학', '사회과학', '정치학', '사회 문제'],
    ReferenceGenre.science: ['과학', '물리학', '생물학', '천문학', '화학'],
    ReferenceGenre.history: ['역사', '한국사', '세계사', '조선사'],
    ReferenceGenre.economy: ['경제', '경영', '재테크', '금융', '주식 투자'],
    ReferenceGenre.art: ['미술', '음악사', '예술', '사진집'],
    ReferenceGenre.children: ['동화', '어린이'],
  };
  ReferenceGenre? best;
  var score = 0;
  for (final entry in words.entries) {
    final count = entry.value.where(text.contains).length;
    if (count > score) { score = count; best = entry.key; }
  }
  return best;
}

bool sameReferenceBook(ShelfBook a, ShelfBook b) {
  if (a.id.isNotEmpty && a.id == b.id) return true;
  return readingKey(a.title).isNotEmpty && readingKey(a.title) == readingKey(b.title) &&
    (a.author.isEmpty || b.author.isEmpty || readingKey(a.author) == readingKey(b.author));
}

class ReferenceShelfEntry {
  const ReferenceShelfEntry({required this.book, required this.completed,
    this.completedAt, this.registeredAt});
  final ShelfBook book;
  final bool completed;
  final DateTime? completedAt, registeredAt;
}

List<ShelfBook> recentRecommendationBooks(Iterable<ReferenceShelfEntry> entries) {
  final finished = entries.where((e) => e.completed && e.completedAt != null &&
    e.book.title.trim().isNotEmpty).toList()
    ..sort((a, b) {
      final time = b.completedAt!.compareTo(a.completedAt!);
      return time != 0 ? time : a.book.documentId.compareTo(b.book.documentId);
    });
  final books = <ShelfBook>[];
  for (final entry in finished) {
    if (books.any((book) => sameReferenceBook(book, entry.book))) continue;
    books.add(entry.book);
    if (books.length == 3) break;
  }
  return List.unmodifiable(books);
}

class ReferenceRecommendationShelf {
  const ReferenceRecommendationShelf({required this.entries, this.nickname = ''});
  final List<ReferenceShelfEntry> entries;
  final String nickname;
  List<ShelfBook> get recent => recentRecommendationBooks(entries);
  List<ShelfBook> get allBooks => entries.map((entry) => entry.book).toList();
}

class ReferenceRecommendedBook {
  const ReferenceRecommendedBook({required this.book, required this.reference,
    required this.kind, required this.reason, this.genre});
  final ShelfBook book, reference;
  final ReferenceRecommendationKind kind;
  final ReferenceGenre? genre;
  final String reason;
  ReferenceRecommendedBook withReason(String value) => ReferenceRecommendedBook(
    book: book, reference: reference, kind: kind, genre: genre, reason: value);
}

class ReferenceRecommendations {
  const ReferenceRecommendations({required this.books, this.unclassified = const [], this.warning});
  final List<ReferenceRecommendedBook> books;
  final List<ShelfBook> unclassified;
  final String? warning;
}

/// AI only supplies prose for an already selected list; it cannot select, add,
/// reorder or alter a book. Private conversations and reviews are not included.
Map<String, dynamic> referenceReasonInput(List<ReferenceRecommendedBook> items) => {
  'books': items.map((item) => {
    'id': item.book.id,
    'reference': {'title': item.reference.title, 'author': item.reference.author,
      'description': item.reference.contents.length > 600
        ? item.reference.contents.substring(0, 600) : item.reference.contents},
    'candidate': {'title': item.book.title, 'author': item.book.author,
      'description': item.book.contents.length > 600 ? item.book.contents.substring(0, 600) : item.book.contents},
    'connection': item.kind.label, 'search_category': item.genre?.label,
    'verified_reason': item.reason,
  }).toList(),
};

List<ReferenceRecommendedBook> applyReferenceReasons(String raw, List<ReferenceRecommendedBook> items) {
  if (raw.length > 16000) throw const FormatException('추천 설명이 너무 길어요.');
  final Object? decoded = jsonDecode(raw);
  if (decoded is! Map || decoded['reasons'] is! List) {
    throw const FormatException('추천 설명을 읽지 못했어요.');
  }
  final reasons = <String, String>{};
  final known = items.map((item) => item.book.id).toSet();
  for (final row in (decoded['reasons'] as List).take(30)) {
    if (row is! Map) continue;
    final id = row['id'], reason = row['reason'];
    if (id is! String || !known.contains(id) || reason is! String || reason.trim().isEmpty || reason.length > 180) continue;
    reasons.putIfAbsent(id, () => reason.trim().replaceAll(RegExp(r'\s+'), ' '));
  }
  if (reasons.isEmpty) throw const FormatException('추천 설명을 확인하지 못했어요.');
  return List.unmodifiable(items.map((item) => item.withReason(reasons[item.book.id] ?? item.reason)));
}
