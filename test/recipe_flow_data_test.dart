import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import '../lib/kakao_book_api.dart';
import '../lib/recipe_choices.dart';
import '../lib/recipe_context.dart';
import '../lib/recipe_recommendation_service.dart';
import '../lib/reading_history.dart';

void main() {
  Map<String, dynamic> book(String id, int day,
      {String status = 'reading', int updated = 1, int? completed}) => {
    'bookId': id, 'title': id, 'author': '저자', 'cover': '', 'publisher': '',
    'status': status, 'registeredAt': DateTime.utc(2026, 10, day),
    'updatedAt': DateTime.utc(2026, 10, updated),
    'completedAt': completed == null ? null : DateTime.utc(2026, 10, completed),
  };

  test('latest three read books use completion dates and exclude unread registrations', () {
    final result = recentRecipeBooks([
      book('최근 등록했지만 먼저 완독', 20, status: 'completed', completed: 21, updated: 28),
      book('가장 최근 완독', 1, status: 'completed', completed: 26),
      book('두 번째 완독', 10, status: 'completed', completed: 24),
      book('세 번째 완독', 2, status: 'completed', completed: 22),
      book('아직 읽는 책', 28, completed: 28),
    ]);
    expect(result.map((b) => b.title), ['가장 최근 완독', '두 번째 완독', '세 번째 완독']);
  });
  test('zero to two finished books are not padded and unknown completion dates are excluded', () {
    expect(recentRecipeBooks([]), isEmpty);
    expect(recentRecipeBooks([book('첫 완독', 1, status: 'completed', completed: 27)])
      .map((b) => b.title), ['첫 완독']);
    expect(recentRecipeBooks([
      book('첫 완독', 1, status: 'completed', completed: 27),
      book('두 번째 책', 2, status: 'completed', completed: 25),
      book('완독일 없는 책', 28, status: 'completed'),
    ]).length, 2);
    expect(recentRecipeBooks([{'title': '완독일을 모르는 책', 'status': 'completed'}]), isEmpty);
  });
  test('duplicate books do not consume two of the three recent slots', () {
    final result = recentRecipeBooks([
      book('같은 책', 1, status: 'completed', completed: 27),
      book('같은 책', 1, status: 'completed', completed: 26),
      book('다른 책', 2, status: 'completed', completed: 25),
      book('세 번째 책', 3, status: 'completed', completed: 24),
    ]);
    expect(result.map((b) => b.title), ['같은 책', '다른 책', '세 번째 책']);
  });
  test('deselected read books stay out of the exact AI request', () {
    final books = recentRecipeBooks([
      for (var day = 24; day <= 26; day++) book('읽은 책 $day', 1, status: 'completed', completed: day),
    ]);
    final context = RecipeContext(recentBooks: books);
    final answers = RecipeAnswers({
      'genre': {'genre_science'}, 'tone': {'tone_fun'}, 'goal': {'goal_knowledge'},
    });
    final input = recipeRecommendationInput(answers, context, [],
      referenceBookIds: {books.first.documentId, books.last.documentId, 'unknown-id'});
    final references = input['최근_읽은_책_중_선택한_최대_3권'] as List;
    expect(references.map((row) => (row as Map)['title']), ['읽은 책 26', '읽은 책 24']);
    expect((input['선택한_재료'] as Map)['책 카테고리'], ['과학·기술']);
    expect(input['재료_이름_목록'], isNot(contains('읽은 책 25')));
    expect(input.containsKey('선택한_대화_주제'), isFalse);
    final none = recipeRecommendationInput(answers, context, [], referenceBookIds: {});
    expect(none['최근_읽은_책_중_선택한_최대_3권'], isEmpty);
    expect(context.selectedRecentBooks(null).length, 3);
  });
  test('selected categories drive search and prompt without adding a hidden genre', () {
    final answers = RecipeAnswers({
      'genre': {'genre_science', 'genre_society'}, 'tone': {'tone_deep'}, 'goal': {'goal_knowledge'},
    });
    expect(answers.complete, isTrue);
    expect(answers.searchQueries, ['사회 역사', '과학 기술']);
    expect(answers.toPrompt()['책 카테고리'], ['사회·역사', '과학·기술']);
    expect(answers.searchQueries, isNot(contains('에세이')));
    expect(RecipeAnswers({'genre': {}, 'tone': {'tone_deep'}, 'goal': {'goal_knowledge'}}).complete, isFalse);
  });
  test('profile prefill combines overlapping genres and remains a valid three-part recipe', () {
    const context = RecipeContext(profileGenres: ['인문', '철학', '소설'], profileTopics: ['위로와 공감']);
    final values = context.initialChoices;
    expect(values['genre'], {'genre_humanities', 'genre_novel'});
    expect(values['goal'], {'goal_comfort'});
    expect(RecipeAnswers(values).complete, isTrue);
  });
  test('AI cannot introduce fake books, duplicate IDs, or ingredients the user did not choose', () {
    const real = ShelfBook(id: 'real', title: 'API에서 확인한 책', author: '확인한 저자', cover: '', publisher: '출판사');
    final result = parseRecipeResult(jsonEncode({
      'title': '오늘의 레시피', 'message': '이 재료로 골라 봤어.',
      'books': [
        {'id': 'invented', 'reason': '존재하지 않는 후보'},
        {'id': 'real', 'reason': '선택한 소설 카테고리와 책 소개가 이어져요.',
          'matchedIngredients': ['소설', '선택하지 않은 재료', '소설'], 'tradeoff': ''},
        {'id': 'real', 'reason': '같은 책을 중복 추천'},
      ],
    }), [real], ingredients: ['소설', '감성']);
    expect(result.books.length, 1);
    expect(identical(result.books.single.book, real), isTrue);
    expect(result.books.single.matchedIngredients, ['소설']);
    expect(() => parseRecipeResult('not JSON', [real]), throwsFormatException);
  });
  test('book-free stories count as saved stories without becoming read-book recommendation seeds', () {
    final history = ReadingHistory.merge(reviews: [
      const HistoryDocument('free_story', {'bookTitle': '개굴이와 자유 대화',
        'title': '오늘의 이야기', 'body': '친구와 이야기했다.', 'status': 'completed'}),
    ], shelf: [
      HistoryDocument('real_book', {...book('개굴이와 자유 대화', 27), 'reviewId': 'book_chat'}),
    ]);
    expect(history.saved.length, 1);
    expect(history.saved.single.bookId, isEmpty);
    expect(history.seeds, isEmpty);
  });
}
