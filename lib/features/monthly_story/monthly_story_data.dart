import 'dart:math' as math;
import '../archive/archive_records.dart';
import '../conversation/conversation_turn.dart';
import '../story/story_details.dart';

const monthlyStoryMinimum = 3;

DateTime storyMonth(DateTime date) => DateTime(date.year, date.month);
bool sameStoryMonth(DateTime a, DateTime b) => a.year == b.year && a.month == b.month;

class MonthlyStoryEntry {
  const MonthlyStoryEntry({required this.story, required this.group, required this.date});
  final ArchiveDocument story;
  final ArchiveStoryGroup group;
  final DateTime date;
  String get bookTitle => group.title;
  List<Map> get answers {
    final messages = story.data['messages'];
    return messages is List ? messages.whereType<Map>()
      .where(isConversationMaterial).toList(growable: false) : const [];
  }
}

class MonthlyWordEvidence {
  const MonthlyWordEvidence({required this.entry, required this.text,
    required this.messageIndex, this.occurrences = 1});
  final MonthlyStoryEntry entry;
  final String text;
  final int messageIndex, occurrences;
}

class MonthlyWord {
  const MonthlyWord({required this.word, required this.count, required this.evidence});
  final String word;
  final int count;
  final List<MonthlyWordEvidence> evidence;
}

class MonthlyThoughtChange {
  const MonthlyThoughtChange(this.entry, this.before, this.after);
  final MonthlyStoryEntry entry;
  final String before, after;
}

/// Read-only aggregation: no new Firestore fields, AI calls, or generated
/// keywords. A completed bookmark's original conversation month is stable even
/// after edits. Legacy records may fall back to updatedAt only without createdAt.
class MonthlyStoryCollection {
  MonthlyStoryCollection._(this.entries, this.now);
  final List<MonthlyStoryEntry> entries;
  final DateTime now;

  factory MonthlyStoryCollection.fromDocuments({required List<ArchiveDocument> books,
      required List<ArchiveDocument> reviews, required DateTime now}) {
    // A repeated snapshot/document must not double the counts.
    final unique = <String, ArchiveDocument>{for (final review in reviews) review.id: review};
    final saved = unique.values.where((story) => story.text('status') == 'completed' &&
      story.text('body').isNotEmpty && story.recordedAt != null &&
      !story.recordedAt!.isAfter(now)).toList();
    final groups = groupArchiveStories(books: books, reviews: saved);
    final entries = [for (final group in groups) for (final story in group.stories)
      MonthlyStoryEntry(story: story, group: group, date: story.recordedAt!)];
    entries.sort((a, b) {
      final order = b.date.compareTo(a.date);
      return order == 0 ? a.story.id.compareTo(b.story.id) : order;
    });
    return MonthlyStoryCollection._(List.unmodifiable(entries), now);
  }

  DateTime get bannerMonth => entries.isEmpty ? storyMonth(now) : storyMonth(entries.first.date);
  MonthlyStorySummary month(DateTime date) => MonthlyStorySummary._(
    storyMonth(date), List.unmodifiable(entries.where((entry) => sameStoryMonth(entry.date, date))));
}

class MonthlyStorySummary {
  MonthlyStorySummary._(this.month, this.entries) {
    final byWord = <String, List<MonthlyWordEvidence>>{};
    final answers = <MonthlyWordEvidence>[];
    for (final entry in entries) {
      final messages = entry.answers;
      for (var i = 0; i < messages.length; i++) {
        final text = archiveText(messages[i]['content']);
        answers.add(MonthlyWordEvidence(entry: entry, text: text, messageIndex: i));
        final counts = <String, int>{};
        for (final word in monthlyWordTokens(text)) {
          counts[word] = (counts[word] ?? 0) + 1;
        }
        for (final item in counts.entries) {
          byWord.putIfAbsent(item.key, () => []).add(MonthlyWordEvidence(
            entry: entry, text: text, messageIndex: i, occurrences: item.value));
        }
      }
    }
    answerCount = answers.length;
    final ranked = [for (final word in byWord.entries) MonthlyWord(word: word.key,
      count: word.value.fold<int>(0, (sum, row) => sum + row.occurrences),
      evidence: List.unmodifiable(word.value))];
    ranked.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.word.compareTo(b.word);
    });
    words = List.unmodifiable(ranked.take(5));
    final uniqueBooks = <String, MonthlyStoryEntry>{};
    for (final entry in entries.where((entry) => !entry.group.freeConversation)) {
      uniqueBooks.putIfAbsent(entry.group.key, () => entry);
    }
    books = List.unmodifiable(uniqueBooks.values);
    // The two quotes remain actual user messages. Prefer different stories.
    final candidates = <MonthlyWordEvidence>[
      if (words.isNotEmpty) ...words.first.evidence, ...answers,
    ];
    final selected = <MonthlyWordEvidence>[];
    for (final answer in candidates) {
      if (selected.any((old) => old.entry.story.id == answer.entry.story.id || old.text == answer.text)) continue;
      selected.add(answer);
      if (selected.length == 2) break;
    }
    if (selected.length < 2) {
      for (final answer in candidates) {
        if (selected.any((old) => old.text == answer.text)) continue;
        selected.add(answer);
        if (selected.length == 2) break;
      }
    }
    quotes = List.unmodifiable(selected);
    // Re-check stored/editable thoughts against chronological user evidence.
    // A polished story summary must not become a quote that the user never said.
    for (final entry in entries) {
      final details = StoryDetails.read(entry.story.data['storyDetails']);
      if (details == null || !details.hasChangedThought || details.thoughtBefore == details.thoughtAfter) continue;
      final texts = entry.answers.map((message) => archiveText(message['content'])).toList();
      var valid = false;
      for (var i = 0; i < texts.length - 1 && !valid; i++) {
        if (texts[i].contains(details.thoughtBefore)) {
          valid = texts.skip(i + 1).any((text) => text.contains(details.thoughtAfter));
        }
      }
      if (valid) {
        changedThought = MonthlyThoughtChange(entry, details.thoughtBefore, details.thoughtAfter);
        break;
      }
    }
  }
  final DateTime month;
  final List<MonthlyStoryEntry> entries;
  late final List<MonthlyWord> words;
  late final List<MonthlyStoryEntry> books;
  late final List<MonthlyWordEvidence> quotes;
  late final int answerCount;
  MonthlyThoughtChange? changedThought;
  int get storyCount => entries.length;
  bool get isEmpty => entries.isEmpty;
  bool get ready => storyCount >= monthlyStoryMinimum;
  MonthlyWord? word(String? selected) {
    for (final item in words) {
      if (item.word == selected) return item;
    }
    return words.isEmpty ? null : words.first;
  }
}

final _tokens = RegExp(r'[가-힣]+|[a-zA-Z]+');
final _links = RegExp(r'https?://\S+|www\.\S+|[\w.+-]+@[\w.-]+\.[a-zA-Z]+', caseSensitive: false);
const _singleWords = {'꿈', '삶', '힘', '빛', '길', '쉼'};
const _wholeWords = {'이야기', '고양이', '어머니', '아버지', '어린이', '호랑이', '어른',
  '종이', '단어', '의미', '용기', '자유', '이유', '기회', '기억', '미래', '과거', '세계',
  '상처', '사과', '친구', '나무', '아이', '마음', '생각', '선택', '행복', '혼자'};
const _stopWords = {'그리고', '그래서', '그런데', '그러나', '하지만', '그렇지만', '왜냐하면',
  '때문', '때문에', '정말', '진짜', '그냥', '너무', '많이', '조금', '약간', '계속', '아주',
  '뭔가', '이거', '그거', '저거', '이것', '그것', '저것', '여기', '거기', '저기', '이번',
  '오늘', '어제', '내일', '이제', '아까', '지금', '그때', '이때', '어떤', '어떻게', '이런',
  '그런', '저런', '이렇게', '그렇게', '저렇게', '나는', '내가', '내게', '나에게', '저는',
  '제가', '우리', '너는', '너가', '네가', '나도', '나를', '나만', '저도', '저를', '자기',
  '자신', '누가', '누군가', '무엇', '모두', '다들', '다른', '같이', '처럼', '정도', '만큼',
  '거야', '거지', '거예요', '것이', '것은', '것을', '것도', '그게', '이게', '더',
  '같아', '같아요', '같았어', '같다', '같은', '같아서', '아니', '아니야', '아닌', '아니라',
  '있다', '있어', '있어요', '있었어', '있었어요', '있었', '있는', '있을', '있어서',
  '없다', '없어', '없어요', '없었어', '없는', '없을', '없어서', '그랬어', '그랬어요',
  '그런가', '그렇다', '그렇네', '했어', '했어요', '했다', '해서', '하고', '하는', '한다',
  '하면', '하니', '하지', '한다면', '되다', '돼서', '됐어', '되었어', '되는', '된다',
  '보고', '보면', '봤어', '보니', '읽고', '읽은', '읽었어', '읽었어요', '읽었다', '읽다',
  '싶어', '싶었어', '싶다', '싶은', '느꼈어', '느꼈어요', '느꼈다', '들었어', '들었어요',
  '생각해', '생각했어', '생각한다', '생각해요', '모르겠어', '모르겠어요', '알겠어',
  '알았어', '맞아', '맞아요', '응응', '오케이', '질문', '대답', '답변', '개굴', '개굴이',
  '선택지', '번째', '하나', '어느', '대해', '대한', '앞으로', '뒤로', 'the', 'and', 'that', 'this', 'with', 'have', 'was', 'were', 'for',
  'but', 'not', 'you', 'are', 'from', 'they', 'would', 'could', 'about', 'just', 'book'};

// Longest endings come first. This is deliberately a small, deterministic
// Korean word normalizer, not a claim to full morphological analysis.
const _endings = ['이었으니까', '이었는데', '이라니까', '으로부터', '이라고는', '이라고도', '이라는',
  '이라고', '이라서', '이니까', '이지만', '이었어', '이었고', '이네요', '이에요',
  '에서는', '으로는', '으로도', '에서도', '에게는', '에게도', '한테는', '한테도',
  '에게서', '까지는', '부터는', '하고는', '이었다', '였는데', '였지만', '였으니',
  '이라도', '이든지', '이랑', '하고', '부터', '까지', '처럼', '보다', '밖에', '마저', '조차', '으로',
  '에서', '에게', '한테', '이라', '이면', '이며', '이고', '이야', '이네', '이다',
  '이든', '예요', '였어', '였고', '였지', '마다', '도', '만', '는', '은', '을', '를', '이', '가', '에', '의', '와', '과', '랑'];
const _nounActions = {'선택', '생각', '행동', '결정', '노력', '기억', '사랑', '상상',
  '존중', '이해', '위로', '공감', '후회', '도전', '변화', '성장', '포기', '기대', '용서'};
const _actionEndings = ['하다', '한다', '하는', '하고', '하면', '하며', '해서', '해도',
  '했어', '했다', '했어요', '했지만', '했는데', '했으니까', '했을', '했듯', '해', '해요', '한', '할', '할까'];
const _feelingForms = <String, String>{
  '행복해': '행복', '행복했어': '행복', '행복하다': '행복', '행복한': '행복',
  '행복하게': '행복', '행복했어요': '행복', '행복해요': '행복', '행복해서': '행복',
  '불안해': '불안', '불안했어': '불안', '불안하다': '불안', '불안한': '불안',
  '외로워': '외로움', '외로웠어': '외로움', '외롭다': '외로움', '외로운': '외로움',
  '슬퍼': '슬픔', '슬펐어': '슬픔', '슬프다': '슬픔', '슬픈': '슬픔',
  '기뻐': '기쁨', '기뻤어': '기쁨', '기쁘다': '기쁨', '기쁜': '기쁨',
  '두려워': '두려움', '두려웠어': '두려움', '두렵다': '두려움', '두려운': '두려움',
  '궁금해': '궁금함', '궁금했어': '궁금함', '궁금한': '궁금함',
  '바라보는': '바라보다', '바라보고': '바라보다', '바라보면': '바라보다',
  '바라봐': '바라보다', '바라봤어': '바라보다', '바라본': '바라보다',
};

String _normalizeWord(String raw) {
  var word = raw.toLowerCase();
  if (_stopWords.contains(word)) return '';
  if (_feelingForms.containsKey(word)) return _feelingForms[word]!;
  if (!_wholeWords.contains(word)) {
    for (final ending in _actionEndings) {
      if (!word.endsWith(ending)) continue;
      final root = word.substring(0, word.length - ending.length);
      if (_nounActions.contains(root)) return root;
    }
    for (final ending in _endings) {
      if (!word.endsWith(ending)) continue;
      final root = word.substring(0, word.length - ending.length);
      if (root.length >= 2 || _singleWords.contains(root)) { word = root; break; }
    }
  }
  if (_stopWords.contains(word) || word.length > 16 ||
      (word.length < 2 && !_singleWords.contains(word))) {
    return '';
  }
  return _feelingForms[word] ?? word;
}

Iterable<String> monthlyWordTokens(String text) sync* {
  // Do not turn a pasted URL or email address into "my words".
  final plain = text.replaceAll(_links, ' ');
  for (final token in _tokens.allMatches(plain)) {
    final word = _normalizeWord(token.group(0)!);
    if (word.isNotEmpty) yield word;
  }
}

/// A real substring around the selected word, with explicit ellipses. No
/// paraphrase, generated sentence, or UTF-16 split emoji is used as evidence.
String monthlyWordExcerpt(String text, {String? keyword, int limit = 112}) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final runes = flat.runes.toList();
  if (runes.length <= limit) return flat;
  var focus = 0;
  if (keyword != null) {
    final links = _links.allMatches(flat).toList();
    for (final match in _tokens.allMatches(flat)) {
      if (links.any((link) => match.start >= link.start && match.start < link.end)) continue;
      if (_normalizeWord(match.group(0)!) != keyword) continue;
      focus = flat.substring(0, match.start).runes.length;
      break;
    }
  }
  final start = math.max(0, math.min(focus - limit ~/ 3, runes.length - limit));
  final end = math.min(runes.length, start + limit);
  return '${start > 0 ? '…' : ''}${String.fromCharCodes(runes.sublist(start, end))}${end < runes.length ? '…' : ''}';
}
