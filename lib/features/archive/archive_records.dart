import 'package:cloud_firestore/cloud_firestore.dart';
import '../conversation/conversation_kind.dart';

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
/// 클래스: ArchiveStoryGroup
/// 목적: 같은 책(또는 연결되지 않은 같은 제목·저자, 책 없는 대화)의 이야기
///       묶음.
class ArchiveStoryGroup {
  /// 작성: 기존 개발팀
  /// 함수: ArchiveStoryGroup
  /// 목적: 이야기 묶음을 만든다.
  /// 인자: key — 묶음 열쇠(`book:{id}`, `unlinked:제목|저자`,
  ///       `free-conversations`)
  ///       title — 묶음 제목
  ///       author — 저자
  ///       stories — 이야기(기록한 순서)
  ///       book — 연결된 서재 책. 없으면 null
  ///       freeConversation — 책 없는 대화 묶음이면 true. 최종기획서에서 삭제
  ///       결정(03단계 제거 예정)
  const ArchiveStoryGroup({required this.key, required this.title, required this.author,
    required this.stories, this.book, this.freeConversation = false});
  final String key, title, author;
  final ArchiveDocument? book;

  /// 기록한 순서. 예전 이야기를 고쳐도 그 장의 순서는 바뀌지 않는다
  final List<ArchiveDocument> stories;
  final bool freeConversation;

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
/// 함수: groupArchiveStories
/// 목적: 이야기를 책별 묶음으로 나눈다.
///       1. 책 문서의 `reviewId`가 이 이야기를 가리키는 책이 하나면 그 책
///       2. 없으면 제목·저자가 정확히 같은 책이 하나일 때만 그 책
///       3. 책 없는 대화는 한 묶음으로 모은다
///       기록 보관소를 보여 주는 데 `bookNotes/sessions` 읽기는 필요 없다.
/// 인자: books — 서재 책 문서
///       reviews — 이야기 문서
/// 반환: 최근에 고친 묶음 순서의 바꿀 수 없는 목록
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

/// 작성: 기존 개발팀
/// 함수: archiveStoryTitle
/// 목적: 목록에 보일 이야기 제목. 제목이 없으면 대화 중인지에 따라 정해 둔
///       문구를 쓴다.
/// 인자: story — 이야기 문서
String archiveStoryTitle(ArchiveDocument story) => story.text('title').isNotEmpty
  ? story.text('title') : story.text('status') == 'chat' ? '나누던 이야기 이어가기' : '제목 없는 이야기';

/// 작성: 기존 개발팀
/// 함수: archiveUserWords
/// 목적: 이야기의 마지막 사용자 말을 꺼낸다.
/// 인자: story — 이야기 문서
/// 반환: 마지막 사용자 말. 없으면 빈 문자열
String archiveUserWords(ArchiveDocument story) {
  final messages = story.data['messages'];
  if (messages is! List) return '';
  for (final message in messages.reversed.whereType<Map>()) {
    if (message['role'] == 'user' && archiveText(message['content']).isNotEmpty) return archiveText(message['content']);
  }
  return '';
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
