// 대화 진행 규칙(차례 계획·답 검사·이야기 제안·인용·반대편)은 07단계에서 서버
// (`functions/src/chat/turn_rules.ts`, `turn_policy.ts`)로 옮겼다. 여기에는
// 화면과 초안이 쓰는 메시지 판단만 남는다.

/// 작성: 기존 개발팀
/// 수정: 2026-11-30 20:29 · 박건준
/// 변수: conversationQuestionRequest, conversationContinueRequest
/// 목적: 앱 버튼이 보내는 조작 문구. 감상으로 세지 않는다. 서버의
///       `QUESTION_REQUEST`·`CONTINUE_REQUEST`와 같아야 한다.
const conversationQuestionRequest = '이 질문은 건너뛸게. 다른 질문을 해 줘.'; // "다른 질문" 버튼
const conversationContinueRequest = '조금 더 이야기하고 싶어.'; // "더 이야기하기" 버튼

/// 작성: 2026-11-30 22:40 · 박건준
/// 변수: conversationConnectionDeny
/// 목적: 연결 질문에 서버가 붙이는 "아니야" 선택지. 감상이 아니라 조작으로
///       본다(이야기 카드에 넣지 않는다). 서버 `turn_rules.ts`의
///       `CONNECTION_DENY`와 같은 문구다.
/// 근거: 기획 — 08단계 결정 "선택지 '그건 좀 달라'"
const conversationConnectionDeny = '그건 좀 달라';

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
/// 수정: 2026-11-30 21:47 · 박건준
/// 함수: isConversationControl
/// 목적: 사용자 메시지가 감상이 아닌 조작인지 판단한다. 주제 칩·건너뛰기·
///       더 이야기하기·잘 모르겠어·연결 부정("그건 좀 달라"), 짧은 맞장구
///       (응·네·그래 등), ㅋㅋ·ㅠㅠ만 있는 말은 조작으로 본다.
/// 인자: message — 메시지
/// 반환: 조작이면 true. 글이 없어도 true
bool isConversationControl(Map message) {
  final text = message['content'];
  if (text is! String) return true;
  if (const ['topic', 'skip', 'continue', 'unsure', 'compose'].contains(message['kind'])) return true;
  final plain = text.trim();
  final short = plain.replaceAll(RegExp(r'[.!?…ㅠㅜ\s]+$'), '').replaceAll(RegExp(r'\s+'), '');
  return plain == conversationQuestionRequest || plain == conversationContinueRequest ||
      plain == conversationConnectionDeny ||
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
/// 함수: conversationModelText
/// 목적: 개굴이 메시지를 AI에 넘길 글로 바꾼다(인사와 본문을 줄로 잇는다).
/// 인자: message — 개굴이 메시지
String conversationModelText(Map message) => [
  if (message['greeting'] is String) message['greeting'] as String,
  if (message['content'] is String) message['content'] as String,
].join('\n');
