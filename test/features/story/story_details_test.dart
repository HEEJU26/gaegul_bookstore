import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/story/daily_entry_repository.dart';
import 'package:gaegulbook/features/story/story_details.dart';
import 'package:gaegulbook/features/story/story_highlight.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 함수: main
/// 목적: 카드 정보 저장·예전 기록 대체값, 만들기 단계, 하루 카드를 이야기
///       모양으로 바꾸기를 확인한다. AI 초안 검사는 09단계에서 서버로 옮겨
///       `functions/test/unit/card_validate.test.ts`가 확인한다.
void main() {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: details
  /// 목적: 올바른 카드 정보를 만든다.
  StoryDetails details() => const StoryDetails(summary: '같은 장면도 다르게 느낄 수 있다고 생각했다.',
    comment: '다른 사람의 시선까지 생각해 본 점이 기억에 남아.', frogIndex: 4);

  test('카드 정보는 저장 뒤에도 남는다', () {
    final stored = jsonDecode(jsonEncode(details().toMap()));
    final reopened = StoryDetails.read(stored)!;
    expect(reopened.summary, details().summary);
    expect(reopened.comment, details().comment);
    expect(reopened.frogAsset, 'assets/images/frog_chat_05.png');
  });

  test('예전 기록과 잘못 저장된 카드 정보는 안전한 기본값으로 돌아간다', () {
    expect(StoryDetails.read(null), isNull);
    expect(StoryDetails.read({}), isNull);
    final good = details().toMap();
    expect(StoryDetails.read({...good, 'version': 2}), isNull);
    expect(StoryDetails.read({...good, 'version': 1.0}), isNull);
    expect(StoryDetails.read({...good, 'frogIndex': -1}), isNull);
    expect(StoryDetails.read({...good, 'comment': ''}), isNull);
    expect(legacyStoryFrogIndex('review-one'), legacyStoryFrogIndex('review-one'));
    expect(legacyStoryComment('review-one'), isNotEmpty);
  });

  test('예전 기록의 내 말은 사용자가 실제로 한 말로만 정한다', () {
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

  test('서버 만들기 단계를 화면 단계로 바꾼다(모르는 값은 첫 단계)', () {
    expect(StoryDraftStage.fromBuildStage('collect'), StoryDraftStage.collecting);
    expect(StoryDraftStage.fromBuildStage('write'), StoryDraftStage.writing);
    expect(StoryDraftStage.fromBuildStage('check'), StoryDraftStage.checking);
    expect(StoryDraftStage.fromBuildStage('save'), StoryDraftStage.saving);
    expect(StoryDraftStage.fromBuildStage(null), StoryDraftStage.collecting);
  });

  test('하루 카드는 한 줄을 제목·요약으로, 다 만든 카드를 저장한 이야기로 보여 준다', () {
    const body = '첫 문장 🐸\n\n여기에 남긴 생각.';
    final story = dailyEntryAsStory({'status': 'ready', 'oneLine': '오늘의 한 줄', 'body': body, 'bookId': 'b1',
      'comment': '', 'frogIndex': 3, 'highlights': [{'start': body.indexOf('여기에'), 'end': body.length, 'color': 2}]});
    expect(story['title'], '오늘의 한 줄');
    expect(story['status'], 'completed');
    expect(story['bookId'], 'b1');
    final card = StoryDetails.read(story['storyDetails'])!;
    expect(card.summary, '오늘의 한 줄');
    expect(card.comment, isNotEmpty); // 한마디가 비면 기본 문구
    final marks = StoryHighlight.read(story['highlights'], story['body'] as String);
    expect((story['body'] as String).substring(marks.single.start, marks.single.end), '여기에 남긴 생각.');
    expect(dailyEntryAsStory({'status': 'building'})['status'], 'draft');
  });
}
