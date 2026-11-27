import 'package:firebase_auth/firebase_auth.dart';
import 'signup_preferences.dart';
import '../library/kakao_book_api.dart';
import '../../core/data/reading_history.dart';

class RecommendedBook {
  const RecommendedBook({required this.book, required this.reason, required this.score});
  final ShelfBook book;
  final String reason;
  final int score;
}

class BookRecommendationResult {
  const BookRecommendationResult({required this.books, this.warning, this.needsInterest = false});
  final List<RecommendedBook> books;
  final String? warning;
  final bool needsInterest;
}

class _SearchReason {
  const _SearchReason(this.query, this.reason, this.weight, {this.author = false});
  final String query, reason;
  final int weight;
  final bool author;
}

const recommendationInterests = ['소설', '에세이', '가족', '우정', '성장', '모험', '자연', '역사'];

/// 저자/키워드 기반 추천입니다. 독후감 본문을 외부 AI에 보내지 않습니다.
/// 1회 최대 3개 검색, 최대 8권. 카카오에서 실제 반환한 책만 보여 줍니다.
class BookRecommendationService {
  BookRecommendationService({KakaoBookApi? api}) : _api = api ?? KakaoBookApi();
  final KakaoBookApi _api;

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
      // 대화 중인 메시지는 제외하고 저장 완료 독후감/책 제목만 확인합니다.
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

  Future<BookRecommendationResult> recommend(ReadingHistory history, {String? interest}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final queries = _queries(history, interest);
    final warnings = <String>[];
    if (interest == null && uid != null) {
      try {
        final preferences = await SignupPreferenceStore.read(uid);
        final keywords = preferences?.completed == true ? preferences!.searchKeywords : <String>[];
        // 기록이 쌓여도 가입 취향 검색 한 개를 함께 반영합니다.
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
        final result = await _api.search(source.query, target: source.author ? 'person' : null);
        final suggestions = <RecommendedBook>[];
        for (var i = 0; i < result.books.length; i++) {
          final book = result.books[i];
          if (history.alreadyHas(book)) continue;
          // person 검색에는 번역자도 나올 수 있어 저자를 다시 확인합니다.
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

  void close() => _api.close();
}
