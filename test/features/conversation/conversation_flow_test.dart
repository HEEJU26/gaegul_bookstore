import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/conversation/conversation_turn.dart';
import 'package:gaegulbook/features/story/story_details.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-30 22:41 · 박건준
/// 함수: main
/// 목적: 앱에 남은 대화 메시지 판단(감상 세기, 선택지 읽기)을 확인한다.
///       진행 규칙(인용·반대편·이야기 제안·답 형식 검사)은 07단계에서 서버로
///       옮겨 `functions/test/unit/chat_rules.test.ts`가 확인한다.
void main() {
  /// 작성: 기존 개발팀
  /// 함수: user
  /// 목적: 사용자 메시지를 만든다.
  /// 인자: text — 말
  ///       kind — 입력 종류
  Map<String, dynamic> user(String text, {String kind = 'answer'}) =>
      {'role': 'user', 'content': text, 'kind': kind};

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 함수: opening
  /// 목적: 서버 `startSession`이 저장하는 첫 메시지 모양을 만든다.
  /// 인자: title — 책 제목
  Map<String, dynamic> opening(String title) => {
    'role': 'assistant', 'kind': 'opening', 'order': 0, 'bookDocumentId': 'book_1',
    'greeting': '왔구나! 「$title」, 오늘 읽은 만큼만 이야기해 보자. 🐸',
    'content': '오늘은 어떤 이야기부터 해 볼까?',
    'choices': conversationOpeningChoices.map((choice) => choice.toMap()).toList(),
  };

  test('주제·건너뛰기·잘 모르겠어·더 이야기하기·연결 부정은 실제 감상으로 세지 않는다', () {
    final messages = <Map>[
      opening('테스트 책'),
      user(conversationOpeningChoices.first.value, kind: 'topic'),
      user(conversationQuestionRequest, kind: 'skip'),
      user('잘 모르겠어', kind: 'unsure'), user('모르겠어요...'),
      user(conversationContinueRequest, kind: 'continue'), user('응'), user('ㅋㅋㅋ'),
      user(conversationConnectionDeny),
    ];
    expect(conversationMaterialCount(messages), 0);
    expect(storyUserWords(messages), isEmpty);
  });

  test('고른 답과 직접 쓴 감상은 모두 사용자가 실제로 한 말로 남는다', () {
    final messages = <Map>[user('나는 그 선택이 아쉬웠어'), user('그래도 친구를 도운 건 좋았어')];
    expect(conversationMaterialCount(messages), 2);
    expect(storyUserWords(messages), ['나는 그 선택이 아쉬웠어', '그래도 친구를 도운 건 좋았어']);
  });

  test('서버가 저장한 첫 메시지의 주제 칩과 책 연결이 JSON 왕복 뒤에도 남는다', () {
    final first = jsonDecode(jsonEncode(opening('서로 다른 생각'))) as Map;
    expect(first['bookDocumentId'], 'book_1');
    expect(first['greeting'], contains('서로 다른 생각'));
    expect(conversationChoices(first).length, 3);
    expect(conversationChoices(first).every((choice) => choice.kind == 'topic'), isTrue);
  });

  test('모양이 틀린 선택지는 읽지 않는다', () {
    final message = {'choices': [
      {'label': '좋았어', 'value': '좋았어', 'kind': 'answer'},
      {'label': '', 'value': '빈 이름', 'kind': 'answer'},
      {'label': '종류 틀림', 'value': '종류 틀림', 'kind': 'weird'},
    ]};
    expect(conversationChoices(message).map((c) => c.label), ['좋았어']);
  });
}
