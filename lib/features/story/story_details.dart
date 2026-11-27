import 'dart:convert';
import '../conversation/conversation_turn.dart';
import 'dart:math' as math;

enum StoryDraftStage { collecting, writing, saving }

const storyFrogAssets = [
  'assets/images/frog_chat_01.png', 'assets/images/frog_chat_02.png',
  'assets/images/frog_chat_03.png', 'assets/images/frog_chat_04.png',
  'assets/images/frog_chat_05.png', 'assets/images/frog_chat_06.png',
  'assets/images/frog_chat_07.png', 'assets/images/frog_chat_08.png',
  'assets/images/frog_chat_09.png',
];

bool isStoryUserMessage(Map message) => isConversationMaterial(message);

List<String> storyUserWords(Iterable<dynamic> messages) => messages.whereType<Map>()
  .where(isStoryUserMessage).map((message) => (message['content'] as String).trim()).toList();

/// Older records display real excerpts, never an invented AI summary.
/// 사용자와의 대화 전체 내용을 바탕으로 한 줄 요약문 생성
String storyConversationExcerpt(Iterable<dynamic> messages) {
  final words = storyUserWords(messages);
  if (words.isEmpty) return '';

  // 모든 대화 내용을 하나로 이어 붙인 후 공백 정렬
  final combined = words.join(' ').replaceAll(RegExp(r'\s+'), ' ');

  // 전체 요약이 너무 길 경우 150자 내외로 자르고 말줄임표(...) 처리
  return combined.runes.length <= 150
      ? combined
      : '${String.fromCharCodes(combined.runes.take(150))}…';
}

int legacyStoryFrogIndex(String storyId) {
  var hash = 5381;
  for (final unit in storyId.codeUnits) {
    hash = (hash * 33 + unit) & 0x7fffffff;
  }
  return hash % storyFrogAssets.length;
}

String legacyStoryComment(String storyId) {
  const lines = [
    '네가 남긴 생각을 천천히 다시 읽어 보자.',
    '한 장에 남긴 네 이야기를 오래 간직해 보자.',
    '다시 펼쳐 보면 또 다른 생각이 떠오를지도 몰라.',
  ];
  return lines[legacyStoryFrogIndex(storyId) % lines.length];
}

int pickStoryFrogIndex({int? previous, math.Random? random}) {
  final rng = random ?? math.Random();
  final count = storyFrogAssets.length;
  if (previous == null || previous < 0 || previous >= count) return rng.nextInt(count);
  return (previous + 1 + rng.nextInt(count - 1)) % count;
}

/// Optional on legacy reviews. Separate from body so highlight offsets remain
/// unchanged, and stored once so reopening cannot change the generated feedback.
class StoryDetails {
  const StoryDetails({required this.summary, required this.comment, required this.frogIndex,
    this.thoughtBefore = '', this.thoughtAfter = ''});
  final String summary, comment, thoughtBefore, thoughtAfter;
  final int frogIndex;
  String get frogAsset => storyFrogAssets[frogIndex];
  bool get hasChangedThought => thoughtBefore.isNotEmpty && thoughtAfter.isNotEmpty;

  StoryDetails copyWith({String? summary, String? thoughtBefore, String? thoughtAfter}) =>
    StoryDetails(summary: summary ?? this.summary, comment: comment, frogIndex: frogIndex,
      thoughtBefore: thoughtBefore ?? this.thoughtBefore,
      thoughtAfter: thoughtAfter ?? this.thoughtAfter);

  Map<String, dynamic> toMap() => {
    'version': 1, 'summary': summary, 'comment': comment, 'frogIndex': frogIndex,
    if (hasChangedThought) 'thoughtBefore': thoughtBefore,
    if (hasChangedThought) 'thoughtAfter': thoughtAfter,
  };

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

class GeneratedStory {
  const GeneratedStory({required this.title, required this.body, required this.details});
  final String title, body;
  final StoryDetails details;

}

GeneratedStory parseGeneratedStory(String raw, {required int frogIndex,
    Iterable<dynamic> messages = const []}) {
  if (raw.length > 30000 || frogIndex < 0 || frogIndex >= storyFrogAssets.length) {
    throw const FormatException('이야기 응답 형식을 확인하지 못했어요. 다시 시도해 주세요.');
  }
  final Object? decoded;
  try { decoded = jsonDecode(raw); }
  on FormatException { throw const FormatException('이야기 응답 형식을 확인하지 못했어요. 다시 시도해 주세요.'); }
  if (decoded is! Map) throw const FormatException('요약과 독후감을 다시 만들어 주세요.');
  // Keep the validated map type explicit when captured by the local function.
  final Map<dynamic, dynamic> data = decoded;
  String field(String key, int limit, {bool singleParagraph = false}) {
    final value = data[key];
    if (value is! String || value.trim().isEmpty || value.length > limit) {
      throw const FormatException('요약·본문·한줄평을 모두 만들지 못했어요. 다시 시도해 주세요.');
    }
    final text = value.replaceAll('\r\n', '\n').trim();
    return singleParagraph ? text.replaceAll(RegExp(r'\s+'), ' ') : text;
  }
  // Only verbatim excerpts from two chronological user reflections are accepted.
  // AI questions, unchosen chips, and its opposite opinion are never evidence.
  final before = data['thoughtBefore'], after = data['thoughtAfter'];
  final words = storyUserWords(messages);
  var verifiedChange = false;
  if (before is String && after is String && before.trim().isNotEmpty &&
      after.trim().isNotEmpty && before.length <= 160 && after.length <= 160 &&
      before.trim() != after.trim()) {
    for (var i = 0; i < words.length && !verifiedChange; i++) {
      if (!words[i].contains(before.trim())) continue;
      verifiedChange = words.skip(i + 1).any((word) => word.contains(after.trim()));
    }
  }
  return GeneratedStory(title: field('title', 150, singleParagraph: true), body: field('body', 12000),
    details: StoryDetails(summary: field('summary', 500, singleParagraph: true),
      comment: field('comment', 160, singleParagraph: true), frogIndex: frogIndex,
      thoughtBefore: verifiedChange ? (before as String).trim() : '',
      thoughtAfter: verifiedChange ? (after as String).trim() : ''));
}
