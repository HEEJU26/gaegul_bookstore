import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/core/design/story_card_style.dart';
import 'package:gaegul_bookshop/features/story/story_details.dart';
import 'package:gaegul_bookshop/features/story/story_highlight.dart';

void main() {
  const details = StoryDetails(summary: '참는 것도 선택이라고 생각해.',
    comment: '다른 시선도 생각해 봤구나.', frogIndex: 4,
    thoughtBefore: '그냥 답답했어', thoughtAfter: '참는 데에도 이유가 있겠네');

  test('saved appearance and edited words survive a JSON round trip without moving highlights', () {
    const body = '내 말 🐸\n\n참는 데에도 이유가 있겠네.';
    final marks = StoryHighlight.paint([], body, body.indexOf('참는'), body.length, 2);
    final record = jsonDecode(jsonEncode({
      'body': body, 'highlights': marks.map((mark) => mark.toMap()).toList(),
      'storyDetails': details.copyWith(summary: '내가 고친 말').toMap(),
      'storyStyle': const StoryCardStyle(background: 2,
        showChangedThought: false, showFrogComment: false).toMap(),
    })) as Map;
    final reopened = StoryDetails.read(record['storyDetails'])!;
    final style = StoryCardStyle.read(record['storyStyle']);
    expect(reopened.summary, '내가 고친 말');
    expect(reopened.thoughtAfter, details.thoughtAfter);
    expect(reopened.frogIndex, 4);
    expect(style.background, 2);
    expect(style.showChangedThought, isFalse);
    expect(style.showFrogComment, isFalse);
    final highlight = StoryHighlight.read(record['highlights'], body).single;
    expect(body.substring(highlight.start, highlight.end), '참는 데에도 이유가 있겠네.');
  });

  test('legacy stories keep defaults and malformed style is rejected', () {
    expect(StoryCardStyle.read(null).background, 0);
    final legacy = details.toMap()..remove('thoughtBefore')..remove('thoughtAfter');
    expect(StoryDetails.read(legacy)!.hasChangedThought, isFalse);
    for (final bad in [
      {...const StoryCardStyle().toMap(), 'background': 3},
      {...const StoryCardStyle().toMap(), 'version': 1.0},
      {...const StoryCardStyle().toMap(), 'showFrogComment': 'false'},
      {...const StoryCardStyle().toMap(), 'extra': true},
    ]) {
      expect(() => StoryCardStyle.read(bad), throwsFormatException);
    }
    expect(StoryDetails.read({...legacy, 'thoughtBefore': '한쪽만 있는 내용'}), isNull);
  });

  Map<String, String> generated(String before, String after) => {
    'title': '나의 선택', 'summary': '나는 다르게 생각하게 됐다.',
    'body': '처음과 달리 여러 이유가 있을 수 있다고 생각했다.',
    'comment': '여러 시선을 생각해 봤구나.',
    'thoughtBefore': before, 'thoughtAfter': after,
  };
  final messages = [
    {'role': 'user', 'content': '처음에는 그냥 답답했어.'},
    {'role': 'assistant', 'content': '용감한 선택이라고 볼 수도 있어.'},
    {'role': 'user', 'content': '이 질문은 건너뛸게. 다른 질문을 해 줘.', 'kind': 'skip'},
    {'role': 'user', 'content': '지금은 참는 데에도 이유가 있겠네 싶어.'},
  ];
  test('changed thoughts use ordered actual user excerpts', () {
    final story = parseGeneratedStory(jsonEncode(generated('그냥 답답했어', '참는 데에도 이유가 있겠네')),
      frogIndex: 0, messages: messages);
    expect(story.details.hasChangedThought, isTrue);
  });
  test('AI opinion, invented text, reversed time and control messages are excluded', () {
    for (final pair in [
      ['그냥 답답했어', '용감한 선택'],
      ['그냥 답답했어', '나도 그런 경험을 했어'],
      ['참는 데에도 이유가 있겠네', '그냥 답답했어'],
      ['그냥 답답했어', '이 질문은 건너뛸게.'],
    ]) {
      final story = parseGeneratedStory(jsonEncode(generated(pair[0], pair[1])),
        frogIndex: 0, messages: messages);
      expect(story.details.hasChangedThought, isFalse);
      expect(story.body, isNotEmpty);
    }
  });
}
