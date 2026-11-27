import 'dart:convert';
import '../library/kakao_book_api.dart';
import '../../core/data/reading_history.dart';

/// 작성: 기존 개발팀
/// 클래스: ReferenceRecommendationKind
/// 목적: 취향 저격 추천 방식(같은 작가, 비슷한 장르).
enum ReferenceRecommendationKind { sameAuthor, similarGenre }

/// 작성: 기존 개발팀
/// 클래스: ReferenceRecommendationKindLabel
/// 목적: 추천 방식의 화면 이름.
extension ReferenceRecommendationKindLabel on ReferenceRecommendationKind {
  /// 작성: 기존 개발팀
  /// 함수: label
  /// 목적: 추천 방식 이름을 돌려준다.
  String get label => switch (this) {
    ReferenceRecommendationKind.sameAuthor => '같은 작가',
    ReferenceRecommendationKind.similarGenre => '비슷한 장르',
  };
}

/// 작성: 기존 개발팀
/// 클래스: ReferenceGenre
/// 목적: 비슷한 장르 추천에 쓰는 분야 12가지.
enum ReferenceGenre { novel, essay, poetry, humanities, psychology, growth, society, science, history, economy, art, children }

/// 작성: 기존 개발팀
/// 클래스: ReferenceGenreLabel
/// 목적: 분야의 화면 이름과 카카오 검색어.
extension ReferenceGenreLabel on ReferenceGenre {
  /// 작성: 기존 개발팀
  /// 함수: label
  /// 목적: 분야 이름을 돌려준다.
  String get label => switch (this) {
    ReferenceGenre.novel => '소설', ReferenceGenre.essay => '에세이',
    ReferenceGenre.poetry => '시', ReferenceGenre.humanities => '인문·철학',
    ReferenceGenre.psychology => '심리', ReferenceGenre.growth => '자기계발',
    ReferenceGenre.society => '사회과학', ReferenceGenre.science => '과학',
    ReferenceGenre.history => '역사', ReferenceGenre.economy => '경제·경영',
    ReferenceGenre.art => '예술', ReferenceGenre.children => '어린이',
  };

  /// 작성: 기존 개발팀
  /// 함수: query
  /// 목적: 분야를 찾을 카카오 검색어를 돌려준다(시는 "시집" 등 일부만 따로).
  String get query => switch (this) {
    ReferenceGenre.poetry => '시집', ReferenceGenre.humanities => '인문 철학',
    ReferenceGenre.economy => '경제 경영', ReferenceGenre.children => '어린이 동화',
    _ => label,
  };
}

/// 작성: 기존 개발팀
/// 함수: inferReferenceGenre
/// 목적: 책 제목·소개의 낱말로 분야를 추정한다. 카카오가 분야 필드를 주지
///       않으므로, 확인된 목록 분류가 아니라 드러난 낱말 기준의 추정이다.
///       1. 강한 낱말(장편소설·에세이·시집·그림책 등)이 있으면 그 분야
///       2. 아니면 분야별 낱말이 가장 많이 나온 분야
/// 인자: book — 책
/// 반환: 분야. 낱말이 없으면 null
/// 근거: 미확인 — 분야별 낱말 목록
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

/// 작성: 기존 개발팀
/// 함수: sameReferenceBook
/// 목적: 두 책이 같은 책인지 판단한다(id 같음, 또는 제목이 같고 저자가 같거나
///       한쪽이 빔).
/// 인자: a — 책 하나
///       b — 다른 책
bool sameReferenceBook(ShelfBook a, ShelfBook b) {
  if (a.id.isNotEmpty && a.id == b.id) return true;
  return readingKey(a.title).isNotEmpty && readingKey(a.title) == readingKey(b.title) &&
    (a.author.isEmpty || b.author.isEmpty || readingKey(a.author) == readingKey(b.author));
}

/// 작성: 기존 개발팀
/// 클래스: ReferenceShelfEntry
/// 목적: 추천 화면이 쓰는 서재 책 한 권(완독 여부·시각).
class ReferenceShelfEntry {
  /// 작성: 기존 개발팀
  /// 함수: ReferenceShelfEntry
  /// 목적: 서재 책 값을 만든다.
  /// 인자: book — 책
  ///       completed — 다 읽었으면 true
  ///       completedAt — 완독 시각
  ///       registeredAt — 등록 시각
  const ReferenceShelfEntry({required this.book, required this.completed,
    this.completedAt, this.registeredAt});
  final ShelfBook book;
  final bool completed;
  final DateTime? completedAt, registeredAt;
}

/// 작성: 기존 개발팀
/// 함수: recentRecommendationBooks
/// 목적: 최근에 다 읽은 책 3권을 고른다(완독 시각이 있는 책만, 같은 책은 한
///       번).
/// 인자: entries — 서재 책
/// 반환: 최근 완독순 최대 3권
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

/// 작성: 기존 개발팀
/// 클래스: ReferenceRecommendationShelf
/// 목적: 추천 화면이 읽은 서재와 닉네임.
class ReferenceRecommendationShelf {
  /// 작성: 기존 개발팀
  /// 함수: ReferenceRecommendationShelf
  /// 목적: 서재 값을 만든다.
  /// 인자: entries — 서재 책(최근 등록순)
  ///       nickname — 가입 닉네임. 없으면 빈 문자열
  const ReferenceRecommendationShelf({required this.entries, this.nickname = ''});
  final List<ReferenceShelfEntry> entries;
  final String nickname;

  /// 작성: 기존 개발팀
  /// 함수: recent
  /// 목적: 최근에 다 읽은 책 3권.
  List<ShelfBook> get recent => recentRecommendationBooks(entries);

  /// 작성: 기존 개발팀
  /// 함수: allBooks
  /// 목적: 서재의 모든 책.
  List<ShelfBook> get allBooks => entries.map((entry) => entry.book).toList();
}

/// 작성: 기존 개발팀
/// 클래스: ReferenceRecommendedBook
/// 목적: 추천 책 한 권과 기준 책·추천 방식·분야·이유.
class ReferenceRecommendedBook {
  /// 작성: 기존 개발팀
  /// 함수: ReferenceRecommendedBook
  /// 목적: 추천 책 값을 만든다.
  /// 인자: book — 추천 책
  ///       reference — 기준 책
  ///       kind — 추천 방식
  ///       reason — 추천 이유
  ///       genre — 추정 분야. 모르면 null
  const ReferenceRecommendedBook({required this.book, required this.reference,
    required this.kind, required this.reason, this.genre});
  final ShelfBook book, reference;
  final ReferenceRecommendationKind kind;
  final ReferenceGenre? genre;
  final String reason;

  /// 작성: 기존 개발팀
  /// 함수: withReason
  /// 목적: 이유만 바꾼 새 값을 만든다.
  /// 인자: value — 새 이유
  ReferenceRecommendedBook withReason(String value) => ReferenceRecommendedBook(
    book: book, reference: reference, kind: kind, genre: genre, reason: value);
}

/// 작성: 기존 개발팀
/// 클래스: ReferenceRecommendations
/// 목적: 취향 저격 추천 결과(책, 분야를 모르는 기준 책, 안내).
class ReferenceRecommendations {
  /// 작성: 기존 개발팀
  /// 함수: ReferenceRecommendations
  /// 목적: 결과 값을 만든다.
  /// 인자: books — 추천 책(최대 6권)
  ///       unclassified — 분야를 추정하지 못해 사용자가 골라야 하는 기준 책
  ///       warning — 일부 실패 안내. 없으면 null
  const ReferenceRecommendations({required this.books, this.unclassified = const [], this.warning});
  final List<ReferenceRecommendedBook> books;
  final List<ShelfBook> unclassified;
  final String? warning;
}

/// 작성: 기존 개발팀
/// 함수: referenceReasonInput
/// 목적: 추천 이유를 쓰는 AI에 넘길 자료를 만든다. AI는 이미 고른 목록의 글만
///       쓰며 책을 고르거나, 더하거나, 순서를 바꾸거나, 고치지 못한다. 사용자
///       대화와 이야기는 넣지 않는다.
/// 인자: items — 추천 책
/// 반환: 책마다 id, 기준 책·후보 책의 제목·저자·소개(600자까지), 연결 방식,
///       분야, 확인된 이유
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

/// 작성: 기존 개발팀
/// 함수: applyReferenceReasons
/// 목적: AI가 쓴 이유(JSON)를 검사해 아는 id에만 붙인다. 180자를 넘거나 빈
///       이유는 버리고, 없으면 원래 이유를 쓴다.
/// 인자: raw — AI 응답 글
///       items — 추천 책
/// 반환: 이유를 바꾼 목록. 쓸 이유가 하나도 없으면 `FormatException`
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
