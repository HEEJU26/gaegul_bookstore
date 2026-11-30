import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/design/story_card_style.dart';
import 'package:gaegulbook/features/story/story_details.dart';
import 'package:gaegulbook/features/story/story_highlight.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 함수: main
/// 목적: 이야기 카드 정보·보기 설정 저장을 확인한다. 달라진 생각 검사는
///       09단계에서 서버로 옮겨 `functions/test/unit/card_validate.test.ts`가
///       확인한다.
void main() {
  // 달라진 생각까지 있는 카드 정보
  const details = StoryDetails(summary: '참는 것도 선택이라고 생각해.',
    comment: '다른 시선도 생각해 봤구나.', frogIndex: 4,
    thoughtBefore: '그냥 답답했어', thoughtAfter: '참는 데에도 이유가 있겠네');

  test('저장한 보기 설정과 고친 내 말이 JSON 왕복 뒤에도 남고 형광펜은 움직이지 않는다', () {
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

  test('예전 이야기는 기본 설정을 쓰고 형식이 틀린 설정은 거절한다', () {
    expect(StoryCardStyle.read(null).background, 0);
    // 서버가 새 카드에 넣는 빈 설정은 기본 설정으로 읽는다
    expect(StoryCardStyle.read(<String, dynamic>{}).background, 0);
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
}
