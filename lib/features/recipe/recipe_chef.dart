import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import '../../core/config/ai_config.dart';
import '../library/kakao_book_api.dart';

/// ─────────────────────────────────────────────
/// 🍳 AI 도서 레시피: 재료 정의 + 추천 로직
/// ─────────────────────────────────────────────

class RecipeIngredient {
  final String label, emoji;
  /// 카카오 검색에 쓸 키워드 (같은 뜻의 다른 말로 넓게 찾기)
  final List<String> keywords;
  const RecipeIngredient(this.label, this.emoji, this.keywords);
  String get chip => '$emoji $label';
}

class RecipeShelf {
  final String key, title, hint;
  final int max;
  final List<RecipeIngredient> items;
  const RecipeShelf(this.key, this.title, this.hint, this.max, this.items);
}

/// 🥩 주재료 · 🧂 양념 · 🍯 소스 (🥣 육수 = 최근 읽은 책은 Firestore에서 따로 불러와요)
const recipeShelves = [
  RecipeShelf('main', '🥩 주재료 · 책 종류', '1~2개', 2, [
    RecipeIngredient('소설', '📖', ['소설', '장편소설', '단편소설']),
    RecipeIngredient('에세이', '✍️', ['에세이', '산문']),
    RecipeIngredient('인문·철학', '🤔', ['인문', '철학']),
    RecipeIngredient('심리·자기계발', '🌱', ['심리', '자기계발']),
    RecipeIngredient('사회·역사', '🏛️', ['사회', '역사']),
    RecipeIngredient('과학·기술', '🔬', ['과학', '교양 과학']),
  ]),
  RecipeShelf('spice', '🧂 양념 · 분위기', '1~2개', 2, [
    RecipeIngredient('힐링', '🍃', ['힐링', '따뜻한', '위로']),
    RecipeIngredient('일상', '☕', ['일상', '생활']),
    RecipeIngredient('감성', '🌙', ['감성', '서정']),
    RecipeIngredient('스릴러', '🌶️', ['스릴러', '미스터리', '추리']),
    RecipeIngredient('유머', '😆', ['유쾌한', '유머', '코믹']),
    RecipeIngredient('감동', '🥹', ['감동', '눈물']),
  ]),
  RecipeShelf('sauce', '🍯 소스 · 읽고 싶은 이유', '1~2개', 2, [
    RecipeIngredient('지식 습득', '🧠', ['교양', '입문']),
    RecipeIngredient('재미와 흥미', '🎢', ['흥미진진', '재미있는']),
    RecipeIngredient('마음 치유', '🩹', ['치유', '위로', '마음']),
    RecipeIngredient('자기 성장', '🌳', ['성장', '삶의 태도']),
    RecipeIngredient('시야의 확장', '🔭', ['세계', '다양성']),
    RecipeIngredient('교양 쌓기', '🎓', ['교양', '고전']),
  ]),
];

RecipeIngredient? findIngredient(String key, String label) {
  for (final shelf in recipeShelves) {
    if (shelf.key != key) continue;
    for (final i in shelf.items) {
      if (i.label == label) return i;
    }
  }
  return null;
}

class RecentBook {
  final String title, author;
  const RecentBook(this.title, this.author);
}

/// 사용자가 고른 레시피
class RecipeOrder {
  final List<RecentBook> base; // 🥣 육수
  final List<String> main, spice, sauce; // 🥩 🧂 🍯 (label)
  final String length; // ⏱ 짧게 / 보통 / 길게
  const RecipeOrder({required this.base, required this.main, required this.spice,
    required this.sauce, this.length = '보통'});

  List<String> get allLabels => [...main, ...spice, ...sauce];
  bool get ready => main.isNotEmpty && spice.isNotEmpty && sauce.isNotEmpty;
  int get count => base.length + allLabels.length;

  RecipeOrder copyWith({String? length}) => RecipeOrder(base: base, main: main,
    spice: spice, sauce: sauce, length: length ?? this.length);
}

/// 요리된 책 한 권
class CookedBook {
  final ShelfBook book;
  final bool perfect; // true: 재료와 딱 맞는 책 / false: 재료와 잘 맞는 책
  final String reason; // 왜 이 재료에 맞는지 (개굴이 말투)
  final List<String> matched; // 실제로 맞는 재료 (사용자가 고른 것 중에서만)
  const CookedBook(this.book, this.perfect, this.reason, this.matched);
}

class CookedRecipe {
  final String tip; // 셰프 개굴이 한마디
  final List<CookedBook> books;
  const CookedRecipe(this.tip, this.books);
}

class RecipeChef {
  RecipeChef({KakaoBookApi? api}) : _api = api ?? KakaoBookApi();
  final KakaoBookApi _api;
  void close() => _api.close();

  /// 🥣 최근 읽은 책 (다 읽은 책 우선, 최대 3권)
  static Future<List<RecentBook>> loadRecentBooks(String uid) async {
    final snap = await FirebaseFirestore.instance.collection('readingUsers').doc(uid)
      .collection('books').get();
    int time(Map<String, dynamic> d) {
      final t = d['completedAt'] ?? d['registeredAt'];
      return t is Timestamp ? t.millisecondsSinceEpoch : 0;
    }
    final docs = [...snap.docs]..sort((a, b) {
      final ca = a.data()['status'] == 'completed' ? 1 : 0;
      final cb = b.data()['status'] == 'completed' ? 1 : 0;
      if (ca != cb) return cb - ca;
      return time(b.data()).compareTo(time(a.data()));
    });
    return docs.take(3).map((d) => RecentBook(
      (d.data()['title'] as String? ?? '').trim(),
      (d.data()['author'] as String? ?? '').trim())).where((b) => b.title.isNotEmpty).toList();
  }

  /// 책장에 이미 있는 책 제목 (추천에서 빼기)
  static Future<Set<String>> _shelfTitles(String uid) async {
    final snap = await FirebaseFirestore.instance.collection('readingUsers').doc(uid)
      .collection('books').get();
    return snap.docs.map((d) => _norm(d.data()['title'] as String? ?? '')).toSet();
  }

  static String _norm(String s) => s.replaceAll(RegExp(r'[\s\(\)\[\]·:,.\-]'), '').toLowerCase();

  /// ① 재료 키워드를 섞어서 카카오에서 후보를 넓게 모으고
  /// ② Gemini가 재료에 어긋나지 않는 책만, 서로 다양하게 고르게 하고
  /// ③ 코드에서 한 번 더 검사해요.
  Future<CookedRecipe> cook(String uid, RecipeOrder order, {Set<String> exclude = const {}}) async {
    final skip = {...await _shelfTitles(uid), ...exclude.map(_norm)};

    // ── ① 후보 모으기 ──
    final mains = order.main.map((l) => findIngredient('main', l)).whereType<RecipeIngredient>().toList();
    final spices = order.spice.map((l) => findIngredient('spice', l)).whereType<RecipeIngredient>().toList();
    final sauces = order.sauce.map((l) => findIngredient('sauce', l)).whereType<RecipeIngredient>().toList();
    final queries = <String>{};
    for (final m in mains) {
      for (final sp in spices) {
        queries.add('${sp.keywords.first} ${m.keywords.first}');
        if (sp.keywords.length > 1) queries.add('${sp.keywords[1]} ${m.keywords.first}');
      }
      for (final sa in sauces) {
        queries.add('${sa.keywords.first} ${m.keywords.first}');
      }
      if (m.keywords.length > 1) queries.add('${spices.first.keywords.first} ${m.keywords[1]}');
    }
    final candidates = <String, ShelfBook>{};
    for (final q in queries.take(8)) {
      try {
        final page = await _api.search(q, page: 1).timeout(const Duration(seconds: 8));
        for (final b in page.books) {
          if (b.title.trim().isEmpty || skip.contains(_norm(b.title))) continue;
          candidates.putIfAbsent(_norm(b.title), () => b);
        }
      } catch (_) {
        // 검색어 하나가 실패해도 나머지로 계속 요리해요.
      }
      if (candidates.length >= 60) break;
    }
    if (candidates.isEmpty) {
      throw StateError('재료에 맞는 책을 찾지 못했어. 재료를 조금 바꿔 볼래?');
    }
    final list = candidates.values.take(60).toList();

    // ── ② Gemini에게 고르게 하기 ──
    final model = FirebaseAI.googleAI().generativeModel(
      model: geminiModel,
      systemInstruction: Content.system(_chefRules),
      generationConfig: GenerationConfig(maxOutputTokens: 2000,
        responseMimeType: 'application/json', responseSchema: Schema.object(properties: {
          'tip': Schema.string(),
          'picks': Schema.array(items: Schema.object(properties: {
            'id': Schema.integer(),
            'perfect': Schema.boolean(),
            'category': Schema.string(),
            'matched': Schema.array(items: Schema.string()),
            'reason': Schema.string(),
          })),
        })));
    final request = jsonEncode({
      'recentBooks': order.base.map((b) => {'title': b.title, 'author': b.author}).toList(),
      'mainIngredients(책 종류)': order.main,
      'spice(분위기)': order.spice,
      'sauce(읽고 싶은 이유)': order.sauce,
      'length(선호 분량)': order.length,
      'candidates': [
        for (var i = 0; i < list.length; i++)
          {'id': i, 'title': list[i].title, 'author': list[i].author, 'publisher': list[i].publisher},
      ],
    });
    final response = await model.generateContent([Content.text(request)])
      .timeout(const Duration(seconds: 40));
    final data = jsonDecode(response.text?.trim() ?? '{}') as Map<String, dynamic>;

    // ── ③ 코드로 한 번 더 검사 ──
    final allowed = order.allLabels.toSet();
    final usedAuthors = <String>{};
    final books = <CookedBook>[];
    for (final raw in (data['picks'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final id = raw['id'];
      if (id is! int || id < 0 || id >= list.length) continue;
      final book = list[id];
      // 주재료(책 종류)와 어긋나면 버려요
      final category = (raw['category'] ?? '').toString();
      if (!order.main.contains(category)) continue;
      // 같은 작가는 한 권만 (다양하게)
      final author = _norm(book.author);
      if (author.isNotEmpty && !usedAuthors.add(author)) continue;
      // 맞는 재료는 사용자가 고른 것 중에서만, 주재료는 꼭 포함
      final matched = <String>{category,
        ...((raw['matched'] as List?) ?? const []).map((e) => e.toString()).where(allowed.contains)};
      if (!matched.any(order.spice.contains) && !matched.any(order.sauce.contains)) continue;
      final reason = (raw['reason'] ?? '').toString().trim();
      if (reason.isEmpty) continue;
      books.add(CookedBook(book, raw['perfect'] == true, reason,
        [...order.main.where(matched.contains), ...order.spice.where(matched.contains), ...order.sauce.where(matched.contains)]));
      if (books.length >= 5) break;
    }
    if (books.isEmpty) {
      throw StateError('이번 재료로는 딱 맞는 책을 못 골랐어. 다시 요리해 볼래?');
    }
    // 딱 맞는 책을 위로
    books.sort((a, b) => (b.perfect ? 1 : 0) - (a.perfect ? 1 : 0));
    final tip = (data['tip'] ?? '').toString().trim();
    return CookedRecipe(tip.isEmpty ? '고른 재료로 따뜻하게 요리해 봤어!' : tip, books);
  }
}

const _chefRules = '''
너는 개굴책방의 셰프 개굴이야. 사용자가 고른 '재료'로 책을 골라 주는 요리사야.
입력의 candidates(카카오 검색 결과) 안에서만 책을 골라. 목록에 없는 책은 절대 만들지 마.

[고르는 규칙: 재료에 어긋나지 않게]
- 3~5권을 골라. 확실하지 않은 책은 고르지 마. 적게 골라도 괜찮아.
- category는 그 책의 실제 종류야. 반드시 사용자가 고른 주재료(책 종류) 중 하나와 정확히 같은 글자로 써.
  그 책이 주재료에 해당하는지 확실하지 않으면 고르지 마. (예: 주재료가 '소설'인데 에세이·수험서·실용서·만화·전공서는 제외)
- 수험서, 문제집, 교재, 전공 교과서, 잡지, 어린이 학습지, 같은 책의 다른 판본은 고르지 마.
- matched에는 그 책에 실제로 맞는 재료만 넣어. 사용자가 고른 재료 글자 그대로, 고르지 않은 재료는 넣지 마.
  주재료 1개 + 분위기나 이유 중 적어도 1개는 맞아야 해.
- perfect는 주재료·분위기·이유가 모두 맞을 때만 true야. 맨 위 한 권은 가장 잘 맞는 책으로.

[다양하게]
- 같은 작가 책은 한 권만. 비슷한 내용·같은 시리즈를 겹치지 마.
- 가능하면 출판사·분위기·분량이 서로 조금씩 다르게 골라.
- 사용자가 최근 읽은 책(recentBooks)과 같은 책은 고르지 마. 대신 최근 읽은 책의 결이나 취향은 참고해.
- length가 '짧게'면 비교적 가벼운 분량, '길게'면 읽을거리 많은 책을 우선해.

[reason: 개굴이 말투]
- 편한 반말 1~2문장, 80자 안팎. 왜 이 재료에 맞는지 말해.
- 사용자가 고른 재료 단어를 자연스럽게 넣어. 가능하면 최근 읽은 책과 연결해. (예: "헤일메리처럼 끝까지 희망을 놓지 않는 이야기라, 힐링 재료랑 잘 맞아")
- 확실히 아는 책만 줄거리를 짧게 말하고, 잘 모르면 줄거리를 지어내지 말고 재료와 분위기 위주로만 말해.
- '최고의', '반드시' 같은 과장 표현과 이모지는 쓰지 마.

[tip]
- 셰프 개굴이 한마디, 편한 반말 1문장, 50자 안팎. 고른 재료나 최근 읽은 책을 언급해.

출력은 tip, picks만 있는 JSON이야.
''';
