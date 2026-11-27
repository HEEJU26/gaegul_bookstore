import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/story/story_details.dart';
import 'package:gaegul_bookshop/features/story/story_highlight.dart';

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: AI 초안 검사와 카드 정보 저장·예전 기록 대체값을 확인한다.
void main() {
  /// 작성: 기존 개발팀
  /// 함수: response
  /// 목적: 올바른 AI 초안 응답 필드를 만든다.
  Map<String, String> response() => {
    'title': '다르게 바라본 순간',
    'summary': '같은 장면도 보는 사람에 따라 다르게 느낄 수 있다고 생각했다.',
    'body': '나는 같은 장면을 다르게 바라보는 인물이 기억에 남았다.\n\n다른 시선을 이해해 보고 싶었다.',
    'comment': '다른 사람의 시선까지 생각해 본 점이 기억에 남아.',
  };

  test('요약·본문·개굴이 한마디는 따로 남고 카드 정보는 저장 뒤에도 남는다', () {
    final input = response();
    final story = parseGeneratedStory(jsonEncode(input), frogIndex: 4);
    expect(story.title, input['title']);
    expect(story.body, input['body']);
    expect(story.details.summary, input['summary']);
    expect(story.details.comment, input['comment']);
    final stored = jsonDecode(jsonEncode(story.details.toMap()));
    final reopened = StoryDetails.read(stored)!;
    expect(reopened.summary, story.details.summary);
    expect(reopened.comment, story.details.comment);
    expect(reopened.frogAsset, 'assets/images/frog_chat_05.png');
  });

  test('형식이 틀리거나 빠진 AI 결과는 완성된 이야기로 저장되지 않는다', () {
    expect(() => parseGeneratedStory('not JSON', frogIndex: 0), throwsFormatException);
    expect(() => parseGeneratedStory('[]', frogIndex: 0), throwsFormatException);
    final missing = response()..remove('comment');
    expect(() => parseGeneratedStory(jsonEncode(missing), frogIndex: 0), throwsFormatException);
    expect(() => parseGeneratedStory(jsonEncode({...response(), 'body': '   '}), frogIndex: 0), throwsFormatException);
    expect(() => parseGeneratedStory(jsonEncode({...response(), 'summary': List.filled(501, '가').join()}), frogIndex: 0), throwsFormatException);
    expect(() => parseGeneratedStory(jsonEncode({...response(), 'comment': List.filled(161, '가').join()}), frogIndex: 0), throwsFormatException);
    expect(() => parseGeneratedStory(jsonEncode(response()), frogIndex: 9), throwsFormatException);
  });

  test('예전 기록과 잘못 저장된 카드 정보는 안전한 기본값으로 돌아간다', () {
    expect(StoryDetails.read(null), isNull);
    expect(StoryDetails.read({}), isNull);
    final good = parseGeneratedStory(jsonEncode(response()), frogIndex: 0).details.toMap();
    expect(StoryDetails.read({...good, 'version': 2}), isNull);
    expect(StoryDetails.read({...good, 'version': 1.0}), isNull);
    expect(StoryDetails.read({...good, 'frogIndex': -1}), isNull);
    expect(StoryDetails.read({...good, 'comment': ''}), isNull);
  });

  test('예전 기록의 내 말과 초안 가능 여부는 사용자가 실제로 한 말로만 정한다', () {
    final messages = [
      {'role': 'assistant', 'content': '가족을 생각하며 슬펐어?'},
      {'role': 'user', 'content': '이 질문은 건너뛸게. 다른 질문을 해 줘.'},
      {'role': 'user', 'content': '친구의 솔직한 말이 기억에 남았어.'},
      {'role': 'assistant', 'content': '주인공과 함께 여행을 가고 싶어?'},
    ];
    expect(storyUserWords(messages), ['친구의 솔직한 말이 기억에 남았어.']);
    expect(storyConversationExcerpt(messages), '친구의 솔직한 말이 기억에 남았어.');
    expect(storyUserWords(messages.take(2)), isEmpty);
  });

  test('다시 만든 이야기는 다른 개굴이 그림을 고르고 예전 기록의 그림은 바뀌지 않는다', () {
    final rng = Random(73);
    for (var previous = 0; previous < storyFrogAssets.length; previous++) {
      final next = pickStoryFrogIndex(previous: previous, random: rng);
      expect(next, inInclusiveRange(0, 8));
      expect(next, isNot(previous));
    }
    expect(legacyStoryFrogIndex('review-one'), legacyStoryFrogIndex('review-one'));
    expect(legacyStoryComment('review-one'), isNotEmpty);
  });

  test('요약 정보는 원래 본문의 형광펜 위치를 바꾸지 않는다', () {
    const body = '첫 문장 🐸\n\n여기에 남긴 생각.';
    final story = parseGeneratedStory(jsonEncode({...response(), 'body': body}), frogIndex: 1);
    final start = body.indexOf('여기에');
    final marks = StoryHighlight.read([{'start': start, 'end': body.length, 'color': 2}], story.body);
    expect(marks.length, 1);
    expect(story.body.substring(marks.single.start, marks.single.end), '여기에 남긴 생각.');
    expect(story.details.summary, isNot(contains('첫 문장')));
  });
}
