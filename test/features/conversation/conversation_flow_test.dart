import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/conversation/conversation_turn.dart';
import 'package:gaegul_bookshop/features/story/story_details.dart';

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: 대화 진행 규칙(감상 세기, 인용, 반대편, 이야기 제안, 답 형식 검사)을
///       확인한다.
void main() {
  /// 작성: 기존 개발팀
  /// 함수: user
  /// 목적: 사용자 메시지를 만든다.
  /// 인자: text — 말
  ///       kind — 입력 종류
  Map<String, dynamic> user(String text, {String kind = 'answer'}) =>
      {'role': 'user', 'content': text, 'kind': kind};

  /// 작성: 기존 개발팀
  /// 함수: reply
  /// 목적: AI 답 JSON을 만든다(선택지 두 개 포함).
  /// 인자: quote — 인용
  ///       perspective — `normal` 또는 `opposite`
  ///       text — 답 글
  String reply({String quote = '', String perspective = 'normal',
      String text = '그 선택이 다른 사람에게는 어떤 의미였을까?'}) => jsonEncode({
    'reply': text, 'quote': quote,
    'choices': ['도움을 받은 기분일 것 같아', '조금 부담스러웠을 것 같아'], 'perspective': perspective,
  });

  test('주제·건너뛰기·잘 모르겠어·더 이야기하기만으로는 이야기를 만들지 않는다', () {
    final messages = <Map>[
      ...conversationOpening('테스트 책'),
      user(conversationOpeningChoices.first.value, kind: 'topic'),
      user(conversationQuestionRequest, kind: 'skip'),
      user('잘 모르겠어', kind: 'unsure'), user('모르겠어요...'),
      user(conversationContinueRequest, kind: 'continue'),
    ];
    expect(conversationMaterialCount(messages), 0);
    expect(storyUserWords(messages), isEmpty);
    expect(shouldSuggestConversationStory(messages), isFalse);
  });

  test('고른 답과 직접 쓴 감상은 모두 사용자가 실제로 한 말로 남는다', () {
    final messages = <Map>[user('나는 그 선택이 아쉬웠어'), user('그래도 친구를 도운 건 좋았어')];
    expect(conversationMaterialCount(messages), 2);
    expect(storyUserWords(messages), ['나는 그 선택이 아쉬웠어', '그래도 친구를 도운 건 좋았어']);
  });

  test('새 첫 선택지와 책 연결이 Firestore 호환 JSON 왕복 뒤에도 남는다', () {
    final messages = jsonDecode(jsonEncode(conversationOpening('서로 다른 생각', bookDocumentId: 'book_1'))) as List;
    final first = messages.first as Map;
    expect(first['bookDocumentId'], 'book_1');
    expect(first['greeting'], contains('서로 다른 생각'));
    expect(conversationChoices(first).length, 3);
    expect(conversationChoices(first).every((choice) => choice.kind == 'topic'), isTrue);
    expect(messages.length, 1); // 기존 41메시지 제한 안에 사용자 말·답 20쌍이 들어갈 자리를 남긴다
  });

  test('지어낸 인용은 버리고 사용자가 한 말 그대로의 인용만 남긴다', () {
    final messages = <Map>[user('친구를 도운 장면이 좋았어')];
    final good = parseConversationReply(reply(quote: '친구를 도운 장면',
      text: '친구를 도운 장면이 특히 남았네. 도움받은 친구는 어떤 기분이었을까?'), messages,
      allowOpposite: false, suggestStory: false);
    final invented = parseConversationReply(reply(quote: '나도 왕따를 당했어'), messages,
      allowOpposite: false, suggestStory: false);
    expect(good['quote'], '친구를 도운 장면');
    expect(invented['quote'], isEmpty);
    expect(conversationChoices(good).last.kind, 'unsure');
  });

  test('반대편 개굴이는 주제 칩이 아니라 실제 생각 뒤에 한 번 나온다', () {
    final messages = <Map>[user('인물 이야기', kind: 'topic'), user('안타까웠어')];
    expect(canOfferOppositePerspective(messages), isFalse);
    messages.add(user('도와줄 친구가 있었으면 좋겠어'));
    expect(canOfferOppositePerspective(messages), isTrue);
    messages.add(parseConversationReply(reply(perspective: 'opposite'), messages,
      allowOpposite: true, suggestStory: false));
    messages.add(user('다르게 볼 수도 있겠네'));
    expect(canOfferOppositePerspective(messages), isFalse);
  });

  test('실제 감상 5개에서 이야기를 제안하고 더 이야기하면 다음 제안을 미룬다', () {
    final messages = <Map>[for (var i = 0; i < 4; i++) user('내 생각 $i')];
    messages.add(user('잘 모르겠어', kind: 'unsure'));
    expect(shouldSuggestConversationStory(messages, recommendedTurns: 5), isFalse);
    messages.add(user('나중에는 생각이 조금 달라졌어'));
    expect(shouldSuggestConversationStory(messages, recommendedTurns: 5), isTrue);
    messages.add(user(conversationContinueRequest, kind: 'continue'));
    messages.add(user('아직 한 가지 더 이야기하고 싶어'));
    expect(shouldSuggestConversationStory(messages, recommendedTurns: 5), isFalse);
    messages.add(user('이제 다른 선택도 이해가 돼'));
    expect(shouldSuggestConversationStory(messages, recommendedTurns: 5), isTrue);
  });

  test('형식이 틀린 AI 답은 대화에 저장되지 않는다', () {
    for (final raw in ['[]', 'not json', '{"reply":""}', jsonEncode({
      'reply': '이야기하자', 'quote': '', 'choices': ['a\nb'], 'perspective': 'normal',
    })]) {
      expect(() => parseConversationReply(raw, [], allowOpposite: false, suggestStory: false),
        throwsA(isA<ConversationReplyFormatException>()));
    }
  });

  test('사용자 말과 개굴이 답 한 쌍을 더하기 전에 기존 메시지 제한을 지킨다', () {
    expect(canAppendConversationTurn(List<Map>.filled(39, {'role': 'assistant'})), isTrue);
    expect(canAppendConversationTurn(List<Map>.filled(40, {'role': 'assistant'})), isFalse);
    expect(canAppendConversationTurn(List<Map>.filled(41, {'role': 'assistant'})), isFalse);
  });

  test('짧고 확신 없는 답에는 선택지를 주고 맞장구만으로는 이야기를 만들지 않는다', () {
    final messages = <Map>[
      ...conversationOpening('모순'), user('응'), user('ㅋㅋ'), user('잘 모르겠어ㅠㅠ'),
    ];
    expect(conversationMaterialCount(messages), 0);
    expect(storyUserWords(messages), isEmpty);
    expect(ConversationTurnPlan.forMessages(messages).phase, 'gentle');
    messages.add(user('슬펐어'));
    expect(conversationMaterialCount(messages), 1);
    expect(ConversationTurnPlan.forMessages(messages).gentleChoices, isTrue);
  });

  test('시연 흐름은 감상 2개에서 반대편을 한 번, 3개에서 이야기를 제안한다', () {
    final messages = <Map>[...conversationOpening('모순'),
      user(conversationOpeningChoices.first.value, kind: 'topic')];
    ConversationTurnPlan plan() => ConversationTurnPlan.forMessages(messages, recommendedTurns: 3);
    expect(plan().phase, 'topic');
    messages.add(user('주인공의 결정이 마음에 남았어'));
    expect(plan().opposite, isFalse);
    messages.add(user('다른 사람을 기다려 주는 게 좋아'));
    expect(plan().opposite, isTrue);
    final opposite = parseConversationReply(reply(perspective: 'opposite',
      text: '만약 그 사람은 혼자 있고 싶었다면, 기다림이 부담일 수도 있지 않을까?'),
      messages, allowOpposite: true, suggestStory: false);
    messages.add(opposite);
    messages.add(user('그래도 나는 기다려 주는 게 좋아'));
    expect(plan().opposite, isFalse);
    expect(plan().phase, 'wrap');
    expect(plan().suggestStory, isTrue);
    expect(storyUserWords(messages).last, '그래도 나는 기다려 주는 게 좋아');
    messages.add(user(conversationContinueRequest, kind: 'continue'));
    expect(plan().phase, 'continue');
    expect(plan().suggestStory, isFalse);
    messages.add(user('다른 장면도 기억에 남아'));
    expect(plan().suggestStory, isFalse);
    messages.add(user('다음에도 비슷한 선택을 할 것 같아'));
    expect(plan().suggestStory, isTrue);
  });

  test('책 없는 대화, 건너뛰기, 잘 모르겠어는 새 반대편이나 마무리를 부르지 않는다', () {
    final messages = <Map>[for (var i = 0; i < 5; i++) user('내 생각은 $i 이야')];
    messages.add(user(conversationQuestionRequest, kind: 'skip'));
    expect(ConversationTurnPlan.forMessages(messages).phase, 'skip');
    expect(ConversationTurnPlan.forMessages(messages).suggestStory, isFalse);
    messages.add(user('모르겠어', kind: 'unsure'));
    expect(ConversationTurnPlan.forMessages(messages).opposite, isFalse);
    expect(ConversationTurnPlan.forMessages(messages).suggestStory, isFalse);
    expect(ConversationTurnPlan.forMessages(messages.take(2).toList(), freeConversation: true).opposite, isFalse);
  });

  test('문장 안 인용은 선택이며 마지막 답에서만, 연달아 하지 않는다', () {
    final messages = <Map>[user('친구가 끝까지 기다려 주는 장면이 좋았어')];
    const quote = '끝까지 기다려 주는';
    const text = '끝까지 기다려 주는 마음이 남았네. 기다림을 받은 친구는 어떤 기분이었을까?';
    final first = parseConversationReply(reply(quote: quote, text: text), messages,
      allowOpposite: false, suggestStory: false);
    expect(first['quote'], quote);
    final detached = parseConversationReply(reply(quote: quote), messages,
      allowOpposite: false, suggestStory: false);
    expect(detached['quote'], isEmpty);
    messages.add(first);
    messages.add(user('끝까지 기다려 주는 마음이 나도 좋아'));
    final second = parseConversationReply(reply(quote: quote,
      text: '끝까지 기다려 주는 게 너에게는 든든하네. 너라면 얼마나 기다려 줄 수 있을까?'),
      messages, allowOpposite: true, suggestStory: false);
    expect(second['quote'], isEmpty);
    messages.add({...second, 'quote': ''});
    messages.add(user('그래도 가끔은 혼자 있고 싶을 때도 있을 것 같아'));
    final stale = parseConversationReply(reply(quote: quote,
      text: '끝까지 기다려 주는 것도 다르게 느껴지네. 이번에는 어떤 마음이 들어?'),
      messages, allowOpposite: false, suggestStory: false);
    expect(stale['quote'], isEmpty);
  });

  test('질문이 여럿이거나 되풀이되거나 너무 긴 답은 다시 요청한다', () {
    final messages = <Map>[{'role': 'assistant', 'content': '어떤 기분이 들었어?'}, user('기뻤어')];
    for (final text in ['왜 기뻤어? 어떤 장면이었어?', '기뻤구나. 어떤 기분이 들었어?',
      '하나야. 둘이야. 셋이야. 넷이야.', List.filled(361, '가').join()]) {
      expect(() => parseConversationReply(reply(text: text), messages,
        allowOpposite: false, suggestStory: false), throwsA(isA<ConversationReplyFormatException>()));
    }
    expect(() => parseConversationReply(reply(perspective: 'opposite', text: '반대로 볼 수도 있어.'),
      messages, allowOpposite: true, suggestStory: false), throwsA(isA<ConversationReplyFormatException>()));
    expect(() => parseConversationReply(reply(perspective: 'opposite', text: '다르게 볼 수도 있지 않을까?'),
      messages, allowOpposite: false, suggestStory: false), throwsA(isA<ConversationReplyFormatException>()));
  });
}
