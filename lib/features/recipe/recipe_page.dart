import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/data/reading_history.dart';
import '../../core/data/user_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
import '../../core/design/app_shapes.dart';
import '../../core/server/server_api.dart';
import '../../core/widgets/loading_progress_scene.dart';
import '../../core/widgets/pick_chip.dart';
import '../conversation/reading_service.dart';
import '../library/shelf_repository.dart';
import '../recommendation/book_recommendation_page.dart';
import '../recommendation/recommendation_api.dart';
import '../recommendation/recommendation_cards.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 15:40 · 박건준
/// 변수: recipeKinds, recipeMoods, recipeReasons, recipeLengths
/// 목적: 레시피 칩(예전 냄비 화면의 주재료·양념·소스·분량 이름을 그대로
///       쓴다). 카카오 검색어는 서버 AI가 책을 고르므로 쓰지 않는다.
/// 근거: 미확인 — 칩 구성(기존 개발팀)
const recipeKinds = ['소설', '에세이', '인문·철학', '심리·자기계발', '사회·역사', '과학·기술']; // 책 종류
const recipeMoods = ['힐링', '일상', '감성', '스릴러', '유머', '감동']; // 분위기
const recipeReasons = [ // 읽고 싶은 이유
  '지식 습득', '재미와 흥미', '마음 치유', '자기 성장', '시야의 확장', '교양 쌓기'];
const recipeLengths = ['짧게', '보통', '길게']; // 분량

/// 작성: 2026-12-01 15:40 · 박건준
/// 클래스: RecipeRecentBook
/// 목적: 레시피의 최근 읽은 책 칩(서재 책 문서 id·제목).
class RecipeRecentBook {
  /// 작성: 2026-12-01 15:40 · 박건준
  /// 함수: RecipeRecentBook
  /// 목적: 칩 값을 만든다.
  /// 인자: id — 서재 책 문서 id
  ///       title — 제목
  const RecipeRecentBook(this.id, this.title);
  final String id, title;
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 15:40 · 박건준
/// 함수: loadRecipeRecentBooks
/// 목적: 서재에서 최근 읽은 책 최대 3권을 읽는다. 다 읽은 책을 먼저, 그 안에서는
///       완독(없으면 등록) 시각이 최근인 순서다.
/// 인자: uid — 사용자 id
/// 반환: 제목이 있는 최근 책
Future<List<RecipeRecentBook>> loadRecipeRecentBooks(String uid) async {
  final snap = await ShelfRepository().books(uid).get();
  int time(Map<String, dynamic> d) {
    final t = d['completedAt'] ?? d['registeredAt'];
    return t is Timestamp ? t.millisecondsSinceEpoch : 0;
  }
  final docs = [...snap.docs]..sort((a, b) {
    final ca = a.data()['status'] == 'completed' ? 1 : 0;
    final cb = b.data()['status'] == 'completed' ? 1 : 0;
    return ca != cb ? cb - ca : time(b.data()).compareTo(time(a.data()));
  });
  return docs.map((d) => RecipeRecentBook(d.id, readingText(d.data()['title'])))
      .where((b) => b.title.isNotEmpty).take(3).toList();
}

/// 작성: 2026-12-14 04:35 · 박건준
/// 함수: loadRecipeName
/// 목적: 결과 "○○님을 위한 추천 리스트"의 이름을 읽는다. 가입 닉네임, 없으면
///       로그인 표시 이름, 둘 다 없거나 읽지 못하면 "독서 친구".
/// 인자: uid — 사용자 id
Future<String> loadRecipeName(String uid) async {
  try {
    // → 로직 이동: UserRepository.user()
    final doc = await UserRepository().user(uid).get().timeout(const Duration(seconds: 15));
    final nickname = readingText(doc.data()?['nickname']);
    if (nickname.isNotEmpty) return nickname;
  } catch (_) {
    // 이름은 꾸밈이라 읽기 실패는 다음 값으로 넘어간다
  }
  try {
    final name = FirebaseAuth.instance.currentUser?.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
  } catch (_) {
    // 로그인 모듈이 없으면(테스트) 기본 이름
  }
  return '독서 친구';
}

/// 작성: 2026-12-01 15:40 · 박건준
/// 함수: openRecipe
/// 목적: AI 도서 레시피 화면을 연다(홈 추천 카드, 첫 책 안내에서 부른다).
/// 인자: context — 화면 이동에 쓸 위치
///       uid — 사용자 id
Future<void> openRecipe(BuildContext context, {required String uid}) =>
  // → 로직 이동: RecipePage()
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RecipePage(uid: uid)));

/// 작성: 2026-12-01 15:40 · 박건준
/// 수정: 2026-12-14 09:30 · 박건준
/// 클래스: RecipePage
/// 목적: 오늘의 메뉴(AI 도서 레시피). 15e부터 취향 저격과 같은 디자인
///       언어(머리 안내 + 작은 셰프 개굴이, 가입과 같은 칩·주 버튼, 막대형
///       로딩)를 쓴다(D16). 세 단계로 바뀐다.
///       1. 고르기: "○○님의 오늘 기분에 맞는 책을 골라 드려요", 최근 읽은 책·
///          책 종류·분위기·읽고 싶은 이유·분량 칩, [책 추천받기]
///       2. 만드는 중: 막대형 로딩 "개굴이가 책을 고르고 있어요"(천천히 90%,
///          결과가 오면 끝까지 채우고 넘김). 안내는 후보 책 찾는 중 → 재료와
///          맞춰 보는 중 → 추천 이유 쓰는 중. 서버 `recommend`(recipe)를
///          기다린다
///       3. 결과: "○○님의 오늘 메뉴로 고른 책이에요"와 고른 재료, 대표 추천
///          카드 한 권, "○○님을 위한 도서 추천 리스트" 3열 표지(15d D15),
///          다른 책 추천받기·재료 다시 고르기
/// 근거: 기획 — 11단계 결정 "AI 도서 레시피: 칩 → 단계 표시 → 결과", 15d D15,
///       15e D16
class RecipePage extends StatefulWidget {
  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-14 04:35 · 박건준
  /// 함수: RecipePage
  /// 목적: 레시피 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       api — 서버 추천 호출기(테스트에서만 넘긴다)
  ///       loadRecent — 최근 읽은 책 읽기(테스트에서만 넘긴다)
  ///       loadName — 결과 리스트 제목의 이름 읽기(테스트에서만 넘긴다)
  ///       shelf — 대표 카드 [책 등록하기]의 서재 저장소(테스트에서만)
  ///       reactions — 추천 반응 저장소(테스트에서만)
  const RecipePage({super.key, required this.uid, this.api, this.loadRecent, this.loadName, this.shelf,
    this.reactions});
  final String uid;
  final RecommendationApi? api;
  final Future<List<RecipeRecentBook>> Function(String uid)? loadRecent;
  final Future<String> Function(String uid)? loadName;
  final ShelfRepository? shelf;
  final RecommendationRepository? reactions;

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 함수: createState
  /// 목적: 칩·단계·결과 상태를 가진 `_RecipePageState`를 만든다.
  @override
  State<RecipePage> createState() => _RecipePageState();
}

/// 작성: 2026-12-01 15:40 · 박건준
/// 클래스: _RecipePhase
/// 목적: 레시피 화면 단계(칩 고르기·만드는 중·결과).
enum _RecipePhase { pick, cooking, result }

/// 작성: 2026-12-01 15:40 · 박건준
/// 클래스: _RecipePageState
/// 목적: 고른 칩, 단계, 진행 표시, 결과, 이번 화면에서 본 책을 관리한다.
class _RecipePageState extends State<RecipePage> {
  /// 서버 추천 호출기
  late final RecommendationApi _api = widget.api ?? RecommendationApi();

  /// 최근 읽은 책 칩. 읽기 전이면 null
  List<RecipeRecentBook>? _recent;

  /// 고른 칩(최근 읽은 책 id·책 종류·분위기·이유)
  final _books = <String>{}, _kinds = <String>{}, _moods = <String>{}, _reasons = <String>{};

  /// 고른 분량
  String _length = '보통';

  /// 화면 단계
  _RecipePhase _phase = _RecipePhase.pick;

  /// 만드는 중 표시 단계(0~2)
  int _step = 0;

  /// 단계 표시를 넘기는 시계
  Timer? _stepTimer;

  /// 결과가 와서 로딩 막대를 끝까지 채우는 중이면 true(다 차면 결과로 넘긴다)
  bool _arrived = false;

  /// 결과. 받기 전이면 null
  RecommendationResult? _result;

  /// 이번 화면에서 본 책 키, 반응해 목록에서 뺀 책 키
  final _seen = <String>{}, _hidden = <String>{};

  /// 실패한 요청 id(다시 시도할 때 같은 id)
  String? _retryId;

  /// 오류 문구
  String? _error;

  /// 결과 리스트 제목의 이름(읽기 전에는 "독서 친구")
  String _name = '독서 친구';

  /// 이번 화면에서 책장에 담은 책 키
  final _added = <String>{};

  /// 대표 카드 [책 등록하기] 진행 중이면 true
  bool _registering = false;

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-14 04:35 · 박건준
  /// 함수: initState
  /// 목적: 최근 읽은 책(실패하면 칩 없이 둔다)과 결과에 쓸 이름을 읽는다.
  @override
  void initState() {
    super.initState();
    (widget.loadRecent ?? loadRecipeRecentBooks)(widget.uid).then((books) {
      if (mounted) setState(() => _recent = books);
    }, onError: (_) { if (mounted) setState(() => _recent = const []); });
    (widget.loadName ?? loadRecipeName)(widget.uid).then((name) {
      if (mounted && name.trim().isNotEmpty) setState(() => _name = name.trim());
    }, onError: (_) {});
  }

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 함수: dispose
  /// 목적: 단계 시계를 멈춘다.
  @override
  void dispose() { _stepTimer?.cancel(); super.dispose(); }

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 함수: _ready
  /// 목적: 책 종류 하나와 분위기·이유 중 하나 이상을 골랐는지 알려 준다.
  bool get _ready => _kinds.isNotEmpty && (_moods.isNotEmpty || _reasons.isNotEmpty);

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-14 09:30 · 박건준
  /// 함수: _cook
  /// 목적: 서버에 레시피 추천을 요청하고, 기다리는 동안 단계 안내를 넘긴다.
  ///       결과가 오면 로딩 막대를 끝까지 채운 뒤(`_showResult`) 결과로 간다.
  /// 인자: fresh — 다른 책 추천받기면 true(이번 화면에서 본 책을 뺀다)
  Future<void> _cook({bool fresh = false}) async {
    final requestId = _retryId ?? ServerApi.newRequestId();
    _retryId = requestId;
    _stepTimer?.cancel();
    setState(() { _phase = _RecipePhase.cooking; _step = 0; _error = null; _arrived = false; });
    _stepTimer = Timer.periodic(const Duration(milliseconds: 1800), (t) {
      if (!mounted || _step >= 2) { t.cancel(); return; }
      setState(() => _step++);
    });
    try {
      // → 로직 이동: RecommendationApi.recipe()(서버 recommend)
      final result = await _api.recipe(recentBookIds: _books.toList(), kinds: _kinds.toList(), moods: _moods.toList(),
        reasons: _reasons.toList(), length: _length, excludeKeys: fresh ? _seen.take(60).toList() : const [],
        requestId: requestId);
      _retryId = null;
      _stepTimer?.cancel();
      if (!mounted) return;
      _seen.addAll(result.books.map((b) => b.bookKey));
      setState(() { _result = result; _arrived = true; });
    } catch (error) {
      _stepTimer?.cancel();
      if (mounted) setState(() { _error = ReadingApi.error(error); _phase = _RecipePhase.pick; });
    }
  }

  /// 작성: 2026-12-14 09:30 · 박건준
  /// 함수: _showResult
  /// 목적: 로딩 막대가 끝까지 차면 결과 화면으로 넘긴다.
  void _showResult() {
    if (!mounted || !_arrived || _phase != _RecipePhase.cooking) return;
    setState(() { _arrived = false; _phase = _RecipePhase.result; });
  }

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-14 04:35 · 박건준
  /// 함수: _open
  /// 목적: 결과 책의 추천 이유 시트를 띄운다. 서재에 담기면 책장 표시를,
  ///       이미 읽었어요·이 책 말고면 목록에서 뺀다.
  /// 인자: item — 추천 책
  Future<void> _open(RecommendedBook item) async {
    final reaction = await showRecommendationBookSheet(context, uid: widget.uid,
      recommendationId: _result?.id ?? '', item: item, initiallyAdded: _added.contains(item.bookKey));
    if (!mounted || reaction == null) return;
    setState(() {
      if (reaction == RecommendationReaction.saved) { _added.add(item.bookKey); } else { _hidden.add(item.bookKey); }
    });
  }

  /// 작성: 2026-12-14 04:35 · 박건준
  /// 함수: _register
  /// 목적: 대표 추천 카드의 [책 등록하기]: 서재에 등록하고 반응 saved를
  ///       남긴다(취향 저격과 같다). 반응 기록 실패는 등록을 막지 않는다.
  /// 인자: item — 대표 추천 책
  Future<void> _register(RecommendedBook item) async {
    final result = _result;
    if (result == null || _registering || _added.contains(item.bookKey)) return;
    setState(() => _registering = true);
    try {
      // → 로직 이동: ShelfRepository.register()
      await (widget.shelf ?? ShelfRepository()).register(widget.uid, item.book);
      try {
        // → 로직 이동: RecommendationRepository.react()
        await (widget.reactions ?? RecommendationRepository()).react(widget.uid, result.id, item,
          RecommendationReaction.saved);
      } catch (_) {
        // 반응 기록은 다음 추천 참고용이라 실패해도 등록은 그대로 둔다
      }
      if (mounted) setState(() => _added.add(item.bookKey));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ReadingApi.error(error))));
      }
    } finally {
      if (mounted) setState(() => _registering = false);
    }
  }

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-15 00:45 · 박건준
  /// 함수: build
  /// 목적: 단계에 맞는 화면을 그린다.
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, elevation: 0,
      centerTitle: true, title: const Text('오늘의 메뉴', style: AppText.appBarTitle),
      leading: IconButton(tooltip: '뒤로', icon: const Icon(Icons.chevron_left),
        onPressed: _phase == _RecipePhase.cooking ? null : () => Navigator.maybePop(context))),
    body: SafeArea(child: switch (_phase) {
      _RecipePhase.pick => _pick(),
      _RecipePhase.cooking => _cooking(),
      _RecipePhase.result => _resultView(),
    }),
  );

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-15 00:45 · 박건준
  /// 함수: _pick
  /// 목적: 고르기 화면(15e D16). 머리 안내와 작은 셰프 개굴이, 회색 안내 한 줄,
  ///       칩 묶음, 아래 [책 추천받기](가입 [다음]과 같은 모양·위치). 고를
  ///       조건이 맞지 않으면 버튼을 흐리게 둔다.
  Widget _pick() => Column(children: [
    Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 7, 20, 20), children: [
      // → 로직 이동: RecommendationHeading()(취향 저격과 같은 머리)
      RecommendationHeading(name: _name, text: '의 오늘 기분에 맞는\n책을 골라 드려요', art: _chef()),
      const Padding(padding: EdgeInsets.only(left: 4, top: 2),
        child: Text('책 종류 하나와 분위기·읽고 싶은 이유 중 하나 이상을 골라 주세요.',
          style: TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF424242)))),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 12),
        child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.dangerText))),
      if (_recent == null) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(color: AppColors.primary)))
      else if (_recent!.isNotEmpty) _section('최근 읽은 책', '최대 3권', [for (final b in _recent!) (b.id, b.title)], _books, 3),
      _section('책 종류', '1~2개', [for (final k in recipeKinds) (k, k)], _kinds, 2),
      _section('분위기', '1~2개', [for (final m in recipeMoods) (m, m)], _moods, 2),
      _section('읽고 싶은 이유', '1~2개', [for (final r in recipeReasons) (r, r)], _reasons, 2),
      _label('분량', '하나'),
      Wrap(spacing: 8, runSpacing: 10, children: [for (final l in recipeLengths) PickChip(
        key: ValueKey('recipe-length-$l'), label: l, selected: _length == l,
        onTap: () => setState(() => _length = l))]),
    ])),
    Padding(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), child: SizedBox(width: double.infinity,
      child: FilledButton(key: const ValueKey('recipe-next'), onPressed: _ready ? () => _cook() : null,
        style: AppShapes.softButton(), child: const Text('책 추천받기')))),
  ]);

  /// 작성: 2026-12-14 09:30 · 박건준
  /// 함수: _chef
  /// 목적: 머리 오른쪽 작은 셰프 개굴이(취향 저격 개굴이와 같은 64×78).
  Widget _chef() => Image.asset('assets/images/recipe_result_chef.png', width: 64, height: 78, fit: BoxFit.contain,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const SizedBox(width: 64, height: 78,
      child: Icon(Icons.restaurant, size: 40, color: AppColors.sage)));

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-15 00:45 · 박건준
  /// 함수: _label
  /// 목적: 칩 묶음 제목(검정 13 semibold, 가입 "성별"·"연령대"와 같은 역할 값,
  ///       15g)과 회색 개수 안내를 그린다. 묶음 사이는 가입 취향 분석 화면처럼
  ///       넉넉히 띄운다.
  /// 인자: title — 제목
  ///       hint — 고르는 개수 안내
  Widget _label(String title, String hint) => Padding(padding: const EdgeInsets.only(top: 26, bottom: 10),
    child: Text.rich(TextSpan(children: [
      TextSpan(text: title, style: const TextStyle(fontWeight: FontWeight.w600)),
      if (hint.isNotEmpty) TextSpan(text: '  $hint', style: const TextStyle(fontSize: 11, color: AppColors.grayLight)),
    ]), style: const TextStyle(fontSize: 13, color: AppColors.black)));

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-14 09:30 · 박건준
  /// 함수: _section
  /// 목적: 칩 묶음 하나(공용 `PickChip`). 최대 개수를 넘으면 가장 먼저 고른
  ///       칩을 뺀다.
  /// 인자: title — 제목
  ///       hint — 개수 안내
  ///       options — (값, 보일 글) 목록
  ///       picked — 고른 값 모음
  ///       max — 최대 개수
  Widget _section(String title, String hint, List<(String, String)> options, Set<String> picked, int max) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label(title, hint),
      Wrap(spacing: 8, runSpacing: 10, children: [for (final (value, label) in options) PickChip(
        key: ValueKey('recipe-chip-$label'), label: label, selected: picked.contains(value),
        onTap: () => setState(() {
          if (picked.remove(value)) return;
          if (picked.length >= max) picked.remove(picked.first);
          picked.add(value);
        }))]),
    ]);

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-14 09:30 · 박건준
  /// 함수: _cooking
  /// 목적: 만드는 중 화면. 개굴이 그림 없는 막대형 로딩(`LoadingProgressScene.
  ///       waiting`)이다. 안내는 단계 시계에 따라 후보 책 찾는 중 → 재료와
  ///       맞춰 보는 중 → 추천 이유 쓰는 중으로 바뀐다.
  Widget _cooking() {
    const steps = ['후보 책 찾는 중', '재료와 맞춰 보는 중', '추천 이유 쓰는 중'];
    final step = steps[_step.clamp(0, steps.length - 1)];
    return Center(child: Padding(padding: const EdgeInsets.only(bottom: 80),
      child: LoadingProgressScene.waiting(key: const ValueKey('recipe-waiting'),
        title: '개굴이가 책을\n고르고 있어요', message: '$step · · ·', semanticsLabel: step,
        done: _arrived, onFinished: _showResult)));
  }

  /// 작성: 2026-12-01 15:40 · 박건준
  /// 수정: 2026-12-15 00:45 · 박건준
  /// 함수: _resultView
  /// 목적: 결과 화면. 머리 "○○님의 오늘 메뉴로 고른 책이에요"(작은 셰프
  ///       개굴이)와 고른 재료(읽기 전용 작은 칩) 아래를 취향 저격과 같은
  ///       구성으로 그린다(15d D15, 15e D16).
  ///       - 대표 추천 카드: 첫 책(표지·제목·저자·이유·#주제·특별판·전에
  ///         추천했던 책·[책 등록하기])
  ///       - "○○님을 위한 도서 추천 리스트": 나머지 책 3열 표지·제목·저자(2권
  ///         이상일 때만)
  ///       - 책이 없으면 빈 안내, 맨 아래 다른 책 추천받기·재료 다시 고르기
  Widget _resultView() {
    final books = (_result?.books ?? const <RecommendedBook>[]).where((b) => !_hidden.contains(b.bookKey)).toList();
    final featured = books.isEmpty ? null : books.first;
    final titles = {for (final b in _recent ?? const <RecipeRecentBook>[]) b.id: b.title};
    final ingredients = [for (final id in _books) ?titles[id], ..._kinds, ..._moods, ..._reasons, _length];
    return ListView(padding: const EdgeInsets.fromLTRB(20, 7, 20, 24), children: [
      // → 로직 이동: RecommendationHeading()(고르기 화면과 같은 머리)
      RecommendationHeading(name: _name, text: '의 오늘 메뉴로\n고른 책이에요', art: _chef()),
      // 고른 재료(읽기 전용, 고르지 않은 칩 모양)
      Wrap(key: const ValueKey('recipe-ingredients'), spacing: 6, runSpacing: 6,
        children: [for (final c in ingredients) PickChip(label: c, small: true)]),
      const SizedBox(height: 16),
      if (featured == null) Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text(
        _result?.note ?? '이번 재료로는 딱 맞는 책을 찾지 못했어요. 다른 책을 추천받아 볼까요?', textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, height: 1.6, color: AppColors.inkDeep)))
      else ...[
        // → 로직 이동: RecommendationFeaturedCard()(취향 저격과 같은 대표 카드)
        RecommendationFeaturedCard(key: const ValueKey('recipe-featured'), item: featured,
          registered: _added.contains(featured.bookKey), registering: _registering,
          onOpen: () => _open(featured), onRegister: () => _register(featured)),
        if (books.length > 1) ...[
          const SizedBox(height: 30),
          Text.rich(key: const ValueKey('recipe-list-title'), TextSpan(children: [
            TextSpan(text: '$_name님', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
            const TextSpan(text: '을 위한 도서 추천 리스트'),
          ]), style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 16),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
            // → 로직 이동: RecommendationGrid()(취향 저격과 같은 3열 표지)
            child: RecommendationGrid(items: books.skip(1).toList(), onOpen: _open,
              registered: (item) => _added.contains(item.bookKey))),
        ],
      ],
      const SizedBox(height: 18),
      // 취향 저격과 같은 테두리 버튼, 그 아래 글자 버튼
      Center(child: OutlinedButton.icon(key: const ValueKey('recipe-more'), onPressed: () => _cook(fresh: true),
        icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('다른 책 추천받기'))),
      Center(child: TextButton(key: const ValueKey('recipe-again'),
        onPressed: () => setState(() { _phase = _RecipePhase.pick; _result = null; }),
        child: const Text('재료 다시 고르기'))),
      const SizedBox(height: 8),
      const Center(child: Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 9, color: AppColors.grayLight))),
    ]);
  }
}
