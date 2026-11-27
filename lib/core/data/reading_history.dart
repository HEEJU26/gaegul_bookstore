import '../../features/library/kakao_book_api.dart';
import '../../features/conversation/conversation_kind.dart';

/// 작성: 기존 개발팀
/// 함수: readingText
/// 목적: Firestore 값이 문자열이면 앞뒤 공백을 지워 돌려준다.
/// 인자: value — 문서에서 읽은 값(타입 모름)
/// 반환: 문자열이 아니거나 null이면 빈 문자열
String readingText(Object? value) => value is String ? value.trim() : '';

/// 작성: 기존 개발팀
/// 함수: readingKey
/// 목적: 제목·저자를 비교하려고 소문자로 바꾸고 공백·문장부호·괄호를 지운
///       열쇠를 만든다. "「모순」"과 "모순"을 같은 책으로 본다.
/// 인자: value — 제목 또는 저자
/// 반환: 비교용 문자열
String readingKey(String value) => value.toLowerCase().replaceAll(
  RegExp(r'''[\s.,!?;:'"“”‘’「」『』()\[\]{}<>《》〈〉·\-_/\\]'''), '',
);

/// 작성: 기존 개발팀
/// 함수: readingAuthors
/// 목적: "저자1, 저자2"처럼 붙어 있는 저자 문자열을 나눈다.
/// 인자: value — 저자 문자열(`,` `;` `、`로 구분)
/// 반환: 중복과 빈 값을 뺀 저자 목록
List<String> readingAuthors(String value) => value.split(RegExp(r'[,;、]'))
    .map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().toList();

/// 작성: 기존 개발팀
/// 클래스: HistoryDocument
/// 목적: Firestore 문서 하나를 화면용으로 옮긴 값. Firestore에 다시 쓰지
///       않으며, 원래 문서 필드는 `data`에 그대로 둔다.
class HistoryDocument {
  /// 작성: 기존 개발팀
  /// 함수: HistoryDocument
  /// 목적: 문서 값을 만든다.
  /// 인자: id — 문서 id
  ///       data — 문서 필드 전체
  ///       updatedAt — 정렬 기준 시각. 책은 완독·등록 시각, 이야기는 수정·생성
  ///       시각(`ReadingHistoryView._documents` 참고)
  const HistoryDocument(this.id, this.data, {this.updatedAt});
  final String id;
  final Map<String, dynamic> data;
  final DateTime? updatedAt;
}

/// 작성: 기존 개발팀
/// 클래스: HistoryBook
/// 목적: 서재(`books`)에 등록한 책 한 권.
class HistoryBook {
  /// 작성: 기존 개발팀
  /// 함수: HistoryBook
  /// 목적: 서재 책 값을 만든다.
  /// 인자: documentId — `books` 문서 id
  ///       book — 책 정보(제목·저자·표지·출판사)
  ///       reviewId — 이 책과 연결된 이야기 id. 없으면 빈 문자열
  ///       completed — 다 읽음 상태면 true
  ///       updatedAt — 완독 시각, 없으면 등록 시각
  const HistoryBook({required this.documentId, required this.book,
    required this.reviewId, required this.completed, this.updatedAt});
  final String documentId, reviewId;
  final ShelfBook book;
  final bool completed;
  final DateTime? updatedAt;
}

/// 작성: 기존 개발팀
/// 클래스: ReadingStory
/// 목적: 이야기(`reviews` 문서) 하나. 연결된 서재 책이 있으면 표지·저자를
///       그 책에서 가져온다.
class ReadingStory {
  /// 작성: 기존 개발팀
  /// 함수: ReadingStory
  /// 목적: 이야기 값을 만든다.
  /// 인자: reviewId — 이야기 문서 id
  ///       bookTitle — 책 제목. 비어 있으면 "제목 없는 책"
  ///       author — 저자
  ///       title — 이야기 제목
  ///       body — 이야기 본문
  ///       status — `chat`(대화 중)·`draft`(초안)·`completed`(저장)
  ///       coverUrl — 표지 주소
  ///       bookId — 연결된 서재 책의 책 id. 없으면 빈 문자열
  ///       updatedAt — 수정 시각, 없으면 생성 시각
  const ReadingStory({required this.reviewId, required this.bookTitle,
    required this.author, required this.title, required this.body,
    required this.status, required this.coverUrl, this.bookId = '', this.updatedAt});
  final String reviewId, bookTitle, author, title, body, status, coverUrl, bookId;
  final DateTime? updatedAt;
  /// 작성: 기존 개발팀
  /// 함수: completed
  /// 목적: 책갈피로 저장을 마친 이야기인지 알려 준다.
  bool get completed => status == 'completed';
  /// 작성: 기존 개발팀
  /// 함수: freeConversation
  /// 목적: 책 없이 나눈 대화의 이야기인지 알려 준다.
  ///       최종기획서에서 삭제 결정(03단계 제거 예정).
  bool get freeConversation => isFreeConversation(reviewId);
  /// 작성: 기존 개발팀
  /// 함수: statusLabel
  /// 목적: 기록 목록에 보일 상태 이름(책갈피에 저장·초안 작성 중·대화 중).
  String get statusLabel => completed ? '책갈피에 저장' : status == 'draft' ? '초안 작성 중' : '대화 중';
}

/// 작성: 기존 개발팀
/// 클래스: ReadingSeed
/// 목적: 추천의 근거로 쓰는 읽은 책 한 권(저장한 이야기 또는 완독 책).
class ReadingSeed {
  /// 작성: 기존 개발팀
  /// 함수: ReadingSeed
  /// 목적: 추천 근거 값을 만든다.
  /// 인자: bookId — 책 id. 모르면 빈 문자열
  ///       title — 책 제목
  ///       author — 저자
  ///       reviewText — 이야기 제목과 본문. 완독 책만 있으면 빈 문자열
  ///       updatedAt — 최근순 정렬 기준
  const ReadingSeed({required this.bookId, required this.title,
    required this.author, this.reviewText = '', this.updatedAt});
  final String bookId, title, author, reviewText;
  final DateTime? updatedAt;
}

/// 작성: 기존 개발팀
/// 클래스: ReadingHistory
/// 목적: 한 사용자의 서재 책과 이야기를 이어 붙인 독서 기록. 홈·기록
///       보관소·추천·가입이 함께 쓴다.
class ReadingHistory {
  /// 작성: 기존 개발팀
  /// 함수: ReadingHistory
  /// 목적: 이미 연결한 목록으로 기록을 만든다. 인자 없이 부르면 빈 기록이다.
  /// 인자: stories — 이야기 목록(최근순)
  ///       books — 서재 책 목록
  const ReadingHistory({this.stories = const [], this.books = const []});
  final List<ReadingStory> stories;
  final List<HistoryBook> books;
  /// 작성: 기존 개발팀
  /// 함수: saved
  /// 목적: 책갈피로 저장을 마친 이야기만 돌려준다.
  List<ReadingStory> get saved => stories.where((s) => s.completed).toList();

  /// 작성: 기존 개발팀
  /// 함수: ReadingHistory.merge
  /// 목적: Firestore에서 읽은 서재·이야기 문서를 이어 붙인다.
  ///       이야기와 책은 다음 순서로 연결한다.
  ///       1. 책 문서의 `reviewId`가 이 이야기를 가리키는 책이 하나면 그 책
  ///       2. 없으면 제목(과 저자)이 정확히 같은 책이 하나일 때만 그 책
  ///       3. 책 없이 나눈 대화는 연결하지 않는다
  /// 인자: reviews — `reviews` 문서 목록
  ///       shelf — `books` 문서 목록
  /// 반환: 이야기는 최근순으로 정렬한, 바꿀 수 없는 목록을 가진 기록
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
        // 책 없이 나눈 대화는 이야기일 뿐, 등록하거나 읽은 책으로 치지 않는다
        match = null;
      } else if (linked.length == 1) {
        match = linked.single;
      } else if (linked.isEmpty && readingKey(title).isNotEmpty) {
        // 예전 직접 작성 기록: 제목·저자가 정확하고 후보가 하나일 때만 연결한다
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

  /// 작성: 기존 개발팀
  /// 함수: seeds
  /// 목적: 추천에 쓸 읽은 책 목록을 만든다.
  ///       - 저장을 마친 이야기와 완독한 책만 쓴다
  ///       - 같은 책(id 또는 제목+저자)은 한 번만. 이야기가 있으면 이야기 쪽을
  ///         먼저 담아 본문까지 쓴다
  ///       - 책 없이 나눈 대화는 넣지 않는다
  /// 반환: 최근순으로 정렬한 목록
  List<ReadingSeed> get seeds {
    final result = <ReadingSeed>[];
    final ids = <String>{};
    final titles = <String>{};
    // 같은 책이 두 번 들어가지 않게 id와 제목·저자 열쇠로 거른다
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

  /// 작성: 기존 개발팀
  /// 함수: alreadyHas
  /// 목적: 추천 후보가 이미 서재에 있거나 이야기를 남긴 책인지 판단한다.
  ///       id가 같거나, 제목이 같고 저자가 같거나 한쪽 저자가 비어 있으면 같은
  ///       책으로 본다.
  /// 인자: candidate — 추천 후보 책
  /// 반환: 이미 가진 책이면 true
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

/// 작성: 기존 개발팀
/// 함수: _recent
/// 목적: 최근 시각이 앞에 오도록 정렬 비교값을 돌려준다. 시각이 없으면 가장
///       오래된 것으로 본다.
/// 인자: a — 앞 항목 시각
///       b — 뒤 항목 시각
/// 반환: `sort`에 넘길 비교값
int _recent(DateTime? a, DateTime? b) =>
    (b?.millisecondsSinceEpoch ?? 0).compareTo(a?.millisecondsSinceEpoch ?? 0);
