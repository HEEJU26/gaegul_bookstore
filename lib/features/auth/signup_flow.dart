import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/analytics/app_events.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/server/server_api.dart';
import '../../core/widgets/book_cover.dart';
import '../library/library_flow.dart';
import '../library/shelf_repository.dart';
import '../recipe/recipe_page.dart' as recipe;
import '../recommendation/recommendation_api.dart';
import 'signup_store.dart';
import 'signup_taste.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:54 · 박건준
/// 함수: signupError
/// 목적: 가입 정보 저장·읽기 실패를 화면 문구로 바꾼다.
/// 인자: error — 받은 오류
/// 반환: 직접 만든 `StateError`면 그 문구, 그 밖에는 연결 확인 안내
String signupError(Object error) => error is StateError ? error.message.toString()
  : '가입 정보를 저장하거나 불러오지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.';

/// 작성: 2026-12-01 19:54 · 박건준
/// 클래스: SignupDeps
/// 목적: 가입 절차가 쓰는 저장·서버·화면 이동(테스트에서 가짜로 바꾼다).
///       - store: 가입 정보 저장소
///       - recommend: 서버 가입 추천(감정·관심 분야 → 성향 문장·3권)
///       - onComplete: 가입을 마칠 때(표시 이름·Analytics)
///       - hasBook·addBook: 서재에 책이 있는지, 추천 책 담기
///       - openSearch·openRecipe: 첫 책 검색·책 골라 주기 화면 열기
class SignupDeps {
  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: SignupDeps
  /// 목적: 의존성을 묶는다.
  const SignupDeps({required this.store, required this.recommend, required this.onComplete,
    required this.hasBook, required this.addBook, required this.openSearch, required this.openRecipe});
  final SignupStore store;
  final Future<RecommendationResult> Function(List<String> emotions, List<String> interests) recommend;
  final Future<void> Function(String nickname) onComplete;
  final Future<bool> Function(String uid) hasBook;
  final Future<void> Function(String uid, String recommendationId, RecommendedBook item) addBook;
  final Future<void> Function(BuildContext context, String uid) openSearch, openRecipe;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: SignupDeps.live
  /// 목적: 실제 Firebase·서버·화면을 쓰는 의존성.
  factory SignupDeps.live() => SignupDeps(
    store: SignupStore(),
    // → 로직 이동: RecommendationApi.signup()
    recommend: (emotions, interests) => RecommendationApi().signup(emotions: emotions, interests: interests,
        requestId: ServerApi.newRequestId()),
    onComplete: (nickname) async {
      final user = FirebaseAuth.instance.currentUser;
      // → 외부 API: Firebase Authentication(표시 이름)
      if (user != null && user.displayName != nickname) await user.updateDisplayName(nickname);
      // → 로직 이동: AppEvents.signUpCompleted()
      AppEvents.signUpCompleted(method: user != null && user.uid.startsWith('kakao:') ? 'kakao' : 'google');
    },
    hasBook: (uid) async => (await ShelfRepository().books(uid).limit(1).get()).docs.isNotEmpty,
    addBook: (uid, recommendationId, item) async {
      // → 로직 이동: ShelfRepository.register()
      await ShelfRepository().register(uid, item.book);
      try {
        // → 로직 이동: RecommendationRepository.react()
        await RecommendationRepository().react(uid, recommendationId, item, RecommendationReaction.saved);
      } catch (_) {
        // 반응 기록은 담기와 따로라 실패해도 책은 담겼다
      }
    },
    // → 로직 이동: ShelfSearchPage()
    openSearch: (context, uid) => Navigator.push(context, MaterialPageRoute<void>(
        builder: (_) => ShelfSearchPage(uid: uid, returnHomeAfterRegister: true))),
    // → 로직 이동: openRecipe()
    openRecipe: (context, uid) => recipe.openRecipe(context, uid: uid),
  );
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:54 · 박건준
/// 클래스: SignupFlow
/// 목적: 가입 절차 화면(9단계). 단계마다 그 값과 다음 시작 단계를 저장해
///       중간에 닫아도 이어서 한다.
///       1 시작 → 2 약관(필수 3개) → 3 연구 보관(선택, 기본 꺼짐) → 4 닉네임 →
///       5 요즘 감정 → 6 관심 분야 → 7 성별·연령대(선택, 건너뛰기) →
///       8 취향 결과·추천 3권 → 9 첫 책 꽂기 → 앱
///       가입을 마쳤는데 약관 버전만 바뀌었으면 약관 화면만 보인다.
/// 근거: 기획 — 최종기획서 7장 "가입 절차", 12단계 결정 "가입 절차와 저장".
///       피그마 01·02(시작·닉네임·취향 분석·결과·첫 책 꽂기). 약관·연구
///       보관·성별·연령대는 피그마에 없어 디자인 기초 값으로 만들었다
class SignupFlow extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 19:54 · 박건준
  /// 함수: SignupFlow
  /// 목적: 가입 절차 화면을 만든다.
  /// 인자: uid — 가입하는 사용자 id
  ///       initial — 지난번까지 저장한 가입 정보(시작 단계를 정한다)
  ///       onDone — 가입을 마쳤을 때 부른다
  ///       deps — 저장·서버·화면 이동. 테스트에서만 넘긴다
  const SignupFlow({super.key, required this.uid, required this.initial, required this.onDone, this.deps});
  final String uid;
  final SignupState initial;
  final VoidCallback onDone;
  final SignupDeps? deps;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 입력·선택 상태를 가진 `_SignupFlowState`를 만든다.
  @override State<SignupFlow> createState() => _SignupFlowState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:54 · 박건준
/// 클래스: _SignupFlowState
/// 목적: 단계, 입력·선택 값, 추천 결과, 저장 중 여부를 관리한다.
class _SignupFlowState extends State<SignupFlow> {
  /// 저장·서버·화면 이동
  late final SignupDeps _deps = widget.deps ?? SignupDeps.live();

  /// 약관 버전만 바뀌어 약관 동의만 받으면 true
  late final bool _reconsent = widget.initial.reconsentOnly;

  /// 지금 단계(`SignupStep`)
  late int _step = _reconsent ? SignupStep.terms : widget.initial.resumeStep;

  /// 사용자 문서가 이미 있으면 true(없으면 첫 저장 때 `createdAt`도 쓴다)
  late bool _exists = widget.initial.exists;

  /// 이번 화면에서 체크한 필수 동의
  final _agreed = <String>{};

  /// 연구 보관 동의(기본 꺼짐. 전에 고른 값이 있으면 그 값)
  late bool _research = widget.initial.research ?? false;

  /// 닉네임 입력칸
  late final _name = TextEditingController(text: widget.initial.nickname);

  /// 고른 요즘 감정·관심 분야
  late final Set<String> _emotions = widget.initial.emotions.toSet(),
      _interests = widget.initial.interests.toSet();

  /// 고른 성별·연령대. 고르지 않았으면 null
  late String? _gender = widget.initial.gender, _ageBand = widget.initial.ageBand;

  /// 서버 추천 결과. 실패했거나 부르기 전이면 null
  RecommendationResult? _result;

  /// 화면에 보일 성향 문장
  String _summary = '';

  /// `_loadingResult`: 추천을 부르는 중. `_resultFailed`: 추천을 받지 못했다
  bool _loadingResult = false, _resultFailed = false;

  /// 서재에 책이 있으면 true. 확인 전이면 null
  bool? _hasBook;

  /// 이 화면에서 서재에 담은 추천 책 키와 지금 담는 중인 책 키
  final _added = <String>{};
  String? _adding;

  /// `_busy`: 저장 중. `_error`: 마지막 오류 문구
  bool _busy = false;
  String? _error;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: initState
  /// 목적: 결과·첫 책 단계에서 다시 시작하면 그 단계 준비를 한다.
  @override
  void initState() {
    super.initState();
    _enter(_step);
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 닉네임 입력칸을 정리한다.
  @override void dispose() { _name.dispose(); super.dispose(); }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _enter
  /// 목적: 단계에 들어갈 때 할 일(결과: 추천 부르기, 첫 책: 서재 확인).
  /// 인자: step — 들어갈 단계
  void _enter(int step) {
    if (step == SignupStep.result && _result == null && !_resultFailed && !_loadingResult) _loadResult();
    if (step == SignupStep.firstBook) _checkShelf();
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _go
  /// 목적: 단계를 바꾸고 그 단계 준비를 한다.
  /// 인자: step — 갈 단계
  void _go(int step) {
    if (!mounted) return;
    setState(() { _step = step; _error = null; });
    _enter(step);
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _save
  /// 목적: 저장을 하고 다음 단계로 간다. 저장 중에는 버튼을 막는다.
  /// 인자: work — 저장 작업
  ///       next — 저장에 성공하면 갈 단계. null이면 가입을 마친다
  Future<void> _save(Future<void> Function() work, int? next) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() { _busy = true; _error = null; });
    try {
      await work();
      if (!mounted) return;
      _exists = true;
      if (next == null) { widget.onDone(); return; }
      _go(next);
    } catch (e) {
      if (mounted) setState(() => _error = signupError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _next
  /// 목적: 지금 단계 값을 저장하고 다음 단계로 간다.
  ///       - 약관: 필수 3개를 모두 체크해야 한다. 약관만 다시 받는 중이면
  ///         저장 뒤 바로 앱으로 간다
  ///       - 닉네임: 규칙(`nicknameError`)을 지켜야 한다
  ///       - 첫 책: 가입 완료를 저장하고 앱으로 간다
  Future<void> _next() async {
    final store = _deps.store;
    final uid = widget.uid;
    switch (_step) {
      case SignupStep.welcome:
        _go(SignupStep.terms);
      case SignupStep.terms:
        if (!requiredConsents.every(_agreed.contains)) {
          setState(() => _error = '필수 항목에 모두 동의해 주세요.');
          return;
        }
        // → 로직 이동: SignupStore.saveConsents()
        await _save(() => store.saveConsents(uid, _reconsent ? SignupStep.firstBook : SignupStep.research,
            first: !_exists), _reconsent ? null : SignupStep.research);
      case SignupStep.research:
        // → 로직 이동: SignupStore.saveResearch()
        await _save(() => store.saveResearch(uid, _research), SignupStep.nickname);
      case SignupStep.nickname:
        final problem = nicknameError(_name.text);
        if (problem != null) { setState(() => _error = problem); return; }
        await _save(() => store.save(uid, SignupStep.emotions, {'nickname': _name.text.trim()}), SignupStep.emotions);
      case SignupStep.emotions:
        await _save(() => store.save(uid, SignupStep.interests, {'taste': {'emotions': _ordered(_emotions, signupEmotions)}}),
            SignupStep.interests);
      case SignupStep.interests:
        await _save(() => store.save(uid, SignupStep.profile,
            {'taste': {'interests': _ordered(_interests, signupInterests)}}), SignupStep.profile);
      case SignupStep.profile:
        await _save(() => store.save(uid, SignupStep.result, {'profile': {'gender': _gender, 'ageBand': _ageBand}}),
            SignupStep.result);
      case SignupStep.result:
        await _save(() => store.save(uid, SignupStep.firstBook, const {}), SignupStep.firstBook);
      case SignupStep.firstBook:
        await _save(() async {
          // → 로직 이동: SignupStore.complete()
          await store.complete(uid);
          await _deps.onComplete(_name.text.trim());
        }, null);
    }
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _skip
  /// 목적: 건너뛰기. 감정·관심 분야는 고른 것 없이, 성별·연령대는 null로
  ///       저장하고 다음 단계로 간다.
  void _skip() {
    if (_busy) return;
    setState(() {
      if (_step == SignupStep.emotions) _emotions.clear();
      if (_step == SignupStep.interests) _interests.clear();
      if (_step == SignupStep.profile) { _gender = null; _ageBand = null; }
    });
    _next();
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _ordered
  /// 목적: 고른 항목을 선택지 순서대로 늘어놓는다.
  /// 인자: picked — 고른 항목
  ///       options — 선택지
  List<String> _ordered(Set<String> picked, List<String> options) => options.where(picked.contains).toList();

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _loadResult
  /// 목적: 서버 가입 추천을 부른다. 감정·관심 분야를 하나도 고르지 않았거나
  ///       실패하면 규칙 문장을 보이고 추천 칸은 "나중에 홈에서 추천받기"로
  ///       둔다. 성향 문장은 `taste.summary`에 저장한다(실패해도 넘어간다).
  Future<void> _loadResult() async {
    final emotions = _ordered(_emotions, signupEmotions), interests = _ordered(_interests, signupInterests);
    setState(() { _loadingResult = true; _resultFailed = false; _summary = ''; });
    RecommendationResult? result;
    if (emotions.isNotEmpty || interests.isNotEmpty) {
      try {
        // → 로직 이동: RecommendationApi.signup()
        result = await _deps.recommend(emotions, interests);
      } catch (_) {
        result = null;
      }
    }
    if (!mounted) return;
    final summary = result?.summary ?? ruleSummary(emotions, interests);
    setState(() {
      _result = result;
      _summary = summary;
      _resultFailed = result == null || result.books.isEmpty;
      _loadingResult = false;
    });
    try {
      await _deps.store.save(widget.uid, SignupStep.result, {'taste': {'summary': summary}});
    } catch (_) {
      // 성향 문장 저장은 화면 진행과 따로라 실패해도 넘어간다
    }
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _addBook
  /// 목적: 추천 책을 서재에 담는다(한 번에 한 권).
  /// 인자: item — 담을 책
  Future<void> _addBook(RecommendedBook item) async {
    if (_adding != null || _added.contains(item.bookKey)) return;
    setState(() { _adding = item.bookKey; _error = null; });
    try {
      await _deps.addBook(widget.uid, _result?.id ?? '', item);
      if (mounted) setState(() => _added.add(item.bookKey));
    } catch (_) {
      if (mounted) setState(() => _error = '책을 담지 못했어요. 연결을 확인하고 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _adding = null);
    }
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _checkShelf
  /// 목적: 서재에 책이 있는지 본다(첫 책 꽂기 단계). 읽지 못하면 없는 것으로
  ///       본다.
  Future<void> _checkShelf() async {
    bool has;
    try { has = await _deps.hasBook(widget.uid); } catch (_) { has = false; }
    if (mounted) setState(() => _hasBook = has);
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _openShelf
  /// 목적: 첫 책 검색(또는 책 골라 주기) 화면을 열고, 돌아오면 서재를 다시
  ///       본다. 책을 꽂았으면 가입을 마친다.
  /// 인자: fromRecipe — 책 골라 주기 화면이면 true
  Future<void> _openShelf({bool fromRecipe = false}) async {
    if (_busy) return;
    await (fromRecipe ? _deps.openRecipe(context, widget.uid) : _deps.openSearch(context, widget.uid));
    if (!mounted) return;
    await _checkShelf();
    if (mounted && _hasBook == true) await _next();
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _back
  /// 목적: 앞 단계로 돌아간다. 시작 화면과 약관만 다시 받는 중에는 막는다.
  void _back() {
    if (_busy || _reconsent || _step <= SignupStep.welcome) return;
    _go(_step - 1);
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _frog
  /// 목적: 개굴이 그림. 파일이 없으면 책 아이콘으로 대신한다.
  /// 인자: name — 그림 이름
  ///       height — 높이
  Widget _frog(String name, double height) => Image.asset('assets/images/$name.png', height: height,
    errorBuilder: (_, _, _) => Icon(Icons.auto_stories_outlined, size: height * .7, color: AppColors.sage));

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _title
  /// 목적: 단계 제목 글.
  /// 인자: text — 제목
  Widget _title(String text) => Text(text, style: const TextStyle(fontSize: 22, height: 1.45,
    fontWeight: FontWeight.bold, color: AppColors.ink));

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _note
  /// 목적: 단계 설명 글.
  /// 인자: text — 설명
  Widget _note(String text) => Padding(padding: const EdgeInsets.only(top: 10),
    child: Text(text, style: const TextStyle(fontSize: 13, height: 1.6, color: AppColors.muted)));

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _chips
  /// 목적: 고르기 칩 묶음. 이미 최대 개수를 골랐으면 안내만 띄운다.
  /// 인자: options — 선택지
  ///       picked — 고른 항목(바꾼다). null이면 하나만 고르는 칩
  ///       single — 하나만 고를 때 지금 값
  ///       onSingle — 하나만 고를 때 고른 값을 받는다
  Widget _chips(List<String> options, {Set<String>? picked, String? single, ValueChanged<String?>? onSingle}) =>
    Wrap(spacing: 10, runSpacing: 12, children: [
      for (final label in options) Builder(builder: (context) {
        final on = picked?.contains(label) ?? single == label;
        return FilterChip(label: Text(label), selected: on, showCheckmark: false,
          selectedColor: AppColors.primarySoft, backgroundColor: AppColors.surface,
          side: BorderSide(color: on ? AppColors.primary : AppColors.line),
          onSelected: _busy ? null : (_) {
            if (picked == null) { onSingle?.call(on ? null : label); return; }
            if (!on && picked.length >= signupPickLimit) {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('최대 $signupPickLimit개까지 고를 수 있어요.')));
              return;
            }
            setState(() => on ? picked.remove(label) : picked.add(label));
          });
      }),
    ]);

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _consentRow
  /// 목적: 필수 동의 한 줄(체크·문구·보기).
  /// 인자: key — 동의 항목(terms·privacy·age14)
  ///       label — 문구
  ///       document — 문서가 있으면 그 이름("보기"를 보인다)
  Widget _consentRow(String key, String label, {String? document}) => Row(children: [
    Expanded(child: CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
      value: _agreed.contains(key), activeColor: AppColors.primary,
      title: Text(label, style: const TextStyle(fontSize: 14, color: AppColors.ink)),
      onChanged: _busy ? null : (v) => setState(() => v == true ? _agreed.add(key) : _agreed.remove(key)))),
    if (document != null) TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
        // → 로직 이동: PolicyNoticePage()
        builder: (_) => PolicyNoticePage(title: document))), child: const Text('보기')),
  ]);

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _content
  /// 목적: 단계별 내용.
  List<Widget> _content() {
    final name = _name.text.trim().isEmpty ? '독서 친구' : _name.text.trim();
    switch (_step) {
      case SignupStep.welcome:
        return [
          const SizedBox(height: 60), _frog('frog_reading', 130), const SizedBox(height: 28),
          const Text('개굴책방에 오신 걸 환영합니다!', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: AppColors.ink)),
          const SizedBox(height: 14),
          const Text('책을 읽고 개굴이와 이야기하면\n내가 한 말로 이야기 카드를 만들어 줘요.', textAlign: TextAlign.center,
            style: TextStyle(height: 1.7, color: AppColors.inkBrown)),
        ];
      case SignupStep.terms:
        final all = requiredConsents.every(_agreed.contains);
        return [
          _title(_reconsent ? '약관이 바뀌었어요.\n다시 동의해 주세요.' : '서비스 이용을 위해\n약관에 동의해 주세요.'),
          const SizedBox(height: 24),
          Material(color: AppColors.surface, shape: const RoundedRectangleBorder(borderRadius: AppShapes.radiusCard,
              side: BorderSide(color: AppColors.line)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: CheckboxListTile(
              contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: all,
              activeColor: AppColors.primary,
              title: const Text('전체 동의', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.ink)),
              onChanged: _busy ? null : (v) => setState(() => v == true ? _agreed.addAll(requiredConsents) : _agreed.clear())))),
          const SizedBox(height: 8),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Column(children: [
            _consentRow('terms', '[필수] 서비스 이용약관 동의', document: '서비스 이용약관'),
            _consentRow('privacy', '[필수] 개인정보 수집·이용 동의', document: '개인정보 수집·이용'),
            _consentRow('age14', '[필수] 만 14세 이상입니다'),
          ])),
        ];
      case SignupStep.research:
        return [
          _title('연구 보관에 동의할까요?\n(선택)'),
          _note('개굴이와 나눈 대화 원문을 이름 등 나를 알아볼 수 있는 정보를 지운 상태로 따로 보관해 독서 대화 연구에 써요. '
              '동의하지 않아도 모든 기능을 똑같이 쓸 수 있어요.'),
          const SizedBox(height: 24),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: _research, activeThumbColor: AppColors.primary,
            title: const Text('대화 연구 보관에 동의해요', style: TextStyle(color: AppColors.ink)),
            onChanged: _busy ? null : (v) => setState(() => _research = v)),
        ];
      case SignupStep.nickname:
        return [
          _frog('frog_reading', 95), const SizedBox(height: 20),
          _title('개굴책방에서 불려질\n나만의 닉네임을 정해주세요!'),
          const SizedBox(height: 28),
          TextField(controller: _name, maxLength: 12, enabled: !_busy, textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}), onSubmitted: (_) => _next(),
            decoration: const InputDecoration(hintText: '닉네임을 입력해 주세요', helperText: '2~12자')),
        ];
      case SignupStep.emotions:
        return [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            _frog('frog_chat_01', 80), const SizedBox(width: 12),
            Expanded(child: DecoratedBox(decoration: BoxDecoration(color: AppColors.surface,
                borderRadius: AppShapes.radiusCard, border: Border.all(color: AppColors.line)),
              child: Padding(padding: const EdgeInsets.all(14), child: Text('최근 $name님에게\n어떤 감정이 드나요?',
                style: const TextStyle(fontSize: 16, height: 1.5, color: AppColors.ink, fontWeight: FontWeight.bold))))),
          ]),
          _note('최대 $signupPickLimit개까지 골라 주세요.'),
          const SizedBox(height: 20),
          _chips(signupEmotions, picked: _emotions),
        ];
      case SignupStep.interests:
        return [
          _title('관심 있는 분야를\n골라 주세요.'),
          _note('최대 $signupPickLimit개까지 골라 주세요.'),
          const SizedBox(height: 22),
          GridView.count(crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.2, children: [
              for (final label in signupInterests) _gridChip(label),
            ]),
        ];
      case SignupStep.profile:
        return [
          _title('성별과 연령대를\n알려 줄래요? (선택)'),
          _note('통계와 추천 참고용이에요. 개굴이와의 대화와 이야기 카드에는 쓰지 않아요.'),
          const SizedBox(height: 22),
          const Text('성별', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.ink)),
          const SizedBox(height: 10),
          _chips(signupGenders, single: _gender, onSingle: (v) => setState(() => _gender = v)),
          const SizedBox(height: 24),
          const Text('연령대', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.ink)),
          const SizedBox(height: 10),
          _chips(signupAgeBands, single: _ageBand, onSingle: (v) => setState(() => _ageBand = v)),
        ];
      case SignupStep.result:
        return _resultContent();
      default:
        return _firstBookContent(name);
    }
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _gridChip
  /// 목적: 관심 분야 격자 칸 하나(누르면 고르기·풀기).
  /// 인자: label — 분야
  Widget _gridChip(String label) {
    final on = _interests.contains(label);
    return Material(color: on ? AppColors.primarySoft : AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.radiusSmall,
        side: BorderSide(color: on ? AppColors.primary : AppColors.line)),
      child: InkWell(borderRadius: AppShapes.radiusSmall, onTap: _busy ? null : () {
        if (!on && _interests.length >= signupPickLimit) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('최대 $signupPickLimit개까지 고를 수 있어요.')));
          return;
        }
        setState(() => on ? _interests.remove(label) : _interests.add(label));
      }, child: Center(child: Text(label, style: TextStyle(color: on ? AppColors.primaryDeep : AppColors.ink,
          fontWeight: on ? FontWeight.bold : FontWeight.normal)))));
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _resultContent
  /// 목적: 취향 결과(개굴이 카드의 성향 문장)와 추천 3권. 추천을 받지
  ///       못했으면 "나중에 홈에서 추천받기" 안내를 보인다.
  List<Widget> _resultContent() {
    if (_loadingResult) {
      return [const SizedBox(height: 80), const Center(child: CircularProgressIndicator()), const SizedBox(height: 20),
        const Text('개굴이가 취향을 살펴보고 있어요…', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted))];
    }
    final books = (_result?.books ?? const <RecommendedBook>[]).take(3).toList();
    return [
      DecoratedBox(decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: AppShapes.radiusLarge),
        child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
          _frog('frog_recommendation', 90), const SizedBox(height: 14),
          Text(_summary, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, height: 1.6, fontWeight: FontWeight.bold, color: AppColors.ink)),
        ]))),
      const SizedBox(height: 26),
      const Text('이런 책을 추천해드려요', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.ink)),
      const SizedBox(height: 12),
      if (_resultFailed)
        DecoratedBox(decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.radiusCard,
            border: Border.all(color: AppColors.line)),
          child: const Padding(padding: EdgeInsets.all(18), child: Text(
            '지금은 추천 책을 가져오지 못했어요.\n나중에 홈에서 추천받기로 다시 찾아볼 수 있어요.',
            textAlign: TextAlign.center, style: TextStyle(height: 1.6, color: AppColors.inkBrown))))
      else ...[
        for (final item in books) Padding(padding: const EdgeInsets.only(bottom: 12), child: DecoratedBox(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.radiusCard,
            border: Border.all(color: AppColors.line)),
          child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            BookCover(title: item.book.title, url: item.book.cover, width: 56), const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.book.title, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.ink)),
              Text(item.book.author, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 6),
              Text(item.reason, style: const TextStyle(fontSize: 12, height: 1.5, color: AppColors.inkBrown)),
              Align(alignment: Alignment.centerRight, child: TextButton(
                onPressed: _adding != null || _added.contains(item.bookKey) ? null : () => _addBook(item),
                child: Text(_added.contains(item.bookKey) ? '서재에 담았어요'
                    : _adding == item.bookKey ? '담는 중…' : '서재에 담기'))),
            ])),
          ])))),
        const Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 10, color: AppColors.muted)),
      ],
    ];
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _firstBookContent
  /// 목적: 첫 책 꽂기 튜토리얼. 빈 책장과 개굴이, "첫 책 꽂기", "추천해줄게".
  ///       이미 책을 꽂았으면 시작하기만 보인다.
  /// 인자: name — 닉네임
  List<Widget> _firstBookContent(String name) => [
    const SizedBox(height: 20),
    Center(child: _frog('frog_peek', 110)),
    const SizedBox(height: 20),
    Text(_hasBook == true ? '$name님의 첫 책이 꽂혔어!' : '$name님,\n첫 칸에 꽂을 책은 뭐야?', textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 22, height: 1.45, fontWeight: FontWeight.bold, color: AppColors.ink)),
    const SizedBox(height: 10),
    Text(_hasBook == true ? '이제 책을 읽고 개굴이와 이야기해 봐.' : '지금 읽고 있는 책을 검색해서 책장에 꽂아 줘.',
      textAlign: TextAlign.center, style: const TextStyle(height: 1.6, color: AppColors.muted)),
    if (_hasBook == false) ...[
      const SizedBox(height: 30),
      OutlinedButton.icon(onPressed: _busy ? null : () => _openShelf(), icon: const Icon(Icons.add),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(AppShapes.buttonHeight),
          shape: const RoundedRectangleBorder(borderRadius: AppShapes.buttonRadius)),
        label: const Text('첫 책 꽂기')),
      const SizedBox(height: 8),
      TextButton(onPressed: _busy ? null : () => _openShelf(fromRecipe: true), child: const Text('읽을 책이 없어? 추천해줄게')),
    ],
  ];

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _buttonLabel
  /// 목적: 아래 주 버튼 글.
  String get _buttonLabel {
    if (_busy) return '저장 중…';
    return switch (_step) {
      SignupStep.welcome => '개굴책방 시작하기',
      SignupStep.terms => '동의하고 계속하기',
      SignupStep.result => '다음',
      SignupStep.firstBook => _hasBook == true ? '개굴책방 시작하기' : '다음에 꽂을게',
      _ => '다음',
    };
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 19:54 · 박건준
  /// 함수: build
  /// 목적: 위 막대(뒤로·진행·건너뛰기·닫기), 단계 내용, 아래 주 버튼을 그린다.
  ///       뒤로 가기는 앞 단계로 돌아간다.
  @override
  Widget build(BuildContext context) {
    final progress = _step == SignupStep.emotions ? '1/2' : _step == SignupStep.interests ? '2/2' : null;
    final canSkip = _step == SignupStep.emotions || _step == SignupStep.interests || _step == SignupStep.profile;
    final canGoBack = !_reconsent && _step > SignupStep.welcome;
    final blocked = _busy || (_step == SignupStep.result && _loadingResult) || (_step == SignupStep.firstBook && _hasBook == null);
    return PopScope(canPop: false, onPopInvokedWithResult: (didPop, _) { if (!didPop) _back(); },
      child: Scaffold(backgroundColor: AppColors.background,
        appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, centerTitle: true,
          automaticallyImplyLeading: false,
          leading: canGoBack ? IconButton(onPressed: _busy ? null : _back, tooltip: '뒤로',
              icon: const Icon(Icons.chevron_left)) : null,
          title: Text(progress ?? '개굴책방', style: const TextStyle(fontSize: 14, color: AppColors.sage)),
          actions: [
            if (canSkip) TextButton(onPressed: _busy ? null : _skip, child: const Text('건너뛰기')),
            if (_step == SignupStep.result) IconButton(onPressed: blocked ? null : _next, tooltip: '닫기',
                icon: const Icon(Icons.close)),
          ]),
        body: SafeArea(child: Column(children: [
          if (progress != null) LinearProgressIndicator(value: _step == SignupStep.emotions ? .5 : 1,
              color: AppColors.sage, backgroundColor: AppColors.lineGreen),
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(26, 28, 26, 24), children: [
            ..._content(),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 18),
              child: Text(_error!, style: const TextStyle(color: AppColors.dangerText))),
          ])),
          Padding(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), child: SizedBox(width: double.infinity,
            child: _step == SignupStep.firstBook && _hasBook != true
              ? TextButton(onPressed: blocked ? null : _next, child: Text(_buttonLabel))
              : FilledButton(onPressed: blocked ? null : _next, style: AppShapes.primaryButton(),
                  child: Text(_buttonLabel)))),
        ]))));
  }
}

/// 작성: 2026-12-01 19:54 · 박건준
/// 클래스: PolicyNoticePage
/// 목적: 약관 "보기" 임시 안내 화면. 정식 문서(14단계 정책 문서, Firebase
///       Hosting)가 생기면 그 주소를 연다.
class PolicyNoticePage extends StatelessWidget {
  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: PolicyNoticePage
  /// 목적: 안내 화면을 만든다.
  /// 인자: title — 문서 이름
  const PolicyNoticePage({super.key, required this.title});
  final String title;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: build
  /// 목적: 문서 이름과 준비 중 안내를 그린다.
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: AppColors.background,
    appBar: AppBar(title: Text(title), backgroundColor: AppColors.background),
    // TODO(박건준, 2026-12-01): 정책 문서 URL(14단계 Firebase Hosting)이 생기면 그 문서를 연다
    body: const Padding(padding: EdgeInsets.all(26), child: Text(
      '정식 문서를 준비하고 있어요.\n문서가 공개되면 이 화면에서 바로 볼 수 있어요.',
      style: TextStyle(height: 1.7, color: AppColors.inkBrown))));
}
