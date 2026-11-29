import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import '../../core/config/ai_config.dart';
import '../library/kakao_book_api.dart';


/// 작성: 기존 개발팀
/// 클래스: RecipeIngredient
/// 목적: AI 도서 레시피의 재료 하나(이름·그림 글자·카카오 검색어).
class RecipeIngredient {
  final String label, emoji;

  /// 카카오 검색에 쓸 검색어(같은 뜻의 다른 말로 넓게 찾는다)
  final List<String> keywords;

  /// 작성: 기존 개발팀
  /// 함수: RecipeIngredient
  /// 목적: 재료를 만든다.
  /// 인자: label — 재료 이름
  ///       emoji — 이름 앞 그림 글자
  ///       keywords — 카카오 검색어
  const RecipeIngredient(this.label, this.emoji, this.keywords);

  /// 작성: 기존 개발팀
  /// 함수: chip
  /// 목적: 칩에 보일 글("그림 글자 이름").
  String get chip => '$emoji $label';
}

/// 작성: 기존 개발팀
/// 클래스: RecipeShelf
/// 목적: 재료 선반 하나(주재료·양념·소스).
class RecipeShelf {
  final String key, title, hint;
  final int max;
  final List<RecipeIngredient> items;

  /// 작성: 기존 개발팀
  /// 함수: RecipeShelf
  /// 목적: 선반을 만든다.
  /// 인자: key — 선반 열쇠(`main`, `spice`, `sauce`)
  ///       title — 선반 이름
  ///       hint — 고르는 개수 안내
  ///       max — 최대 고를 수
  ///       items — 재료
  const RecipeShelf(this.key, this.title, this.hint, this.max, this.items);
}

/// 작성: 기존 개발팀
/// 변수: recipeShelves
/// 목적: 재료 선반 세 개. 🥩 주재료(책 종류) · 🧂 양념(분위기) · 🍯 소스(읽고
///       싶은 이유), 각 1~2개. 🥣 육수(최근 읽은 책)는 Firestore에서 따로
///       읽는다.
/// 근거: 미확인 — 재료 구성과 검색어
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

/// 작성: 기존 개발팀
/// 함수: findIngredient
/// 목적: 선반 열쇠와 이름으로 재료를 찾는다.
/// 인자: key — 선반 열쇠
///       label — 재료 이름
/// 반환: 재료. 없으면 null
RecipeIngredient? findIngredient(String key, String label) {
  for (final shelf in recipeShelves) {
    if (shelf.key != key) continue;
    for (final i in shelf.items) {
      if (i.label == label) return i;
    }
  }
  return null;
}

/// 작성: 기존 개발팀
/// 클래스: RecentBook
/// 목적: 레시피 육수로 쓰는 최근 읽은 책(제목·저자).
class RecentBook {
  final String title, author;

  /// 작성: 기존 개발팀
  /// 함수: RecentBook
  /// 목적: 최근 책 값을 만든다.
  /// 인자: title — 제목
  ///       author — 저자
  const RecentBook(this.title, this.author);
}

/// 작성: 기존 개발팀
/// 클래스: RecipeOrder
/// 목적: 사용자가 고른 레시피(육수·주재료·양념·소스·분량).
class RecipeOrder {
  final List<RecentBook> base; // 🥣 육수
  final List<String> main, spice, sauce; // 🥩 🧂 🍯(재료 이름)
  final String length; // ⏱ 짧게 / 보통 / 길게

  /// 작성: 기존 개발팀
  /// 함수: RecipeOrder
  /// 목적: 레시피를 만든다.
  /// 인자: base — 육수(최근 읽은 책)
  ///       main — 주재료 이름
  ///       spice — 양념 이름
  ///       sauce — 소스 이름
  ///       length — 선호 분량(기본 보통)
  const RecipeOrder({required this.base, required this.main, required this.spice,
    required this.sauce, this.length = '보통'});

  /// 작성: 기존 개발팀
  /// 함수: allLabels
  /// 목적: 고른 재료 이름 전부(주재료·양념·소스).
  List<String> get allLabels => [...main, ...spice, ...sauce];

  /// 작성: 기존 개발팀
  /// 함수: ready
  /// 목적: 주재료·양념·소스를 하나씩은 골랐는지 알려 준다.
  bool get ready => main.isNotEmpty && spice.isNotEmpty && sauce.isNotEmpty;

  /// 작성: 기존 개발팀
  /// 함수: count
  /// 목적: 냄비에 넣은 재료 수(육수 포함).
  int get count => base.length + allLabels.length;

  /// 작성: 기존 개발팀
  /// 함수: copyWith
  /// 목적: 분량만 바꾼 새 레시피를 만든다.
  /// 인자: length — 새 분량. null이면 그대로
  RecipeOrder copyWith({String? length}) => RecipeOrder(base: base, main: main,
    spice: spice, sauce: sauce, length: length ?? this.length);
}

/// 작성: 기존 개발팀
/// 클래스: CookedBook
/// 목적: 요리된(추천된) 책 한 권.
class CookedBook {
  final ShelfBook book;
  final bool perfect; // true: 재료와 딱 맞는 책, false: 재료와 잘 맞는 책
  final String reason; // 이 재료에 맞는 이유(개굴이 말투)
  final List<String> matched; // 실제로 맞는 재료(사용자가 고른 것 중에서만)

  /// 작성: 기존 개발팀
  /// 함수: CookedBook
  /// 목적: 요리된 책 값을 만든다.
  /// 인자: book — 책
  ///       perfect — 재료와 딱 맞으면 true
  ///       reason — 추천 이유
  ///       matched — 맞는 재료 이름
  const CookedBook(this.book, this.perfect, this.reason, this.matched);
}

/// 작성: 기존 개발팀
/// 클래스: CookedRecipe
/// 목적: 요리 결과(셰프 개굴이 한마디와 책).
class CookedRecipe {
  final String tip; // 셰프 개굴이 한마디
  final List<CookedBook> books;

  /// 작성: 기존 개발팀
  /// 함수: CookedRecipe
  /// 목적: 요리 결과 값을 만든다.
  /// 인자: tip — 셰프 한마디
  ///       books — 요리된 책(딱 맞는 책이 앞)
  const CookedRecipe(this.tip, this.books);
}

/// 작성: 기존 개발팀
/// 클래스: RecipeChef
/// 목적: AI 도서 레시피 요리사. 재료로 카카오 후보를 모으고 Gemini가 고르게 한
///       뒤 코드로 다시 검사한다.
/// 근거: 기획 — 최종기획서 3장 "AI 도서 레시피: 카카오 후보 60권 → AI 선택 →
///       냄비 UI 유지, AI 선추천 → 카카오 실존 확인". 11단계 추천 개편에서
///       바뀐다
class RecipeChef {
  /// 작성: 기존 개발팀
  /// 함수: RecipeChef
  /// 목적: 요리사를 만든다.
  /// 인자: api — 카카오 검색 클라이언트. 테스트에서만 넘긴다
  RecipeChef({KakaoBookApi? api}) : _api = api ?? KakaoBookApi();
  final KakaoBookApi _api;

  /// 작성: 기존 개발팀
  /// 함수: close
  /// 목적: 카카오 검색 연결을 닫는다.
  void close() => _api.close();

  /// 작성: 기존 개발팀
  /// 함수: loadRecentBooks
  /// 목적: `readingUsers/{uid}/books`에서 최근 읽은 책 최대 3권을 읽는다. 다 읽은
  ///       책을 먼저, 그 안에서는 완독(없으면 등록) 시각이 최근인 순서다.
  /// 인자: uid — 사용자 id
  /// 반환: 제목이 있는 최근 책 목록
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

  /// 작성: 기존 개발팀
  /// 함수: _shelfTitles
  /// 목적: 서재에 이미 있는 책 제목 열쇠를 읽는다(추천에서 뺀다).
  /// 인자: uid — 사용자 id
  /// 반환: 제목 열쇠 모음
  static Future<Set<String>> _shelfTitles(String uid) async {
    final snap = await FirebaseFirestore.instance.collection('readingUsers').doc(uid)
      .collection('books').get();
    return snap.docs.map((d) => _norm(d.data()['title'] as String? ?? '')).toSet();
  }

  /// 작성: 기존 개발팀
  /// 함수: _norm
  /// 목적: 제목·저자 비교용 열쇠(공백·괄호·문장부호 제거, 소문자).
  /// 인자: s — 제목 또는 저자
  static String _norm(String s) => s.replaceAll(RegExp(r'[\s\(\)\[\]·:,.\-]'), '').toLowerCase();

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 16:14 · 박건준
  /// 함수: cook
  /// 목적: 레시피로 책을 요리한다.
  ///       1. 주재료×양념, 주재료×소스 검색어를 섞어 카카오에서 후보를 넓게
  ///          모은다(검색어 최대 8개, 후보 최대 60권, 서재 책·제외 책은 뺀다)
  ///       2. Gemini가 재료에 어긋나지 않는 책을 서로 다양하게 고르게 한다
  ///       3. 코드로 다시 검사한다: 주재료와 같은 분야만, 같은 작가는 한 권,
  ///          맞는 재료는 사용자가 고른 것 중에서만, 양념이나 소스가 하나는
  ///          맞아야 하고, 이유가 있어야 한다. 최대 5권, 딱 맞는 책을 앞에
  /// 인자: uid — 사용자 id
  ///       order — 레시피
  ///       exclude — 이미 보여 준 책 제목(다시 요리할 때 뺀다)
  /// 반환: 요리 결과. 후보나 고른 책이 없으면 `StateError`
  /// 근거: 미확인 — 검색어 8개, 후보 60권, 최대 5권
  Future<CookedRecipe> cook(String uid, RecipeOrder order, {Set<String> exclude = const {}}) async {
    final skip = {...await _shelfTitles(uid), ...exclude.map(_norm)};

    // 1. 후보 모으기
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
        // → 외부 API: 카카오 책 검색
        final page = await _api.search(q, page: 1).timeout(const Duration(seconds: 8));
        for (final b in page.books) {
          if (b.title.trim().isEmpty || skip.contains(_norm(b.title))) continue;
          candidates.putIfAbsent(_norm(b.title), () => b);
        }
      } catch (_) {
      // 검색어 하나가 실패해도 나머지로 계속 요리한다
      }
      if (candidates.length >= 60) break;
    }
    if (candidates.isEmpty) {
      throw StateError('재료에 맞는 책을 찾지 못했어. 재료를 조금 바꿔 볼래?');
    }
    final list = candidates.values.take(60).toList();

    // 2. Gemini에게 고르게 하기
    final model = FirebaseAI.googleAI().generativeModel(
      model: AiModels.recipe,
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
    // → 외부 API: Gemini
    final response = await model.generateContent([Content.text(request)])
      .timeout(const Duration(seconds: 40));
    final data = jsonDecode(response.text?.trim() ?? '{}') as Map<String, dynamic>;

    // 3. 코드로 한 번 더 검사
    final allowed = order.allLabels.toSet();
    final usedAuthors = <String>{};
    final books = <CookedBook>[];
    for (final raw in (data['picks'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final id = raw['id'];
      if (id is! int || id < 0 || id >= list.length) continue;
      final book = list[id];
      // 주재료(책 종류)와 어긋나면 버린다
      final category = (raw['category'] ?? '').toString();
      if (!order.main.contains(category)) continue;
      // 같은 작가는 한 권만(다양하게)
      final author = _norm(book.author);
      if (author.isNotEmpty && !usedAuthors.add(author)) continue;
      // 맞는 재료는 사용자가 고른 것 중에서만 담고, 주재료는 꼭 넣는다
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

/// 작성: 기존 개발팀
/// 변수: _chefRules
/// 목적: 셰프 개굴이 시스템 프롬프트.
///       - 카카오 후보(candidates) 안에서만 3~5권. 확실하지 않으면 고르지 않기
///       - category는 사용자가 고른 주재료 글자 그대로. 수험서·문제집·교재·
///         잡지·다른 판본 제외
///       - matched는 실제로 맞는 재료만, 주재료 + 분위기·이유 하나 이상
///       - 같은 작가 한 권, 비슷한 내용·시리즈 겹치지 않기, 최근 읽은 책 제외
///       - 분량(짧게·길게) 반영
///       - reason은 반말 1~2문장(80자 안팎), 모르는 줄거리 지어내지 않기, 과장·
///         이모지 금지. tip은 반말 1문장(50자 안팎)
///       - 출력은 tip·picks JSON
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
