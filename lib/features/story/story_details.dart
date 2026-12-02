import '../conversation/conversation_turn.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 클래스: StoryDraftStage
/// 목적: 카드 만들기 진행 단계(대화에서 네가 한 말 고르기 → 글로 엮기 →
///       확인하기 → 저장). 서버 카드 문서의 `buildStage`(collect·write·check·
///       save)와 같다.
/// 근거: 기획 — 09단계 결정 "'이야기 쓰는 중' 단계"
enum StoryDraftStage { collecting, writing, checking, saving;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: fromBuildStage
  /// 목적: 서버 `buildStage` 값을 단계로 바꾼다. 모르는 값은 첫 단계다.
  /// 인자: value — `buildStage` 값
  static StoryDraftStage fromBuildStage(Object? value) => switch (value) {
    'write' => writing, 'check' => checking, 'save' || 'done' => saving, _ => collecting,
  };
}

/// 작성: 기존 개발팀
/// 변수: storyFrogAssets
/// 목적: 이야기 카드의 개굴이 한마디 옆에 쓰는 그림 9장.
const storyFrogAssets = [
  'assets/images/frog_chat_01.png', 'assets/images/frog_chat_02.png',
  'assets/images/frog_chat_03.png', 'assets/images/frog_chat_04.png',
  'assets/images/frog_chat_05.png', 'assets/images/frog_chat_06.png',
  'assets/images/frog_chat_07.png', 'assets/images/frog_chat_08.png',
  'assets/images/frog_chat_09.png',
];

/// 작성: 기존 개발팀
/// 함수: isStoryUserMessage
/// 목적: 이야기 재료로 쓰는 사용자 말(실제 감상)인지 판단한다.
/// 인자: message — 메시지
bool isStoryUserMessage(Map message) => isConversationMaterial(message);

/// 작성: 기존 개발팀
/// 함수: storyUserWords
/// 목적: 대화에서 실제 감상인 사용자 말만 순서대로 뽑는다.
/// 인자: messages — 대화 메시지
/// 반환: 앞뒤 공백을 지운 말 목록
List<String> storyUserWords(Iterable<dynamic> messages) => messages.whereType<Map>()
  .where(isStoryUserMessage).map((message) => (message['content'] as String).trim()).toList();

/// 작성: 기존 개발팀
/// 함수: storyConversationExcerpt
/// 목적: 카드 정보가 없는 예전 기록에 보일 "내 말"을 만든다. AI 요약을 지어내지
///       않고 사용자가 실제로 한 말을 이어 붙인다.
/// 인자: messages — 대화 메시지
/// 반환: 이어 붙인 말. 150자를 넘으면 자르고 …를 붙인다. 말이 없으면 빈 문자열
/// 근거: 기획 — 최종기획서 4-2 "사용자가 실제로 한 말만 사용"
String storyConversationExcerpt(Iterable<dynamic> messages) {
  final words = storyUserWords(messages);
  if (words.isEmpty) return '';

  // 사용자 말을 하나로 이어 붙이고 공백을 하나로 줄인다
  final combined = words.join(' ').replaceAll(RegExp(r'\s+'), ' ');

  // 150자를 넘으면 자르고 말줄임표를 붙인다
  return combined.runes.length <= 150
      ? combined
      : '${String.fromCharCodes(combined.runes.take(150))}…';
}

/// 작성: 기존 개발팀
/// 함수: legacyStoryFrogIndex
/// 목적: 카드 정보가 없는 예전 기록의 개굴이 그림을 이야기 id로 정한다. 같은
///       기록은 늘 같은 그림이다.
/// 인자: storyId — 이야기 id
/// 반환: `storyFrogAssets` 순번
/// 식: djb2 해시(hash = hash × 33 + 글자) % 그림 수
int legacyStoryFrogIndex(String storyId) {
  var hash = 5381;
  for (final unit in storyId.codeUnits) {
    hash = (hash * 33 + unit) & 0x7fffffff;
  }
  return hash % storyFrogAssets.length;
}

/// 작성: 기존 개발팀
/// 함수: legacyStoryComment
/// 목적: 카드 정보가 없는 예전 기록에 보일 개굴이 한마디를 이야기 id로 고른다.
/// 인자: storyId — 이야기 id
/// 반환: 정해 둔 세 문장 중 하나
String legacyStoryComment(String storyId) {
  const lines = [
    '네가 남긴 생각을 천천히 다시 읽어 보자.',
    '한 장에 남긴 네 이야기를 오래 간직해 보자.',
    '다시 펼쳐 보면 또 다른 생각이 떠오를지도 몰라.',
  ];
  return lines[legacyStoryFrogIndex(storyId) % lines.length];
}

/// 작성: 기존 개발팀
/// 클래스: StoryDetails
/// 목적: 이야기 카드의 내 말 요약, 개굴이 한마디, 그림 번호, 달라진 생각.
///       본문과 따로 저장해 형광펜 위치가 바뀌지 않게 하고, 한 번 저장하면
///       다시 열어도 개굴이 한마디가 바뀌지 않는다. 예전 기록에는 없을 수 있다.
class StoryDetails {
  /// 작성: 기존 개발팀
  /// 함수: StoryDetails
  /// 목적: 카드 정보 값을 만든다.
  /// 인자: summary — 내 말 요약(500자 이하)
  ///       comment — 개굴이 한마디(160자 이하)
  ///       frogIndex — 개굴이 그림 순번
  ///       thoughtBefore — 달라진 생각의 처음(160자 이하). 없으면 빈 문자열
  ///       thoughtAfter — 달라진 생각의 지금(160자 이하). 없으면 빈 문자열
  const StoryDetails({required this.summary, required this.comment, required this.frogIndex,
    this.thoughtBefore = '', this.thoughtAfter = ''});
  final String summary, comment, thoughtBefore, thoughtAfter;
  final int frogIndex;

  /// 작성: 기존 개발팀
  /// 함수: frogAsset
  /// 목적: 개굴이 그림 경로를 돌려준다.
  String get frogAsset => storyFrogAssets[frogIndex];

  /// 작성: 기존 개발팀
  /// 함수: hasChangedThought
  /// 목적: 처음·지금 생각이 모두 있는지 알려 준다.
  bool get hasChangedThought => thoughtBefore.isNotEmpty && thoughtAfter.isNotEmpty;

  /// 작성: 기존 개발팀
  /// 함수: copyWith
  /// 목적: 요약·달라진 생각만 바꾼 새 값을 만든다(한마디·그림은 그대로).
  /// 인자: summary — null이면 그대로
  ///       thoughtBefore — null이면 그대로
  ///       thoughtAfter — null이면 그대로
  StoryDetails copyWith({String? summary, String? thoughtBefore, String? thoughtAfter}) =>
    StoryDetails(summary: summary ?? this.summary, comment: comment, frogIndex: frogIndex,
      thoughtBefore: thoughtBefore ?? this.thoughtBefore,
      thoughtAfter: thoughtAfter ?? this.thoughtAfter);

  /// 작성: 기존 개발팀
  /// 함수: toMap
  /// 목적: Firestore에 저장할 형태(버전 1)로 바꾼다. 달라진 생각은 둘 다 있을
  ///       때만 넣는다.
  Map<String, dynamic> toMap() => {
    'version': 1, 'summary': summary, 'comment': comment, 'frogIndex': frogIndex,
    if (hasChangedThought) 'thoughtBefore': thoughtBefore,
    if (hasChangedThought) 'thoughtAfter': thoughtAfter,
  };

  /// 작성: 기존 개발팀
  /// 함수: read
  /// 목적: 저장된 카드 정보를 검사해 읽는다.
  /// 인자: value — 저장된 값
  /// 반환: 카드 정보. 버전·길이·그림 번호가 맞지 않거나 달라진 생각이 한쪽만
  ///       있으면 null
  static StoryDetails? read(Object? value) {
    if (value is! Map || value['version'] is! int || value['version'] != 1) return null;
    final summary = value['summary'], comment = value['comment'], index = value['frogIndex'];
    if (summary is! String || summary.trim().isEmpty || summary.length > 500 ||
        comment is! String || comment.trim().isEmpty || comment.length > 160 ||
        index is! int || index < 0 || index >= storyFrogAssets.length) {
      return null;
    }
    final before = value['thoughtBefore'] ?? '', after = value['thoughtAfter'] ?? '';
    if (before is! String || after is! String || before.length > 160 || after.length > 160 ||
        before.trim().isEmpty != after.trim().isEmpty) {
      return null;
    }
    return StoryDetails(summary: summary.trim(), comment: comment.trim(), frogIndex: index,
      thoughtBefore: before.trim(), thoughtAfter: after.trim());
  }
}
