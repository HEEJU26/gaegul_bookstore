import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/archive/archive_records.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_turn.dart';
import 'package:gaegul_bookshop/features/monthly_story/monthly_story_data.dart';

ArchiveDocument _story(String id, {DateTime? created, DateTime? updated,
    String status = 'completed', String title = '신데렐라',
    List<Map<String, dynamic>> messages = const [], Map<String, dynamic>? details}) => ArchiveDocument(id, {
  'bookTitle': title, 'author': '저자', 'title': '행복 이야기', 'body': 'AI가 쓴 요약 선택 선택 선택',
  'status': status, 'createdAt': created ?? DateTime(2026, 10, 15),
  'updatedAt': updated ?? created ?? DateTime(2026, 10, 15), 'messages': messages,
  'storyDetails': ?details,
});
Map<String, dynamic> _user(String text, {String kind = 'answer'}) =>
  {'role': 'user', 'content': text, 'kind': kind};
MonthlyStoryCollection _collection(List<ArchiveDocument> reviews,
    {List<ArchiveDocument> books = const []}) => MonthlyStoryCollection.fromDocuments(
  books: books, reviews: reviews, now: DateTime(2026, 11, 2, 12));
Map<String, dynamic> _thoughts(String before, String after) => {
  'version': 1, 'summary': '정리한 이야기', 'comment': '함께 읽어 보자.', 'frogIndex': 0,
  'thoughtBefore': before, 'thoughtAfter': after,
};

void main() {
  test('Korean particles and supported inflections share a word; unrelated nouns survive', () {
    expect(monthlyWordTokens('선택 선택이 선택을 선택이라는 이유가 이유를 혼자도 혼자는 행복해 행복은 바라보는'),
      ['선택', '선택', '선택', '선택', '이유', '이유', '혼자', '혼자', '행복', '행복', '바라보다']);
    expect(monthlyWordTokens('우정은 도서관에서 귤껍질을 고양이 어머니 꿈을 삶은'),
      ['우정', '도서관', '귤껍질', '고양이', '어머니', '꿈', '삶']);
    expect(monthlyWordTokens('정말 그냥 그래서 그랬어 https://example.com/choice hello@example.com'), isEmpty);
  });

  test('only real user answers count, including chosen answer chips and repeated occurrences', () {
    final summary = _collection([
      _story('one', messages: [
        {'role': 'assistant', 'content': List.filled(30, '행복 선택').join(' ')},
        _user('선택 선택이 선택을'),
        _user('이유를', kind: 'answer'),
        _user('선택', kind: 'topic'),
        _user(conversationQuestionRequest),
        _user(conversationContinueRequest),
        _user('잘 모르겠어'), _user('응'),
      ]),
      _story('draft', status: 'draft', messages: [_user('행복 행복 행복')]),
      _story('chat', status: 'chat', messages: [_user('행복 행복 행복')]),
    ]).month(DateTime(2026, 10));
    expect(summary.storyCount, 1);
    expect(summary.answerCount, 2);
    expect(summary.words.map((word) => word.word), ['선택', '이유']);
    expect(summary.words.map((word) => word.count), [3, 1]);
    expect(summary.words.first.evidence.single.text, '선택 선택이 선택을');
    expect(summary.words.first.evidence.single.occurrences, 3);
  });

  test('months follow creation, not later edits; duplicate IDs and future records are excluded', () {
    final october = _story('old', created: DateTime(2026, 10, 31, 23, 59),
      updated: DateTime(2026, 11, 1), messages: [_user('선택을')]);
    final collection = _collection([october, october,
      _story('new', created: DateTime(2026, 11, 1), messages: [_user('이유가')]),
      _story('future', created: DateTime(2026, 11, 3), messages: [_user('행복 행복')]),
    ]);
    expect(collection.month(DateTime(2026, 10)).storyCount, 1);
    expect(collection.month(DateTime(2026, 10)).words.single.count, 1);
    expect(collection.month(DateTime(2026, 11)).storyCount, 1);
    expect(collection.bannerMonth, DateTime(2026, 11));
    expect(_collection([october]).bannerMonth, DateTime(2026, 10));
  });

  test('December and January of different years are distinct months', () {
    final collection = MonthlyStoryCollection.fromDocuments(books: [], reviews: [
      _story('dec', created: DateTime(2025, 12, 31), messages: [_user('용기')]),
      _story('jan', created: DateTime(2026, 1, 1), messages: [_user('선택')]),
    ], now: DateTime(2026, 2));
    expect(collection.month(DateTime(2025, 12)).entries.single.story.id, 'dec');
    expect(collection.month(DateTime(2026, 1)).entries.single.story.id, 'jan');
    expect(collection.month(DateTime(2026, 12)).isEmpty, isTrue);
  });

  test('the actual three saved cards unlock a month, and deletion updates it', () {
    final stories = [for (var i = 0; i < 3; i++) _story('s$i', messages: [_user('선택')])];
    expect(_collection([]).month(DateTime(2026, 10)).isEmpty, isTrue);
    for (final count in [1, 2, 3]) {
      final summary = _collection(stories.take(count).toList()).month(DateTime(2026, 10));
      expect(summary.storyCount, count);
      expect(summary.ready, count == 3);
      expect(summary.word(null)!.count, count);
    }
    expect(_collection(stories.skip(1).toList()).month(DateTime(2026, 10)).ready, isFalse);
  });

  test('several stories for one book count once; free conversation is never a fictitious book', () {
    final summary = _collection([
      _story('first'), _story('second'), _story('another', title: '모순'),
      _story('free_chat', title: '개굴이와 자유 대화'),
    ], books: [const ArchiveDocument('book-one', {
      'title': '신데렐라', 'author': '저자', 'reviewId': 'first', 'status': 'reading',
    })]).month(DateTime(2026, 10));
    expect(summary.storyCount, 4);
    expect(summary.books.length, 2);
    expect(summary.entries.where((entry) => entry.group.freeConversation).length, 1);
  });

  test('no transcript means no invented words or user quotes, even with a generated body', () {
    final summary = _collection([_story('a'), _story('b'), _story('c')]).month(DateTime(2026, 10));
    expect(summary.ready, isTrue);
    expect(summary.words, isEmpty);
    expect(summary.answerCount, 0);
    expect(summary.quotes, isEmpty);
    expect(summary.changedThought, isNull);
    expect(summary.word('선택'), isNull);
  });

  test('legacy updatedAt is a fallback, while records with no date cannot get a made-up month', () {
    final collection = _collection([
      ArchiveDocument('legacy', {'status': 'completed', 'body': '본문',
        'updatedAt': DateTime(2026, 9, 10), 'messages': [_user('용기')]}),
      const ArchiveDocument('undated', {'status': 'completed', 'body': '본문'}),
      ArchiveDocument('empty-body', {'status': 'completed', 'body': ' ', 'createdAt': DateTime(2026, 10)}),
    ]);
    expect(collection.entries.length, 1);
    expect(collection.bannerMonth, DateTime(2026, 9));
    expect(_collection([]).bannerMonth, DateTime(2026, 11));
  });

  test('top five are frequency ranked with deterministic ties; evidence totals equal counts', () {
    final summary = _collection([_story('one', messages: [
      _user('행복 행복 행복 선택 선택 용기 우정 변화 자유 희망'),
    ])]).month(DateTime(2026, 10));
    expect(summary.words.length, 5);
    expect(summary.words.take(2).map((word) => word.word), ['행복', '선택']);
    final ties = summary.words.skip(2).map((word) => word.word).toList();
    expect(ties, [...ties]..sort());
    for (final word in summary.words) {
      expect(word.count, word.evidence.fold<int>(0, (sum, item) => sum + item.occurrences));
    }
  });

  test('changed thoughts must be verbatim user excerpts in chronological separate answers', () {
    final actual = _story('actual', messages: [
      _user('처음에는 너무 안쓰러워'),
      {'role': 'assistant', 'content': '참는 것도 선택일까?'},
      _user('지금은 참는 것도 하나의 선택이야'),
    ], details: _thoughts('너무 안쓰러워', '참는 것도 하나의 선택이야'));
    final valid = _collection([actual]).month(DateTime(2026, 10));
    expect(valid.changedThought!.before, '너무 안쓰러워');
    expect(valid.changedThought!.after, '참는 것도 하나의 선택이야');
    final fabricated = _story('fake', messages: actual.answersForTest,
      details: _thoughts('너무 안쓰러워', '내가 말하지 않은 결론'));
    expect(_collection([fabricated]).month(DateTime(2026, 10)).changedThought, isNull);
    final reversed = _story('reversed', messages: actual.answersForTest,
      details: _thoughts('참는 것도 하나의 선택이야', '너무 안쓰러워'));
    expect(_collection([reversed]).month(DateTime(2026, 10)).changedThought, isNull);
    final sameAnswer = _story('same', messages: [_user('너무 안쓰러워, 참는 것도 하나의 선택이야')],
      details: _thoughts('너무 안쓰러워', '참는 것도 하나의 선택이야'));
    expect(_collection([sameAnswer]).month(DateTime(2026, 10)).changedThought, isNull);
  });

  test('quotes stay actual user words and prefer different stories', () {
    final summary = _collection([
      _story('one', messages: [_user('선택은 내 마음이야'), _user('또 다른 선택도 있어')]),
      _story('two', messages: [_user('용기를 내 볼래')]),
    ]).month(DateTime(2026, 10));
    expect(summary.quotes.length, 2);
    expect(summary.quotes.map((quote) => quote.entry.story.id).toSet().length, 2);
    for (final quote in summary.quotes) {
      expect(quote.entry.answers.any((answer) => answer['content'] == quote.text), isTrue);
    }
  });

  test('long evidence excerpts keep the selected word and do not split emoji', () {
    final text = '${List.filled(60, '🌱 앞부분 ').join()}선택이라는 말${List.filled(30, ' 뒷부분').join()}';
    final excerpt = monthlyWordExcerpt(text, keyword: '선택', limit: 70);
    expect(excerpt, contains('선택이라는'));
    expect(excerpt.startsWith('…'), isTrue);
    expect(excerpt.endsWith('…'), isTrue);
    expect(excerpt.contains('\uFFFD'), isFalse);
    expect(excerpt.runes.length, lessThanOrEqualTo(72));
    expect(monthlyWordExcerpt('짧은 내 말'), '짧은 내 말');
  });
}

extension on ArchiveDocument {
  List<Map<String, dynamic>> get answersForTest =>
    (data['messages'] as List).map((message) => Map<String, dynamic>.from(message as Map)).toList();
}
