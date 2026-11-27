import 'dart:convert';

const conversationQuestionRequest = '이 질문은 건너뛸게. 다른 질문을 해 줘.';
const conversationContinueRequest = '조금 더 이야기하고 싶어.';
// Normal use suggests a story at five reflections; exhibition/demo mode at three.
const conversationDemoMode = bool.fromEnvironment('GAEGUL_CHAT_DEMO', defaultValue: false);
const conversationRecommendedTurns = conversationDemoMode ? 3 : 5;
const conversationMessageLimit = 41;

class ConversationChoice {
  const ConversationChoice(this.label, {String? value, this.kind = 'answer'})
      : value = value ?? label;
  final String label, value, kind;
  Map<String, dynamic> toMap() => {'label': label, 'value': value, 'kind': kind};
  static ConversationChoice? read(Object? value) {
    if (value is! Map) return null;
    final label = value['label'], text = value['value'], kind = value['kind'];
    if (label is! String || label.trim().isEmpty || label.length > 60 ||
        text is! String || text.trim().isEmpty || text.length > 150 ||
        !const ['answer', 'topic', 'unsure', 'compose'].contains(kind)) {
      return null;
    }
    return ConversationChoice(label.trim(), value: text.trim(), kind: kind as String);
  }
}

const conversationOpeningChoices = [
  ConversationChoice('💗 마음이 움직인 장면', value: '마음이 움직인 장면부터 이야기할래.', kind: 'topic'),
  ConversationChoice('👤 신경 쓰인 인물', value: '신경 쓰인 인물이나 글쓴이의 생각부터 이야기할래.', kind: 'topic'),
  ConversationChoice('💡 나라면?', value: '나라면 어땠을지 이야기할래.', kind: 'topic'),
];

List<ConversationChoice> conversationChoices(Map message) => message['choices'] is List
    ? (message['choices'] as List).map(ConversationChoice.read)
        .whereType<ConversationChoice>().take(3).toList(growable: false)
    : const [];

List<Map<String, dynamic>> conversationOpening(String title, {String? bookDocumentId}) => [{
  'role': 'assistant', 'kind': 'opening',
  'greeting': '왔구나! 「$title」, 오늘 읽은 만큼만 이야기해 보자. 🐸',
  'content': '오늘은 어떤 이야기부터 해 볼까?',
  'choices': conversationOpeningChoices.map((choice) => choice.toMap()).toList(),
  if (bookDocumentId != null && bookDocumentId.isNotEmpty) 'bookDocumentId': bookDocumentId,
}];

bool isConversationControl(Map message) {
  final text = message['content'];
  if (text is! String) return true;
  if (const ['topic', 'skip', 'continue', 'unsure', 'compose'].contains(message['kind'])) return true;
  final plain = text.trim();
  final short = plain.replaceAll(RegExp(r'[.!?…ㅠㅜ\s]+$'), '').replaceAll(RegExp(r'\s+'), '');
  return plain == conversationQuestionRequest || plain == conversationContinueRequest ||
      conversationOpeningChoices.any((choice) => choice.value == plain || choice.label == plain) ||
      isUncertainConversationAnswer(plain) ||
      const ['다른질문', '다른질문해줘', '응', '응응', '네', '넵', '예', 'ㅇㅇ', '어',
        '그래', '알겠어', '알겠어요', '오케이'].contains(short) ||
      RegExp(r'^[ㅋㅎㅠㅜ\s.!?…]+$').hasMatch(plain);
}

bool isUncertainConversationAnswer(String text) {
  final plain = text.trim().replaceAll(RegExp(r'[.!?…ㅠㅜ\s]+$'), '')
    .replaceAll(RegExp(r'\s+'), '');
  return const ['잘모르겠어', '모르겠어', '모르겠어요', '잘모르겠어요', '몰라', '몰라요',
    '잘모르겠는데', '생각이안나', '생각안나', '기억이안나', '기억안나'].contains(plain);
}

bool needsGentleConversationChoices(List<Map> messages) {
  if (messages.isEmpty || messages.last['role'] != 'user') return false;
  final last = messages.last, text = last['content'];
  if (text is! String) return false;
  if (last['kind'] == 'unsure' || isUncertainConversationAnswer(text)) return true;
  if (const ['topic', 'skip', 'continue'].contains(last['kind']) ||
      text == conversationQuestionRequest || text == conversationContinueRequest) {
    return false;
  }
  return text.trim().runes.length <= 12;
}

bool isConversationMaterial(Map message) => message['role'] == 'user' &&
    message['content'] is String && (message['content'] as String).trim().isNotEmpty &&
    !isConversationControl(message);

int conversationMaterialCount(Iterable<Map> messages) => messages.where(isConversationMaterial).length;
bool canAppendConversationTurn(Iterable<Map> messages) => messages.length + 2 <= conversationMessageLimit;

/// A topic tap or an app command must not count as a personal reflection.
bool shouldSuggestConversationStory(List<Map> messages,
    {int recommendedTurns = conversationRecommendedTurns}) {
  if (messages.isEmpty || !isConversationMaterial(messages.last)) return false;
  var material = 0, lastContinueAt = -1;
  for (final message in messages) {
    if (isConversationMaterial(message)) material++;
    if (message['role'] == 'user' && message['content'] == conversationContinueRequest) lastContinueAt = material;
  }
  return material >= recommendedTurns &&
      (lastContinueAt < 0 || material >= lastContinueAt + 2);
}

bool canOfferOppositePerspective(List<Map> messages) =>
    conversationMaterialCount(messages) >= 2 &&
    !messages.any((message) => message['role'] == 'assistant' && message['perspective'] == 'opposite') &&
    messages.isNotEmpty && isConversationMaterial(messages.last);

class ConversationTurnPlan {
  const ConversationTurnPlan({required this.materials, required this.phase,
    required this.gentleChoices, required this.allowQuote,
    required this.opposite, required this.suggestStory});
  final int materials;
  final String phase;
  final bool gentleChoices, allowQuote, opposite, suggestStory;

  factory ConversationTurnPlan.forMessages(List<Map> messages,
      {bool freeConversation = false, int recommendedTurns = conversationRecommendedTurns}) {
    final suggest = shouldSuggestConversationStory(messages, recommendedTurns: recommendedTurns);
    final opposite = !suggest && !freeConversation && canOfferOppositePerspective(messages);
    final last = messages.isEmpty ? const <String, dynamic>{} : messages.last;
    final gentle = needsGentleConversationChoices(messages);
    final phase = suggest ? 'wrap' : opposite ? 'opposite'
      : last['kind'] == 'topic' ? 'topic'
      : last['content'] == conversationQuestionRequest ? 'skip'
      : last['content'] == conversationContinueRequest ? 'continue'
      : gentle ? 'gentle' : 'explore';
    return ConversationTurnPlan(materials: conversationMaterialCount(messages), phase: phase,
      gentleChoices: gentle, allowQuote: canQuoteConversationAnswer(messages),
      opposite: opposite, suggestStory: suggest);
  }
}

String conversationModelText(Map message) => [
  if (message['greeting'] is String) message['greeting'] as String,
  if (message['content'] is String) message['content'] as String,
].join('\n');

/// Quote only the latest actual answer, occasionally, and only inside the reply.
/// Topic labels and yesterday's words must never be highlighted as this answer.
bool canQuoteConversationAnswer(List<Map> messages) {
  if (messages.isEmpty || !isConversationMaterial(messages.last) ||
      needsGentleConversationChoices(messages)) {
    return false;
  }
  for (final message in messages.reversed.skip(1)) {
    if (message['role'] != 'assistant') continue;
    return message['quote'] is! String || (message['quote'] as String).trim().isEmpty;
  }
  return true;
}

String _lastQuestion(String text) {
  final matches = RegExp(r'[^.!?。？！]*[?？]').allMatches(text).toList();
  return matches.isEmpty ? '' : matches.last.group(0)!.replaceAll(RegExp(r'\s+'), '');
}

bool _hasRepeatedQuestion(String reply, List<Map> messages) {
  final question = _lastQuestion(reply);
  if (question.isEmpty) return false;
  return messages.reversed.where((m) => m['role'] == 'assistant').take(2)
    .any((m) => m['content'] is String && _lastQuestion(m['content'] as String) == question);
}

class ConversationReplyFormatException implements Exception {
  const ConversationReplyFormatException();
}

/// The model cannot put invented words in the user's quote or choose the
/// milestone. Both are checked against the actual saved transcript.
Map<String, dynamic> parseConversationReply(String raw, List<Map> messages,
    {required bool allowOpposite, required bool suggestStory}) {
  if (raw.length > 16000) throw const ConversationReplyFormatException();
  final Object? decoded;
  try { decoded = jsonDecode(raw); }
  on FormatException { throw const ConversationReplyFormatException(); }
  if (decoded is! Map) throw const ConversationReplyFormatException();
  final reply = decoded['reply'], rawQuote = decoded['quote'], choices = decoded['choices'];
  if (reply is! String || reply.trim().isEmpty || reply.runes.length > 360 ||
      rawQuote is! String || rawQuote.length > 100 || choices is! List ||
      choices.length > 3 ||
      !const ['normal', 'opposite'].contains(decoded['perspective'])) {
    throw const ConversationReplyFormatException();
  }
  final text = reply.replaceAll(RegExp(r'\s+'), ' ').trim();
  final questionCount = RegExp(r'[?？]').allMatches(text).length;
  final sentenceCount = RegExp(r'[^.!?。？！]+[.!?。？！]*').allMatches(text)
    .where((m) => RegExp(r'[가-힣a-zA-Z0-9]').hasMatch(m.group(0)!)).length;
  if (questionCount > 1 || sentenceCount < 1 || sentenceCount > 3 ||
      (decoded['perspective'] == 'opposite' && (!allowOpposite || questionCount != 1)) ||
      text.contains('```') || text.contains('**') || _hasRepeatedQuestion(text, messages)) {
    throw const ConversationReplyFormatException();
  }
  final clean = <ConversationChoice>[];
  for (final choice in choices) {
    if (choice is! String || choice.trim().isEmpty || choice.length > 60 || choice.contains('\n')) {
      throw const ConversationReplyFormatException();
    }
    final label = choice.trim();
    if (label.runes.length > 30) throw const ConversationReplyFormatException();
    if (clean.any((c) => c.value == label) || isUncertainConversationAnswer(label)) continue;
    clean.add(ConversationChoice(label, kind: label == '직접 이야기할게' ? 'compose' : 'answer'));
  }
  if (!suggestStory && clean.length < 2) throw const ConversationReplyFormatException();
  final quote = rawQuote.trim();
  final actualQuote = canQuoteConversationAnswer(messages) && quote.runes.length >= 2 &&
      quote.runes.length <= 28 && (messages.last['content'] as String).contains(quote) &&
      text.contains(quote) ? quote : '';
  // Always leave a low-pressure way to answer, even if the model omitted it.
  final safeChoices = [...clean.take(2), const ConversationChoice('잘 모르겠어', kind: 'unsure')];
  return {
    'role': 'assistant', 'content': text, 'quote': actualQuote,
    'perspective': allowOpposite && decoded['perspective'] == 'opposite' ? 'opposite' : 'normal',
    'choices': safeChoices.map((choice) => choice.toMap()).toList(),
    'suggestStory': suggestStory,
  };
}
