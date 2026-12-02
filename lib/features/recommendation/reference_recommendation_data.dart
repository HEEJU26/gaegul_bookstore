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
/// 수정: 2026-12-01 15:30 · 박건준
/// 클래스: ReferenceShelfEntry
/// 목적: 추천 화면이 쓰는 서재 책 한 권(문서 id·완독 여부·시각).
class ReferenceShelfEntry {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 15:30 · 박건준
  /// 함수: ReferenceShelfEntry
  /// 목적: 서재 책 값을 만든다.
  /// 인자: book — 책
  ///       completed — 다 읽었으면 true
  ///       completedAt — 완독 시각
  ///       registeredAt — 등록 시각
  ///       documentId — 서재 책 문서 id(서버 추천의 기준 책 id). 비면 책의
  ///       `documentId`
  const ReferenceShelfEntry({required this.book, required this.completed,
    this.completedAt, this.registeredAt, String? documentId}) : _documentId = documentId;
  final ShelfBook book;
  final bool completed;
  final DateTime? completedAt, registeredAt;
  final String? _documentId;

  /// 작성: 2026-12-01 15:30 · 박건준
  /// 함수: documentId
  /// 목적: 서재 책 문서 id를 돌려준다.
  String get documentId => _documentId ?? book.documentId;
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 15:30 · 박건준
/// 함수: recentRecommendationEntries
/// 목적: 기준 책 후보 최대 3권을 고른다. 다 읽은 책을 완독 시각이 최근인
///       순서로 먼저, 모자라면 읽는 중인 책을 등록이 최근인 순서로 더한다(같은
///       책은 한 번).
/// 인자: entries — 서재 책
/// 반환: 최대 3권
List<ReferenceShelfEntry> recentRecommendationEntries(Iterable<ReferenceShelfEntry> entries) {
  final finished = entries.where((e) => e.completed && e.completedAt != null &&
    e.book.title.trim().isNotEmpty).toList()
    ..sort((a, b) {
      final time = b.completedAt!.compareTo(a.completedAt!);
      return time != 0 ? time : a.documentId.compareTo(b.documentId);
    });
  final reading = entries.where((e) => !e.completed && e.book.title.trim().isNotEmpty).toList()
    ..sort((a, b) => (b.registeredAt?.millisecondsSinceEpoch ?? 0).compareTo(a.registeredAt?.millisecondsSinceEpoch ?? 0));
  final picked = <ReferenceShelfEntry>[];
  for (final entry in [...finished, ...reading]) {
    if (picked.any((p) => sameReferenceBook(p.book, entry.book))) continue;
    picked.add(entry);
    if (picked.length == 3) break;
  }
  return List.unmodifiable(picked);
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
  /// 수정: 2026-12-01 15:30 · 박건준
  /// 함수: recent
  /// 목적: 기준 책 후보 최대 3권(`recentRecommendationEntries`).
  List<ReferenceShelfEntry> get recent => recentRecommendationEntries(entries);

  /// 작성: 기존 개발팀
  /// 함수: allBooks
  /// 목적: 서재의 모든 책.
  List<ShelfBook> get allBooks => entries.map((entry) => entry.book).toList();
}
