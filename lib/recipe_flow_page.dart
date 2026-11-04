import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'book_cover.dart';
import 'reading_service.dart';
import 'shelf_repository.dart';
import 'recipe_choices.dart';
import 'recipe_context.dart';
import 'recipe_recommendation_service.dart';
import 'recipe_shelf_batch.dart';
import 'recipe_shelf_completion.dart';
import 'library_navigation.dart';

const _paper = Color(0xFFF8F5ED);
const _green = Color(0xFF566B3F);
const _ink = Color(0xFF493D2D);
const _muted = Color(0xFF8F7E66);
const _line = Color(0xFFE4DAC8);
enum _RecipePage { introduction, ingredients, cooking, results, finished }

/// Capture the shell before opening the root route. The completion page itself
/// is outside that inherited scope; its result selects the real shell tab.
Future<void> openRecipeQuestionnaire(BuildContext context, {required String uid}) async {
  if (FirebaseAuth.instance.currentUser?.uid != uid) return;
  final navigation = LibraryNavigationScope.maybeOf(context);
  final destination = await Navigator.of(context, rootNavigator: true).push<LibraryDestination>(
    MaterialPageRoute<LibraryDestination>(builder: (_) => RecipeQuestionnairePage(uid: uid)));
  if (!context.mounted || destination == null || FirebaseAuth.instance.currentUser?.uid != uid) return;
  navigation?.open(destination);
}

class RecipeQuestionnairePage extends StatefulWidget {
  const RecipeQuestionnairePage({super.key, required this.uid, this.returnHomeAfterRegister = false});
  final String uid;
  // Kept for older callers. Registration now always presents the completion page.
  final bool returnHomeAfterRegister;
  @override State<RecipeQuestionnairePage> createState() => _RecipeQuestionnairePageState();
}

class _RecipeQuestionnairePageState extends State<RecipeQuestionnairePage> {
  final _service = RecipeRecommendationService();
  final _scroll = ScrollController();
  final _selected = <String, Set<String>>{
    for (final category in recipeCategories) category.id: <String>{},
  };
  final _bookIds = <String>{};
  final _chosenBooks = <String>{};
  final _shelfBatch = RecipeShelfBatch();
  _RecipePage _page = _RecipePage.introduction;
  RecipeCookingStage _stage = RecipeCookingStage.candidates;
  RecipeContext _context = const RecipeContext();
  RecipeResult? _result;
  List<String> _cookedIngredients = [];
  bool _loadingContext = false, _prefilled = false, _booksPrefilled = false, _leaving = false;
  String? _saving, _error;
  bool get _locked => _page == _RecipePage.cooking || _saving != null;
  RecipeAnswers get _answers => RecipeAnswers(_selected);
  int get _ingredientCount => _context.selectedRecentBooks(_bookIds).length +
    _selected.values.fold<int>(0, (total, values) => total + values.length);

  @override void initState() { super.initState(); _loadContext(); }
  @override void dispose() { _service.close(); _scroll.dispose(); super.dispose(); }
  void _top() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
  });
  void _go(_RecipePage page) {
    if (!mounted) return;
    setState(() { _page = page; _error = null; });
    _top();
  }
  void _back() {
    if (_locked) return;
    switch (_page) {
      case _RecipePage.introduction: Navigator.pop(context); break;
      case _RecipePage.ingredients: _go(_RecipePage.introduction); break;
      case _RecipePage.results: _chooseAgain(); break;
      case _RecipePage.finished: Navigator.pop(context); break;
      case _RecipePage.cooking: break;
    }
  }
  void _chooseAgain() {
    if (_locked || _leaving) return;
    _go(_RecipePage.ingredients);
    // Refresh completions while preserving the user's category choices.
    _loadContext();
  }
  Future<void> _loadContext() async {
    if (_loadingContext) return;
    setState(() => _loadingContext = true);
    try {
      final data = await RecipeContextStore.load(widget.uid);
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
      setState(() {
        _context = data;
        if (!_prefilled) {
          final choices = data.initialChoices;
          for (final category in recipeCategories) _selected[category.id] = {...choices[category.id]!};
          _prefilled = true;
        }
        if (data.booksLoaded) {
          final available = data.recentBooks.map((book) => book.documentId).toSet();
          if (!_booksPrefilled) {
            _bookIds.addAll(available);
            _booksPrefilled = true;
          } else {
            _bookIds.retainAll(available);
          }
        }
      });
    } catch (e) { if (mounted) setState(() => _error = ReadingApi.error(e)); }
    finally { if (mounted) setState(() => _loadingContext = false); }
  }
  void _toggle(RecipeCategory category, RecipeOption option) {
    if (_locked || _loadingContext) return;
    final values = _selected[category.id]!;
    if (!values.contains(option.id) && values.length >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('각 항목에서 최대 2개까지 골라 줘.')));
      return;
    }
    setState(() {
      values.contains(option.id) ? values.remove(option.id) : values.add(option.id);
      _error = null;
    });
  }
  void _toggleBook(String documentId) {
    if (_locked || _loadingContext) return;
    setState(() {
      _bookIds.contains(documentId) ? _bookIds.remove(documentId) : _bookIds.add(documentId);
      _error = null;
    });
  }
  Future<void> _cook() async {
    if (_locked || _loadingContext) return;
    final answers = _answers;
    if (!answers.complete) {
      setState(() => _error = '책 카테고리·분위기·읽고 싶은 이유를 각각 1~2개씩 골라 줘.');
      return;
    }
    final selectedBookIds = Set<String>.from(_bookIds);
    final ingredients = [
      ..._context.selectedRecentBooks(selectedBookIds).map((book) => book.title),
      ...answers.ingredientLabels,
    ];
    setState(() {
      _page = _RecipePage.cooking; _stage = RecipeCookingStage.candidates;
      _error = null; _result = null;
    });
    _top();
    try {
      final result = await _service.recommend(widget.uid, answers,
        context: _context, referenceBookIds: selectedBookIds,
        onProgress: (stage) { if (mounted) setState(() => _stage = stage); });
      if (!mounted) return;
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('다시 로그인한 후 열어 주세요.');
      setState(() {
        _result = result; _cookedIngredients = ingredients;
        _chosenBooks.clear(); _shelfBatch.reset();
        _page = _RecipePage.results;
      });
      _top();
    } catch (e) {
      if (mounted) setState(() {
        _page = _RecipePage.ingredients;
        _error = e is FormatException ? e.message.toString() : ReadingApi.error(e);
      });
      _top();
    }
  }
  List<RecipeSuggestion> get _booksToSave => (_result?.books ?? const <RecipeSuggestion>[])
    .where((item) => _chosenBooks.contains(item.book.documentId) &&
      !_shelfBatch.contains(item.book.documentId)).toList();

  void _toggleRecommendation(RecipeSuggestion item) {
    final id = item.book.documentId;
    if (_locked || _shelfBatch.contains(id)) return;
    setState(() {
      _chosenBooks.contains(id) ? _chosenBooks.remove(id) : _chosenBooks.add(id);
      _error = null;
    });
  }

  Future<void> _saveSelected() async {
    if (_locked) return;
    final selected = _booksToSave;
    if (selected.isEmpty) return;
    setState(() { _saving = selected.first.book.documentId; _error = null; });
    try {
      final repository = ShelfRepository();
      final result = await _shelfBatch.save(selected.map((item) => RecipeShelfBook(
        book: item.book, ingredients: item.matchedIngredients)),
        register: (book) => repository.register(widget.uid, book),
        isCurrent: () => mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid,
        onSaving: (id) { if (mounted) setState(() => _saving = id); });
      if (!mounted) return;
      setState(() {
        _chosenBooks.removeWhere(_shelfBatch.contains);
        if (result.cancelled) {
          _error = '로그인 계정이 바뀌었어. 홈에서 다시 열어 줘.';
        } else if (result.failures.isNotEmpty) {
          final count = _shelfBatch.addedCount;
          _error = '${count > 0 ? "$count권은 책장에 담았어. " : ""}'
            '${result.failures.length}권은 아직 담지 못했어. 다시 담기를 눌러 줘.\n'
            '${ReadingApi.error(result.failures.values.first)}';
        } else if (_shelfBatch.books.isNotEmpty) {
          _page = _RecipePage.finished;
        }
      });
      _top();
    } catch (e) {
      if (mounted) setState(() => _error = ReadingApi.error(e));
    } finally { if (mounted) setState(() => _saving = null); }
  }

  void _finishTo(LibraryDestination destination) {
    if (_locked || _leaving) return;
    setState(() => _leaving = true);
    Navigator.of(context).pop(FirebaseAuth.instance.currentUser?.uid == widget.uid ? destination : null);
  }

  Widget _chef(double size) => Image.asset('assets/images/recipe_result_chef.png',
    width: size, height: size, fit: BoxFit.contain, excludeFromSemantics: true);
  Widget _pill(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: const Color(0xFFECE8DE),
      borderRadius: BorderRadius.circular(20)),
    child: Text(text,
      style: const TextStyle(fontSize: 11, color: _ink, height: 1.3)));
  ButtonStyle get _primaryStyle => FilledButton.styleFrom(
    backgroundColor: _green, foregroundColor: Colors.white,
    disabledBackgroundColor: const Color(0xFFD8DDCE),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    minimumSize: const Size(0, 50), shape: const StadiumBorder());
  Widget _primary(String label, VoidCallback? onPressed) => SizedBox(width: double.infinity,
    child: FilledButton(onPressed: onPressed, style: _primaryStyle,
      child: Text(label, textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))));

  String get _prefillMessage => _context.hasPersonalIngredients
      ? '가입할 때 골라 준 취향을 재료에 담아 뒀어. 바꾸고 싶은 것만 골라 줘!'
      : '가볍게 시작할 재료를 담아 뒀어. 지금 끌리는 쪽으로 바꿔 봐!';

  Widget _intro() => Column(children: [
    _chef(178), const SizedBox(height: 10),
    Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: const Color(0xFFFFFEF9), borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7DCA9))),
      child: const Text('AI 도서 레시피', style: TextStyle(fontSize: 11, color: _ink))),
    const SizedBox(height: 16),
    const Text('재료를 골라 주면\n딱 맞는 책을 요리해 줄게', textAlign: TextAlign.center,
      style: TextStyle(fontSize: 23, height: 1.5, color: _ink)),
    const SizedBox(height: 24),
    Container(padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(23),
        border: Border.all(color: _line)),
      child: Column(children: [
        _introStep(1, '재료 고르기', '책 카테고리 · 분위기 · 최근 읽은 책 3권'),
        const SizedBox(height: 17),
        _introStep(2, '개굴이가 요리하기', '재료에 맞는 책을 찾아 맞는 점과 아쉬운 점을 살펴봐'),
        const SizedBox(height: 17),
        _introStep(3, '책 3권 완성', '딱 맞는 책 · 잘 맞는 책 · 의외의 한 권'),
      ])),
    const SizedBox(height: 12),
    Container(padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFEEF2E7), borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.star_rounded, size: 17, color: Color(0xFFBBAA58)), const SizedBox(width: 8),
        Expanded(child: Text(_loadingContext ? '최근 읽은 책과 취향을 살펴보고 있어…' : _prefillMessage,
          style: const TextStyle(fontSize: 12, height: 1.5, color: _green))),
      ])),
  ]);
  Widget _introStep(int number, String title, String subtitle) => Row(children: [
    CircleAvatar(radius: 16, backgroundColor: number == 3 ? const Color(0xFFF5EFCF) : const Color(0xFFEEF2E7),
      child: Text('$number', style: const TextStyle(fontSize: 13, color: _green, fontWeight: FontWeight.w700))),
    const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 14, color: _ink, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4), Text(subtitle, style: const TextStyle(fontSize: 11, height: 1.5, color: _muted)),
    ])),
  ]);

  Widget _ingredients() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('AI 도서 레시피', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: _ink)),
      const SizedBox(height: 8),
      const Text('재료는 내가 미리 채워 뒀어.\n바꾸고 싶은 것만 골라 줘!',
        style: TextStyle(fontSize: 12, height: 1.5, color: _ink)),
    ])), const SizedBox(width: 10), _chef(94)]),
    const SizedBox(height: 20),
    _sectionLabel('최근 읽은 책', '최근 3권'),
    const SizedBox(height: 5),
    const Text('다 읽은 순서야. 추천에 참고할 책을 눌러 골라 줘.',
      style: TextStyle(fontSize: 11, height: 1.5, color: _muted)),
    const SizedBox(height: 8),
    if (_loadingContext) const LinearProgressIndicator(minHeight: 2, color: _green)
    else if (_context.recentBooks.isNotEmpty)
      Wrap(spacing: 7, runSpacing: 8, children: [for (final book in _context.recentBooks)
        _choice(book.title, _bookIds.contains(book.documentId),
          _locked ? null : () => _toggleBook(book.documentId))])
    else Text(!_context.booksLoaded
      ? '책 목록을 확인하지 못했어. 아래에서 다시 불러와 줘.'
      : '완독 날짜가 기록된 책이 아직 없어. 아래 취향만으로도 골라 줄게.',
      style: const TextStyle(fontSize: 12, height: 1.6, color: _muted)),
    for (final category in recipeCategories) ...[
      const SizedBox(height: 22),
      _sectionLabel(category.id == 'genre' ? '책 카테고리' : category.id == 'tone' ? '분위기' : '읽고 싶은 이유',
        '1~2개 · ${_selected[category.id]!.length}개 선택'),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final option in category.options)
        _choice(option.label, _selected[category.id]!.contains(option.id),
          _loadingContext || _locked ? null : () => _toggle(category, option))]),
    ],
    if (_context.notices.isNotEmpty) ...[
      const SizedBox(height: 18),
      for (final notice in _context.notices) Padding(padding: const EdgeInsets.only(bottom: 5),
        child: Text(notice, style: const TextStyle(fontSize: 11, height: 1.5, color: _muted))),
      TextButton(onPressed: _loadingContext ? null : _loadContext,
        child: const Text('재료 다시 불러오기', style: TextStyle(color: _green))),
    ],
  ]);
  Widget _sectionLabel(String title, String hint) => Row(children: [
    Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink))),
    const SizedBox(width: 8), Text(hint, style: const TextStyle(fontSize: 10, color: _muted)),
  ]);
  Widget _choice(String label, bool selected, VoidCallback? tap) => FilterChip(
    selected: selected, showCheckmark: true, checkmarkColor: _green,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    onSelected: tap == null ? null : (_) => tap(),
    label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12, height: 1.3, color: _ink,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
    selectedColor: const Color(0xFFE2EAD4), backgroundColor: const Color(0xFFFFFEFA),
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
    side: BorderSide(color: selected ? const Color(0xFF85946C) : _line),
    shape: const StadiumBorder(),
  );

  Widget _cooking() => Column(children: [
    const SizedBox(height: 60), _chef(170), const SizedBox(height: 20),
    const Text('레시피 만드는 중이야', textAlign: TextAlign.center,
      style: TextStyle(fontSize: 22, color: _ink, height: 1.5)),
    const SizedBox(height: 24),
    Semantics(liveRegion: true, child: Container(padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _line)),
      child: Column(children: [
        _cookingStep(RecipeCookingStage.candidates, '후보 책 찾는 중', '도서 검색으로 실제 있는 책 확인'),
        const SizedBox(height: 16),
        _cookingStep(RecipeCookingStage.matching, '재료와 맞춰 보는 중', '고른 재료와 책 소개를 함께 살펴보기'),
        const SizedBox(height: 16),
        _cookingStep(RecipeCookingStage.checking, '추천 이유 쓰는 중', '확인한 책과 추천 이유 마무리'),
      ]))),
  ]);
  Widget _cookingStep(RecipeCookingStage step, String title, String subtitle) {
    final complete = step.index < _stage.index;
    final current = step == _stage;
    return Row(children: [
      SizedBox(width: 18, height: 18, child: complete
        ? const Icon(Icons.check_circle, size: 18, color: _green)
        : current ? const CircularProgressIndicator(strokeWidth: 2, color: _green)
        : const Icon(Icons.radio_button_unchecked, size: 18, color: _line)),
      const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
          color: complete || current ? _ink : _muted)),
        const SizedBox(height: 3), Text(subtitle, style: const TextStyle(fontSize: 10, height: 1.4, color: _muted)),
      ])),
    ]);
  }

  Widget _results() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      _chef(52), const SizedBox(width: 10),
      Expanded(child: Container(padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFF39352D), borderRadius: BorderRadius.circular(18)),
        child: Text(_result!.message, style: const TextStyle(fontSize: 12, height: 1.6, color: Colors.white)))),
    ]),
    const SizedBox(height: 12),
    Wrap(spacing: 5, runSpacing: 6, children: [for (final ingredient in _cookedIngredients)
      _pill(ingredient)]),
    if (_result!.warning != null) Padding(padding: const EdgeInsets.only(top: 12),
      child: Text(_result!.warning!, style: const TextStyle(fontSize: 12, height: 1.5, color: _muted))),
    const Padding(padding: EdgeInsets.only(top: 16),
      child: Text('읽고 싶은 책을 골라 줘. 여러 권을 함께 담아도 돼!',
        style: TextStyle(fontSize: 12, height: 1.5, color: _green))),
    for (var i = 0; i < _result!.books.length; i++) _bookCard(_result!.books[i], i),
    const SizedBox(height: 16),
    const Text('도서 정보: Daum 검색 · Kakao\n추천 이유는 책 소개와 고른 재료를 바탕으로 AI가 작성했어요.',
      style: TextStyle(fontSize: 10, height: 1.5, color: _muted)),
  ]);
  Widget _bookCard(RecipeSuggestion item, int index) {
    final saved = _shelfBatch.contains(item.book.documentId);
    final selected = _chosenBooks.contains(item.book.documentId);
    final labels = ['재료와 딱 맞는 책', '재료와 잘 맞는 책', '의외의 한 권'];
    return Container(margin: const EdgeInsets.only(top: 16), padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: const Color(0xFFFFFEFA), borderRadius: BorderRadius.circular(20),
        border: Border.all(color: index == 0 ? _green : index == 2 ? const Color(0xFFDACE9B) : _line,
          width: index == 0 ? 1.5 : 1)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          BookCover(title: item.book.title, url: item.book.cover, width: 62), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: index == 0 ? _green
                : index == 2 ? const Color(0xFFF5EFCF) : const Color(0xFFE6ECD9),
                borderRadius: BorderRadius.circular(20)),
              child: Text(labels[index], style: TextStyle(fontSize: 10, height: 1.4,
                color: index == 0 ? Colors.white : _green, fontWeight: FontWeight.w600))),
            const SizedBox(height: 6),
            Text(item.book.title, style: const TextStyle(fontSize: 15, height: 1.4, color: _ink, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text([item.book.author, item.book.publisher].where((v) => v.isNotEmpty).join(' · '),
              style: const TextStyle(fontSize: 11, height: 1.5, color: _muted)),
          ])),
        ]),
        const SizedBox(height: 14),
        Text(item.reason, style: const TextStyle(fontSize: 12, height: 1.7, color: _ink)),
        if (item.matchedIngredients.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 5, runSpacing: 5, children: [
            const Text('맞는 재료', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _green)),
            for (final ingredient in item.matchedIngredients) _pill(ingredient),
          ]),
        ],
        if (item.tradeoff.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text('덜 맞는 점 · ${item.tradeoff}', style: const TextStyle(fontSize: 11, height: 1.6, color: _muted))),
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerRight, child: OutlinedButton.icon(
          key: ValueKey('recipe-select-${item.book.documentId}'),
          onPressed: _locked || saved ? null : () => _toggleRecommendation(item),
          style: OutlinedButton.styleFrom(foregroundColor: _green,
            backgroundColor: selected ? const Color(0xFFE6ECD9) : Colors.transparent,
            side: const BorderSide(color: Color(0xFF8F9C7B)),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), shape: const StadiumBorder()),
          icon: Icon(saved ? Icons.check : selected ? Icons.check_box_outlined : Icons.check_box_outline_blank, size: 15),
          label: Text(_saving == item.book.documentId ? '담는 중…' : saved ? '책장에 있어'
            : selected ? '선택했어' : '이 책 고르기',
            style: const TextStyle(fontSize: 12)))),
      ]));
  }

  Widget _finished() => RecipeShelfCompletion(books: _shelfBatch.books,
    onShelf: () => _finishTo(LibraryDestination.records),
    onHome: () => _finishTo(LibraryDestination.home), onCookAgain: _chooseAgain);

  Widget? _footer() {
    if (_page == _RecipePage.cooking) return null;
    Widget contents;
    switch (_page) {
      case _RecipePage.introduction:
        contents = _primary(_loadingContext ? '재료 준비 중…' : '재료 고르러 가기',
          _loadingContext ? null : () => _go(_RecipePage.ingredients));
        break;
      case _RecipePage.ingredients:
        contents = Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('선택한 취향·읽은 책·후보 도서 정보가 Gemini로 전송돼요.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 10, height: 1.5, color: _muted)),
          const SizedBox(height: 9),
          _primary('레시피 만들기 · 재료 $_ingredientCount개', _loadingContext ? null : _cook),
        ]);
        break;
      case _RecipePage.results:
        contents = Column(mainAxisSize: MainAxisSize.min, children: [Row(children: [
          Expanded(flex: 4, child: OutlinedButton(onPressed: _locked ? null : _chooseAgain,
            style: OutlinedButton.styleFrom(foregroundColor: _ink, side: const BorderSide(color: _line),
              minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
              shape: const StadiumBorder()),
            child: const Text('재료 다시 고르기', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)))),
          const SizedBox(width: 10),
          Expanded(flex: 6, child: _primary(_saving != null ? '책장에 담는 중…'
            : _booksToSave.isEmpty ? '담을 책을 골라 줘'
            : _error != null ? '${_booksToSave.length}권 다시 담기' : '${_booksToSave.length}권 책장에 담기',
            _locked || _booksToSave.isEmpty ? null : _saveSelected)),
        ]),
          if (_shelfBatch.books.isNotEmpty) TextButton(onPressed: _locked ? null : () => _go(_RecipePage.finished),
            child: Text(_shelfBatch.addedCount > 0 ? '담은 ${_shelfBatch.addedCount}권 먼저 보기' : '이미 책장에 있는 책 보기',
              style: const TextStyle(fontSize: 12, color: _green))),
        ]);
        break;
      case _RecipePage.finished:
        return null;
      case _RecipePage.cooking: return null;
    }
    return Container(decoration: const BoxDecoration(color: _paper,
      border: Border(top: BorderSide(color: Color(0xFFEFE9DC)))),
      child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 18), child: contents)));
  }

  @override Widget build(BuildContext context) {
    if (_page == _RecipePage.finished) return Scaffold(
      backgroundColor: recipeCompletionPaper, body: IgnorePointer(ignoring: _leaving, child: _finished()));
    final intro = _page == _RecipePage.introduction;
    final title = _page == _RecipePage.results ? '오늘의 도서 레시피'
      : _page == _RecipePage.ingredients ? '다음 책 고르기' : '';
    return PopScope(canPop: !_locked && (intro || _page == _RecipePage.finished),
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _back(); },
      child: Scaffold(backgroundColor: _paper,
        appBar: AppBar(backgroundColor: intro ? const Color(0xFFF7F2D7) : _paper,
          surfaceTintColor: Colors.transparent, elevation: 0,
          automaticallyImplyLeading: false,
          leading: _locked || _page == _RecipePage.finished ? null
            : IconButton(onPressed: _back, tooltip: '뒤로', icon: const Icon(Icons.chevron_left, color: _green)),
          title: title.isEmpty ? null : Text(title, style: TextStyle(
            fontSize: _page == _RecipePage.ingredients ? 12 : 16,
            color: _page == _RecipePage.ingredients ? _green : _ink, fontWeight: FontWeight.w700)),
          centerTitle: _page != _RecipePage.ingredients),
        body: Container(width: double.infinity,
          decoration: BoxDecoration(gradient: intro ? const LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0xFFF7F2D7), _paper], stops: [0, .72]) : null),
          child: SafeArea(top: false, bottom: _page == _RecipePage.cooking,
            child: SingleChildScrollView(controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16),
                    child: Semantics(liveRegion: true, child: Text(_error!,
                      style: const TextStyle(fontSize: 12, height: 1.6, color: Color(0xFFAB533E))))),
                  switch (_page) {
                    _RecipePage.introduction => _intro(),
                    _RecipePage.ingredients => _ingredients(),
                    _RecipePage.cooking => _cooking(),
                    _RecipePage.results => _results(),
                    _RecipePage.finished => _finished(),
                  },
                ])),
              )),
          )),
        bottomNavigationBar: _footer(),
      ));
  }
}
