import 'package:firebase_auth/firebase_auth.dart';
import 'signup_preferences.dart';
import '../library/kakao_book_api.dart';
import '../../core/data/reading_history.dart';

/// 작성: 기존 개발팀
/// 클래스: RecommendedBook
/// 목적: 추천 책 한 권과 추천 이유·점수.
class RecommendedBook {
  /// 작성: 기존 개발팀
  /// 함수: RecommendedBook
  /// 목적: 추천 책 값을 만든다.
  /// 인자: book — 카카오에서 찾은 책
  ///       reason — 화면에 보일 추천 이유
  ///       score — 정렬 점수(클수록 앞). 검색 가중치 − 검색 결과 순번
  const RecommendedBook({required this.book, required this.reason, required this.score});
  final ShelfBook book;
  final String reason;
  final int score;
}

/// 작성: 기존 개발팀
/// 클래스: BookRecommendationResult
/// 목적: 추천 요청 결과(책 목록, 안내 문구, 관심 주제 선택 필요 여부).
class BookRecommendationResult {
  /// 작성: 기존 개발팀
  /// 함수: BookRecommendationResult
  /// 목적: 결과 값을 만든다.
  /// 인자: books — 추천 책(최대 8권)
  ///       warning — 일부·전체 실패 안내. 없으면 null
  ///       needsInterest — 검색어를 만들 근거가 없어 관심 주제를 골라야 하면 true
  const BookRecommendationResult({required this.books, this.warning, this.needsInterest = false});
  final List<RecommendedBook> books;
  final String? warning;
  final bool needsInterest;
}

/// 작성: 기존 개발팀
/// 클래스: _SearchReason
/// 목적: 카카오 검색어 하나와 그 검색어로 찾은 책에 붙일 이유·가중치.
class _SearchReason {
  /// 작성: 기존 개발팀
  /// 함수: _SearchReason
  /// 목적: 검색어 값을 만든다.
  /// 인자: query — 카카오 검색어
  ///       reason — 이 검색어로 찾은 책에 보일 이유
  ///       weight — 점수 기본값(저자 100+, 가입 취향 70, 주제 50+, 고른 관심
  ///       주제 40, 기본 소설 20)
  ///       author — 저자 검색(`target: person`)이면 true
  const _SearchReason(this.query, this.reason, this.weight, {this.author = false});
  final String query, reason;
  final int weight;
  final bool author;
}

/// 작성: 기존 개발팀
/// 변수: recommendationInterests
/// 목적: 검색 근거가 없을 때 사용자가 고르는 관심 주제 8개.
/// 근거: 미확인 — 주제 구성
const recommendationInterests = ['소설', '에세이', '가족', '우정', '성장', '모험', '자연', '역사'];

/// 작성: 기존 개발팀
/// 클래스: BookRecommendationService
/// 목적: 저자·키워드 기반 책 추천. 독후감 본문을 외부 AI에 보내지 않는다.
///       한 번에 최대 3번 검색하고 최대 8권을 보여 준다. 카카오가 실제로
///       돌려준 책만 보여 준다.
///       지금은 가입 직후 첫 추천(`SignupBookSuggestions`)에서만 쓴다.
/// 근거: 미확인 — 검색 3번·8권 상한
class BookRecommendationService {
  /// 작성: 기존 개발팀
  /// 함수: BookRecommendationService
  /// 목적: 추천 서비스를 만든다.
  /// 인자: api — 카카오 책 검색 클라이언트. 테스트에서 바꿔 넣을 때만 넘긴다
  BookRecommendationService({KakaoBookApi? api}) : _api = api ?? KakaoBookApi();
  final KakaoBookApi _api;

  /// 작성: 기존 개발팀
  /// 변수: _topics
  /// 목적: 이야기·제목에서 찾을 주제와 그 주제를 가리키는 낱말.
  /// 근거: 미확인 — 주제와 낱말 구성
  static const _topics = <String, List<String>>{
    '가족': ['가족', '엄마', '아빠', '어머니', '아버지', '부모'],
    '우정': ['우정', '친구'],
    '성장': ['성장', '도전', '용기', '꿈'],
    '마음': ['마음', '감정', '위로', '행복'],
    '모험': ['모험', '여행', '탐험'],
    '자연': ['자연', '동물', '환경', '생태'],
    '추리': ['추리', '탐정', '미스터리'],
    '역사': ['역사', '조선', '고려'],
  };

  /// 작성: 기존 개발팀
  /// 함수: _queries
  /// 목적: 독서 기록에서 검색어를 만든다.
  ///       - 관심 주제를 골랐으면 그 주제 하나만
  ///       - 아니면 최근 10권에서 저자와 주제 낱말을 세어(최근일수록 큰 가중치)
  ///         저자 최대 2개, 남은 자리만큼 주제를 붙여 최대 3개
  /// 인자: history — 독서 기록
  ///       interest — 사용자가 고른 관심 주제. 없으면 null
  /// 반환: 검색어 목록(최대 3개)
  /// 식: 가중치 = 10 − 최근 순번(0부터)
  List<_SearchReason> _queries(ReadingHistory history, String? interest) {
    if (interest != null && recommendationInterests.contains(interest)) {
      return [_SearchReason(interest, '선택한 ‘$interest’ 주제로 찾은 책이에요.', 40)];
    }
    final authors = <String, int>{};
    final authorNames = <String, String>{};
    final sources = <String, String>{};
    final topics = <String, int>{};
    final topicWords = <String, String>{};
    final recent = history.seeds.take(10).toList();
    for (var i = 0; i < recent.length; i++) {
      final seed = recent[i];
      final weight = 10 - i;
      for (final author in readingAuthors(seed.author)) {
        if (author.length > 100) continue;
        final key = readingKey(author);
        if (key.isEmpty) continue;
        authors[key] = (authors[key] ?? 0) + weight;
        authorNames[key] = author;
        sources.putIfAbsent(key, () => seed.title);
      }
      // 대화 중인 메시지는 빼고 저장한 이야기와 책 제목만 본다
      final text = '${seed.title} ${seed.reviewText}';
      for (final topic in _topics.entries) {
        final hits = topic.value.where(text.contains).toList();
        if (hits.isEmpty) continue;
        topics[topic.key] = (topics[topic.key] ?? 0) + weight;
        topicWords.putIfAbsent(topic.key, () => hits.first);
      }
    }
    final rankedAuthors = authors.keys.toList()..sort((a, b) => authors[b]!.compareTo(authors[a]!));
    final rankedTopics = topics.keys.toList()..sort((a, b) => topics[b]!.compareTo(topics[a]!));
    return [
      for (final key in rankedAuthors.take(2))
        _SearchReason(authorNames[key]!, '「${sources[key]}」와 같은 저자 ${authorNames[key]}의 책이에요.',
          100 + authors[key]!, author: true),
      for (final topic in rankedTopics.take(rankedAuthors.length >= 2 ? 1 : 3 - rankedAuthors.length))
        _SearchReason(topic, '읽은 책·독후감의 ‘${topicWords[topic]}’에서 ‘$topic’ 주제로 찾아봤어요.',
          50 + topics[topic]!),
    ].take(3).toList();
  }

  /// 작성: 기존 개발팀
  /// 함수: recommend
  /// 목적: 검색어마다 카카오에서 책을 찾아 점수순으로 최대 8권을 고른다.
  ///       - 관심 주제를 고르지 않았으면 가입 취향 검색어 하나를 함께 넣는다
  ///         (검색어가 3개면 마지막을 바꾼다)
  ///       - 가입 취향을 건너뛰었고 검색어도 없으면 소설로 찾는다
  ///       - 이미 가진 책, 저자 검색에서 저자가 다른 책(번역자 등)은 뺀다
  ///       - 같은 id 또는 같은 제목+저자는 한 번만 담는다
  ///       - 검색하는 사이 로그인 계정이 바뀌면 `StateError`
  /// 인자: history — 독서 기록
  ///       interest — 사용자가 고른 관심 주제. 없으면 null
  /// 반환: 추천 결과. 검색어가 없으면 `needsInterest: true`
  Future<BookRecommendationResult> recommend(ReadingHistory history, {String? interest}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final queries = _queries(history, interest);
    final warnings = <String>[];
    if (interest == null && uid != null) {
      try {
        // → 로직 이동: SignupPreferenceStore.read()
        final preferences = await SignupPreferenceStore.read(uid);
        final keywords = preferences?.completed == true ? preferences!.searchKeywords : <String>[];
        // 기록이 쌓여도 가입 취향 검색어 하나를 함께 반영한다
        if (keywords.isNotEmpty) {
          final preferenceQueries = keywords.map((word) => _SearchReason(word,
            '가입할 때 선택한 취향에서 ‘$word’와 연결되는 책이에요.', 70)).toList();
          if (queries.isEmpty) { queries.addAll(preferenceQueries); }
          else {
            if (queries.length >= 3) queries.removeLast();
            queries.add(preferenceQueries.first);
          }
        } else if (preferences?.completed == true && queries.isEmpty) {
          queries.add(const _SearchReason('소설', '취향 선택을 건너뛰어 소설부터 소개할게요.', 20));
        }
      } catch (_) {
        warnings.add('저장한 가입 취향을 불러오지 못했어요.');
      }
      if (FirebaseAuth.instance.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요.');
    }
    if (queries.isEmpty) return BookRecommendationResult(books: [], needsInterest: true, warning: warnings.isEmpty ? null : warnings.first);
    final batches = await Future.wait(queries.map((source) async {
      try {
        // → 외부 API: 카카오 책 검색
        final result = await _api.search(source.query, target: source.author ? 'person' : null);
        final suggestions = <RecommendedBook>[];
        for (var i = 0; i < result.books.length; i++) {
          final book = result.books[i];
          if (history.alreadyHas(book)) continue;
          // person 검색에는 번역자도 나올 수 있어 저자를 다시 확인한다
          if (source.author && !readingAuthors(book.author)
              .any((name) => readingKey(name) == readingKey(source.query))) {
            continue;
          }
          suggestions.add(RecommendedBook(book: book, reason: source.reason, score: source.weight - i));
        }
        return suggestions;
      } on BookSearchException catch (e) {
        warnings.add(e.message);
        return <RecommendedBook>[];
      } catch (_) {
        warnings.add('추천 도서를 불러오지 못했어요. 연결을 확인하고 다시 눌러 주세요.');
        return <RecommendedBook>[];
      }
    }));
    if (uid != null && FirebaseAuth.instance.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요.');
    final ranked = batches.expand((items) => items).toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    final ids = <String>{};
    final titles = <String>{};
    final unique = <RecommendedBook>[];
    for (final item in ranked) {
      final key = '${readingKey(item.book.title)}|${readingKey(item.book.author)}';
      if (ids.contains(item.book.id) || titles.contains(key)) continue;
      ids.add(item.book.id);
      titles.add(key);
      unique.add(item);
      if (unique.length == 8) break;
    }
    return BookRecommendationResult(books: List.unmodifiable(unique),
      warning: warnings.isEmpty ? null : unique.isEmpty ? warnings.first : '일부 추천을 불러오지 못했어요. 불러온 책부터 보여 드릴게요.');
  }

  /// 작성: 기존 개발팀
  /// 함수: close
  /// 목적: 카카오 검색 연결을 닫는다.
  void close() => _api.close();
}
