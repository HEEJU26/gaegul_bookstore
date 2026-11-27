import 'dart:convert';

/// 작성: 기존 개발팀
/// 변수: conversationQuestionRequest, conversationContinueRequest
/// 목적: 앱 버튼이 보내는 조작 문구. 감상으로 세지 않는다.
const conversationQuestionRequest = '이 질문은 건너뛸게. 다른 질문을 해 줘.'; // "다른 질문" 버튼
const conversationContinueRequest = '조금 더 이야기하고 싶어.'; // "더 이야기하기" 버튼

/// 작성: 기존 개발팀
/// 변수: conversationDemoMode
/// 목적: 시연 모드. `--dart-define`(`GAEGUL_CHAT_DEMO=true`)으로 켠다.
const conversationDemoMode = bool.fromEnvironment('GAEGUL_CHAT_DEMO', defaultValue: false);

/// 작성: 기존 개발팀
/// 변수: conversationRecommendedTurns
/// 목적: 이야기 만들기를 제안하는 실제 감상 수. 보통 5개, 시연 모드 3개.
/// 근거: 기획 — 최종기획서 4-2는 책 카드를 실제 감상 3개부터 만든다. 기존
///       코드는 5개(시연 3개)로 기획과 다르다. 09단계 카드 개편에서 바뀐다
const conversationRecommendedTurns = conversationDemoMode ? 3 : 5;

/// 작성: 기존 개발팀
/// 변수: conversationMessageLimit
/// 목적: 이야기 하나에 저장하는 대화 메시지 최대 개수(개굴이 첫 말 포함).
/// 근거: 기획 — 최종기획서 3장 "대화 길이: 최대 41메시지 → 제한 해제".
///       기존 41개 제한의 이유는 미확인. 07단계 대화 서버 이전에서 해제된다
const conversationMessageLimit = 41;

/// 작성: 기존 개발팀
/// 클래스: ConversationChoice
/// 목적: 대화 선택지 칩 하나.
class ConversationChoice {
  /// 작성: 기존 개발팀
  /// 함수: ConversationChoice
  /// 목적: 선택지를 만든다.
  /// 인자: label — 칩에 보일 글
  ///       value — 누르면 보낼 글. null이면 `label`
  ///       kind — `answer`(답), `topic`(주제), `unsure`(잘 모르겠어),
  ///       `compose`(직접 쓰기)
  const ConversationChoice(this.label, {String? value, this.kind = 'answer'})
      : value = value ?? label;
  final String label, value, kind;

  /// 작성: 기존 개발팀
  /// 함수: toMap
  /// 목적: Firestore 메시지에 저장할 형태로 바꾼다.
  Map<String, dynamic> toMap() => {'label': label, 'value': value, 'kind': kind};

  /// 작성: 기존 개발팀
  /// 함수: read
  /// 목적: 저장된 선택지를 읽는다. 글 길이(이름 60자, 값 150자)와 종류를
  ///       검사한다.
  /// 인자: value — 저장된 값
  /// 반환: 선택지. 형식이 맞지 않으면 null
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

/// 작성: 기존 개발팀
/// 변수: conversationOpeningChoices
/// 목적: 대화 첫 질문의 주제 칩 세 개(마음이 움직인 장면, 신경 쓰인 인물,
///       나라면?).
const conversationOpeningChoices = [
  ConversationChoice('💗 마음이 움직인 장면', value: '마음이 움직인 장면부터 이야기할래.', kind: 'topic'),
  ConversationChoice('👤 신경 쓰인 인물', value: '신경 쓰인 인물이나 글쓴이의 생각부터 이야기할래.', kind: 'topic'),
  ConversationChoice('💡 나라면?', value: '나라면 어땠을지 이야기할래.', kind: 'topic'),
];

/// 작성: 기존 개발팀
/// 함수: conversationChoices
/// 목적: 개굴이 메시지의 선택지를 읽는다(최대 3개).
/// 인자: message — 개굴이 메시지
/// 반환: 읽을 수 있는 선택지 목록
List<ConversationChoice> conversationChoices(Map message) => message['choices'] is List
    ? (message['choices'] as List).map(ConversationChoice.read)
        .whereType<ConversationChoice>().take(3).toList(growable: false)
    : const [];

/// 작성: 기존 개발팀
/// 함수: conversationOpening
/// 목적: 책 대화의 첫 메시지(인사·첫 질문·주제 칩)를 만든다.
/// 인자: title — 책 제목
///       bookDocumentId — 서재 책 문서 id. 있으면 메시지에 남겨 나중에 책을
///       다시 찾는다
/// 반환: 메시지 하나짜리 목록
List<Map<String, dynamic>> conversationOpening(String title, {String? bookDocumentId}) => [{
  'role': 'assistant', 'kind': 'opening',
  'greeting': '왔구나! 「$title」, 오늘 읽은 만큼만 이야기해 보자. 🐸',
  'content': '오늘은 어떤 이야기부터 해 볼까?',
  'choices': conversationOpeningChoices.map((choice) => choice.toMap()).toList(),
  if (bookDocumentId != null && bookDocumentId.isNotEmpty) 'bookDocumentId': bookDocumentId,
}];

/// 작성: 기존 개발팀
/// 함수: isConversationControl
/// 목적: 사용자 메시지가 감상이 아닌 조작인지 판단한다. 주제 칩·건너뛰기·
///       더 이야기하기·잘 모르겠어, 짧은 맞장구(응·네·그래 등), ㅋㅋ·ㅠㅠ만
///       있는 말은 조작으로 본다.
/// 인자: message — 메시지
/// 반환: 조작이면 true. 글이 없어도 true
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

/// 작성: 기존 개발팀
/// 함수: isUncertainConversationAnswer
/// 목적: "잘 모르겠어", "기억 안 나" 같은 확신 없는 답인지 판단한다.
/// 인자: text — 사용자 글
/// 반환: 정해 둔 표현과 같으면 true(공백·끝 문장부호 무시)
bool isUncertainConversationAnswer(String text) {
  final plain = text.trim().replaceAll(RegExp(r'[.!?…ㅠㅜ\s]+$'), '')
    .replaceAll(RegExp(r'\s+'), '');
  return const ['잘모르겠어', '모르겠어', '모르겠어요', '잘모르겠어요', '몰라', '몰라요',
    '잘모르겠는데', '생각이안나', '생각안나', '기억이안나', '기억안나'].contains(plain);
}

/// 작성: 기존 개발팀
/// 함수: needsGentleConversationChoices
/// 목적: 마지막 사용자 답이 짧거나(12자 이하) 확신이 없어, 개굴이가 쉬운
///       양자택일로 좁혀 물어야 하는지 판단한다.
/// 인자: messages — 대화 메시지
/// 반환: 쉬운 선택지가 필요하면 true
/// 근거: 미확인 — 짧은 답 기준 12자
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

/// 작성: 기존 개발팀
/// 함수: isConversationMaterial
/// 목적: 이야기 카드 재료가 되는 실제 감상(조작이 아닌 사용자 말)인지
///       판단한다.
/// 인자: message — 메시지
/// 반환: 실제 감상이면 true
/// 근거: 기획 — 최종기획서 4-2 "사용자가 실제로 한 말만 사용"
bool isConversationMaterial(Map message) => message['role'] == 'user' &&
    message['content'] is String && (message['content'] as String).trim().isNotEmpty &&
    !isConversationControl(message);

/// 작성: 기존 개발팀
/// 함수: conversationMaterialCount
/// 목적: 실제 감상 수를 센다.
/// 인자: messages — 대화 메시지
int conversationMaterialCount(Iterable<Map> messages) => messages.where(isConversationMaterial).length;

/// 작성: 기존 개발팀
/// 함수: canAppendConversationTurn
/// 목적: 한 차례(사용자 말 + 개굴이 답)를 더 저장할 수 있는지 판단한다.
/// 인자: messages — 대화 메시지
/// 반환: 두 개를 더해도 `conversationMessageLimit` 이하면 true
bool canAppendConversationTurn(Iterable<Map> messages) => messages.length + 2 <= conversationMessageLimit;

/// 작성: 기존 개발팀
/// 함수: shouldSuggestConversationStory
/// 목적: 이번 차례에 이야기 만들기를 제안할지 정한다.
///       - 마지막 말이 실제 감상이고 감상이 `recommendedTurns`개 이상일 때
///       - "더 이야기하기"를 눌렀으면 그 뒤로 감상이 2개 더 쌓였을 때
///       주제 칩이나 앱 조작은 감상으로 세지 않는다.
/// 인자: messages — 대화 메시지
///       recommendedTurns — 제안 기준 감상 수
/// 반환: 제안하면 true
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

/// 작성: 기존 개발팀
/// 함수: canOfferOppositePerspective
/// 목적: 반대편 개굴이를 꺼낼 수 있는 상태인지 판단한다. 감상 2개 이상, 아직
///       반대편이 없었고, 마지막 말이 실제 감상일 때.
/// 인자: messages — 대화 메시지
/// 근거: 기획 — 최종기획서 4-1 "반대편 개굴이: 대화당 1회"
bool canOfferOppositePerspective(List<Map> messages) =>
    conversationMaterialCount(messages) >= 2 &&
    !messages.any((message) => message['role'] == 'assistant' && message['perspective'] == 'opposite') &&
    messages.isNotEmpty && isConversationMaterial(messages.last);

/// 작성: 기존 개발팀
/// 클래스: ConversationTurnPlan
/// 목적: 이번 차례에 앱이 정한 진행 계획(단계, 감상 수, 선택지·인용·반대편·
///       이야기 제안 여부). 대화 프롬프트와 답 검사에 쓴다.
class ConversationTurnPlan {
  /// 작성: 기존 개발팀
  /// 함수: ConversationTurnPlan
  /// 목적: 진행 계획 값을 만든다.
  /// 인자: materials — 실제 감상 수
  ///       phase — `wrap`, `opposite`, `topic`, `skip`, `continue`, `gentle`,
  ///       `explore` 중 하나
  ///       gentleChoices — 쉬운 선택지가 필요하면 true
  ///       allowQuote — 이번 답에서 인용해도 되면 true
  ///       opposite — 반대편을 꺼낼 수 있으면 true
  ///       suggestStory — 이야기 만들기를 제안하면 true
  const ConversationTurnPlan({required this.materials, required this.phase,
    required this.gentleChoices, required this.allowQuote,
    required this.opposite, required this.suggestStory});
  final int materials;
  final String phase;
  final bool gentleChoices, allowQuote, opposite, suggestStory;

  /// 작성: 기존 개발팀
  /// 함수: ConversationTurnPlan.forMessages
  /// 목적: 대화 메시지로 이번 차례 계획을 정한다. 이야기 제안이 반대편보다
  ///       먼저다. 책 없는 대화는 반대편을 꺼내지 않는다.
  /// 인자: messages — 대화 메시지
  ///       freeConversation — 책 없는 대화면 true. 최종기획서에서 삭제
  ///       결정(03단계 제거 예정)
  ///       recommendedTurns — 이야기 제안 기준 감상 수
  /// 반환: 진행 계획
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

/// 작성: 기존 개발팀
/// 함수: conversationModelText
/// 목적: 개굴이 메시지를 AI에 넘길 글로 바꾼다(인사와 본문을 줄로 잇는다).
/// 인자: message — 개굴이 메시지
String conversationModelText(Map message) => [
  if (message['greeting'] is String) message['greeting'] as String,
  if (message['content'] is String) message['content'] as String,
].join('\n');

/// 작성: 기존 개발팀
/// 함수: canQuoteConversationAnswer
/// 목적: 이번 개굴이 답에서 사용자 말을 인용해도 되는지 판단한다.
///       가장 최근의 실제 답만, 바로 앞 개굴이 답이 인용하지 않았을 때만,
///       답 안에서만 인용한다. 주제 칩이나 지난 말은 인용하지 않는다.
/// 인자: messages — 대화 메시지
/// 반환: 인용해도 되면 true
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

/// 작성: 기존 개발팀
/// 함수: _lastQuestion
/// 목적: 글의 마지막 질문 문장을 공백 없이 뽑는다.
/// 인자: text — 개굴이 답
/// 반환: 마지막 질문. 없으면 빈 문자열
String _lastQuestion(String text) {
  final matches = RegExp(r'[^.!?。？！]*[?？]').allMatches(text).toList();
  return matches.isEmpty ? '' : matches.last.group(0)!.replaceAll(RegExp(r'\s+'), '');
}

/// 작성: 기존 개발팀
/// 함수: _hasRepeatedQuestion
/// 목적: 새 답의 마지막 질문이 직전 개굴이 답 두 개의 마지막 질문과 같은지
///       본다.
/// 인자: reply — 새 답
///       messages — 대화 메시지
/// 반환: 같은 질문을 되풀이하면 true
bool _hasRepeatedQuestion(String reply, List<Map> messages) {
  final question = _lastQuestion(reply);
  if (question.isEmpty) return false;
  return messages.reversed.where((m) => m['role'] == 'assistant').take(2)
    .any((m) => m['content'] is String && _lastQuestion(m['content'] as String) == question);
}

/// 작성: 기존 개발팀
/// 클래스: ConversationReplyFormatException
/// 목적: AI 답이 정해진 형식에 맞지 않을 때 던지는 예외.
class ConversationReplyFormatException implements Exception {
  /// 작성: 기존 개발팀
  /// 함수: ConversationReplyFormatException
  /// 목적: 예외를 만든다.
  const ConversationReplyFormatException();
}

/// 작성: 기존 개발팀
/// 함수: parseConversationReply
/// 목적: AI 답(JSON)을 검사해 저장할 개굴이 메시지로 만든다. AI가 사용자 말을
///       지어 인용하거나 이야기 제안 시점을 정하지 못하게, 저장된 대화와
///       앱의 계획으로 다시 확인한다.
///       - 답: 1~3문장, 360자 이하, 물음표 하나 이하, 마크다운 없음, 직전 질문
///         반복 없음
///       - 반대편: 허락된 차례에만, 질문 하나와 함께
///       - 선택지: 30자 이하 두 개까지, 이야기 제안 차례가 아니면 두 개 필수.
///         끝에 '잘 모르겠어'를 늘 붙인다
///       - 인용: 2~28자이고 마지막 사용자 말과 답 안에 그대로 있을 때만
/// 인자: raw — AI 응답 글
///       messages — 대화 메시지
///       allowOpposite — 반대편을 허락했으면 true
///       suggestStory — 이야기 제안 차례면 true
/// 반환: 개굴이 메시지. 형식이 맞지 않으면 `ConversationReplyFormatException`
/// 근거: 기획 — 최종기획서 4-2 "질문·선택지·개굴이의 해석은 사용자 생각으로
///       쓰지 않음"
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
  // 모델이 빠뜨려도 부담 없이 답할 수 있는 길을 늘 남긴다
  final safeChoices = [...clean.take(2), const ConversationChoice('잘 모르겠어', kind: 'unsure')];
  return {
    'role': 'assistant', 'content': text, 'quote': actualQuote,
    'perspective': allowOpposite && decoded['perspective'] == 'opposite' ? 'opposite' : 'normal',
    'choices': safeChoices.map((choice) => choice.toMap()).toList(),
    'suggestStory': suggestStory,
  };
}
