import 'package:cloud_firestore/cloud_firestore.dart';

/// 작성: 기존 개발팀
/// 함수: archiveText
/// 목적: 문서 값이 문자열이면 앞뒤 공백을 지워 돌려준다.
/// 인자: value — 문서 값
/// 반환: 문자열이 아니면 빈 문자열
String archiveText(Object? value) => value is String ? value.trim() : '';

/// 작성: 기존 개발팀
/// 함수: archiveDate
/// 목적: 문서 시각 값을 기기 시간으로 바꾼다.
/// 인자: value — `Timestamp` 또는 `DateTime`
/// 반환: 시각. 다른 값이면 null
DateTime? archiveDate(Object? value) => value is Timestamp ? value.toDate().toLocal()
  : value is DateTime ? value.toLocal() : null;

/// 작성: 기존 개발팀
/// 함수: _key
/// 목적: 제목·저자 비교용 열쇠(소문자, 공백 제거).
/// 인자: value — 제목 또는 저자
String _key(String value) => value.toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// 작성: 기존 개발팀
/// 클래스: ArchiveDocument
/// 목적: 기록 보관소가 다루는 Firestore 문서 하나(서재 책 또는 이야기).
class ArchiveDocument {
  /// 작성: 기존 개발팀
  /// 함수: ArchiveDocument
  /// 목적: 문서 값을 만든다.
  /// 인자: id — 문서 id
  ///       data — 문서 필드
  const ArchiveDocument(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;

  /// 작성: 기존 개발팀
  /// 함수: text
  /// 목적: 문자열 필드를 읽는다.
  /// 인자: field — 필드 이름
  String text(String field) => archiveText(data[field]);

  /// 작성: 기존 개발팀
  /// 함수: date
  /// 목적: 시각 필드를 읽는다.
  /// 인자: field — 필드 이름
  DateTime? date(String field) => archiveDate(data[field]);

  /// 작성: 기존 개발팀
  /// 함수: recordedAt
  /// 목적: 기록한 시각(생성 시각, 없으면 수정 시각).
  DateTime? get recordedAt => date('createdAt') ?? date('updatedAt');

  /// 작성: 기존 개발팀
  /// 함수: updatedAt
  /// 목적: 마지막으로 고친 시각(수정 시각, 없으면 생성 시각).
  DateTime? get updatedAt => date('updatedAt') ?? date('createdAt');
}

/// 작성: 기존 개발팀
/// 수정: 2026-11-27 21:23 · 박건준
/// 클래스: ArchiveStoryGroup
/// 목적: 같은 책(또는 연결되지 않은 같은 제목·저자)의 이야기 묶음.
class ArchiveStoryGroup {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:23 · 박건준
  /// 함수: ArchiveStoryGroup
  /// 목적: 이야기 묶음을 만든다.
  /// 인자: key — 묶음 열쇠(`book:{id}`, `unlinked:제목|저자`)
  ///       title — 묶음 제목
  ///       author — 저자
  ///       stories — 이야기(기록한 순서)
  ///       book — 연결된 서재 책. 없으면 null
  const ArchiveStoryGroup({required this.key, required this.title, required this.author,
    required this.stories, this.book});
  final String key, title, author;
  final ArchiveDocument? book;

  /// 기록한 순서. 예전 이야기를 고쳐도 그 장의 순서는 바뀌지 않는다
  final List<ArchiveDocument> stories;

  /// 작성: 기존 개발팀
  /// 함수: completedBook
  /// 목적: 연결된 책을 다 읽었는지 알려 준다.
  bool get completedBook => book?.text('status') == 'completed';

  /// 작성: 기존 개발팀
  /// 함수: readingBook
  /// 목적: 연결된 책을 읽는 중인지 알려 준다.
  bool get readingBook => book != null && !completedBook;

  /// 작성: 기존 개발팀
  /// 함수: cover
  /// 목적: 연결된 책의 표지 주소. 없으면 빈 문자열.
  String get cover => book?.text('cover') ?? '';

  /// 작성: 기존 개발팀
  /// 함수: colorSeed
  /// 목적: 책등 색을 고를 씨앗(책의 `reviewId`, 없으면 첫 이야기 id).
  String get colorSeed => book?.text('reviewId') ?? stories.first.id;

  /// 작성: 기존 개발팀
  /// 함수: latestAt
  /// 목적: 묶음에서 가장 최근에 고친 시각.
  DateTime? get latestAt => stories.map((s) => s.updatedAt)
    .whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  /// 작성: 기존 개발팀
  /// 함수: representative
  /// 목적: 묶음을 대표할 이야기를 고른다. 다 읽은 책이면 저장을 마친 이야기
  ///       중, 아니면 전체 중 가장 최근에 고친 것.
  ArchiveDocument get representative {
    final candidates = completedBook
      ? stories.where((s) => s.text('status') == 'completed').toList() : <ArchiveDocument>[];
    final rows = candidates.isEmpty ? [...stories] : candidates;
    rows.sort((a, b) => _recent(a.updatedAt, b.updatedAt));
    return rows.first;
  }
}

/// 작성: 기존 개발팀
/// 함수: _recent
/// 목적: 최근 시각이 앞에 오도록 정렬 비교값을 돌려준다.
/// 인자: a — 앞 항목 시각
///       b — 뒤 항목 시각
int _recent(DateTime? a, DateTime? b) =>
  (b?.millisecondsSinceEpoch ?? 0).compareTo(a?.millisecondsSinceEpoch ?? 0);

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 함수: groupArchiveStories
/// 목적: 이야기를 책별 묶음으로 나눈다.
///       1. 책 문서의 `reviewId`가 이 이야기를 가리키는 책이 하나면 그 책
///       2. 없으면 제목·저자가 정확히 같은 책이 하나일 때만 그 책
///       기록 보관소를 보여 주는 데 `bookNotes/sessions` 읽기는 필요 없다.
/// 인자: books — 서재 책 문서
///       reviews — 이야기 문서
/// 반환: 최근에 고친 묶음 순서의 바꿀 수 없는 목록
List<ArchiveStoryGroup> groupArchiveStories({required List<ArchiveDocument> books,
    required List<ArchiveDocument> reviews}) {
  final groups = <String, List<ArchiveDocument>>{};
  final bookLinks = <String, ArchiveDocument?>{};
  for (final story in reviews) {
    ArchiveDocument? book;
    final direct = books.where((b) => story.text('bookId').isNotEmpty && b.id == story.text('bookId')).toList();
    if (direct.length == 1) {
      book = direct.single;
    } else if (direct.isEmpty && story.text('bookTitle').isNotEmpty) {
      final exact = books.where((b) => _key(b.text('title')) == _key(story.text('bookTitle')) &&
        _key(b.text('author')) == _key(story.text('author'))).toList();
      if (exact.length == 1) book = exact.single;
    }
    final groupKey = book != null ? 'book:${book.id}'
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
    final title = book?.text('title') ?? stories.first.text('bookTitle');
    result.add(ArchiveStoryGroup(key: entry.key, book: book,
      title: title.isEmpty ? '책 이름 없는 이야기' : title,
      author: book?.text('author') ?? stories.first.text('author'),
      stories: List.unmodifiable(stories)));
  }
  result.sort((a, b) {
    final order = _recent(a.latestAt, b.latestAt);
    return order == 0 ? a.key.compareTo(b.key) : order;
  });
  return List.unmodifiable(result);
}

/// 작성: 기존 개발팀
/// 함수: archiveStoryTitle
/// 목적: 목록에 보일 이야기 제목. 제목이 없으면 대화 중인지에 따라 정해 둔
///       문구를 쓴다.
/// 인자: story — 이야기 문서
String archiveStoryTitle(ArchiveDocument story) => story.text('title').isNotEmpty
  ? story.text('title') : story.text('status') == 'chat' ? '나누던 이야기 이어가기' : '제목 없는 이야기';

/// 작성: 기존 개발팀
/// 수정: 2026-11-30 20:29 · 박건준
/// 함수: archiveUserWords
/// 목적: 이야기의 마지막 사용자 말을 꺼낸다. 대화 메시지는 세션에 있으므로
///       서버가 이야기 문서에 남긴 미리보기(`conversationPreview.lastUserWords`)를
///       쓴다.
/// 인자: story — 이야기 문서
/// 반환: 마지막 사용자 말. 없으면 빈 문자열
String archiveUserWords(ArchiveDocument story) {
  final preview = story.data['conversationPreview'];
  return preview is Map ? archiveText(preview['lastUserWords']) : '';
}

/// 작성: 기존 개발팀
/// 함수: archiveHighlight
/// 목적: 이야기의 첫 형광펜 구간 글을 꺼낸다.
/// 인자: story — 이야기 문서
/// 반환: 형광펜 글. 없거나 위치가 맞지 않으면 빈 문자열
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

/// 작성: 기존 개발팀
/// 함수: archivePreview
/// 목적: 목록에 보일 미리보기 한 줄을 고른다(형광펜 글 → 본문 → 마지막
///       사용자 말 → 안내 문구 순).
/// 인자: story — 이야기 문서
String archivePreview(ArchiveDocument story) {
  final highlight = archiveHighlight(story);
  if (highlight.isNotEmpty) return highlight;
  if (story.text('body').isNotEmpty) return story.text('body');
  final user = archiveUserWords(story);
  return user.isEmpty ? '개굴이와 첫 이야기를 나눠 보세요.' : user;
}

/// 작성: 2026-12-02 01:16 · 박건준
/// 함수: archiveLastTalks
/// 목적: 책마다 마지막으로 이야기한 시각을 하루 카드로 모은다. 대화를 마치면
///       그날 하루 카드가 만들어지거나 갱신되므로 하루 카드의 마지막 갱신
///       시각(없으면 만든 시각)을 마지막 대화 시각으로 본다.
/// 인자: entries — 하루 카드 문서(`bookId`, `updatedAt`, `createdAt`)
/// 반환: 서재 책 문서 id → 마지막 대화 시각
/// 근거: 기획 — 12c 결정 "최근 읽은 책: 마지막 대화 시각 → 다 읽은 날 →
///       등록일". 세션 구독을 홈에 더하지 않으려고 하루 카드를 쓴다
Map<String, DateTime> archiveLastTalks(Iterable<ArchiveDocument> entries) {
  final talks = <String, DateTime>{};
  for (final entry in entries) {
    final bookId = entry.text('bookId');
    final at = entry.date('updatedAt') ?? entry.date('createdAt');
    if (bookId.isEmpty || at == null) continue;
    final known = talks[bookId];
    if (known == null || at.isAfter(known)) talks[bookId] = at;
  }
  return talks;
}

/// 작성: 2026-12-02 01:16 · 박건준
/// 함수: archiveRecentReadAt
/// 목적: 책을 "최근 읽은" 시각. 마지막 대화 시각, 없으면 다 읽은 날, 없으면
///       등록일.
/// 인자: book — 서재 책 문서 필드
///       lastTalk — 그 책의 마지막 대화 시각(`archiveLastTalks`). 없으면 null
/// 반환: 시각. 셋 다 없으면 null
DateTime? archiveRecentReadAt(Map<String, dynamic> book, DateTime? lastTalk) =>
  lastTalk ?? archiveDate(book['completedAt']) ?? archiveDate(book['registeredAt']);

/// 작성: 2026-12-02 01:16 · 박건준
/// 함수: archiveSortRecentRead
/// 목적: 책을 최근 읽은 순으로 늘어놓는다(홈 내 책장과 기록 보관소의 "최근
///       읽은 순"이 같이 쓴다). 시각이 같거나 없으면 문서 id 순.
/// 인자: books — 서재 책
///       id — 책의 문서 id를 읽는 함수
///       data — 책의 문서 필드를 읽는 함수
///       talks — 책별 마지막 대화 시각
/// 반환: 정렬한 새 목록
List<T> archiveSortRecentRead<T>(Iterable<T> books, {required String Function(T) id,
    required Map<String, dynamic> Function(T) data, required Map<String, DateTime> talks}) {
  int time(T book) => archiveRecentReadAt(data(book), talks[id(book)])?.millisecondsSinceEpoch ?? 0;
  return books.toList()..sort((a, b) {
    final order = time(b).compareTo(time(a));
    return order == 0 ? id(a).compareTo(id(b)) : order;
  });
}
