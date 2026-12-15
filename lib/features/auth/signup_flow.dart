import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import '../../core/analytics/app_events.dart';
import '../../core/config/policy_links.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/design/app_text.dart';
import '../../core/widgets/app_artwork.dart';
import '../../core/server/server_api.dart';
import '../../core/widgets/book_cover.dart';
import '../../core/widgets/loading_progress_scene.dart';
import '../../core/widgets/pick_chip.dart';
import '../recommendation/book_recommendation_page.dart';
import '../recommendation/recommendation_api.dart';
import '../../core/widgets/app_bar_title.dart';
import 'signup_store.dart';
import 'signup_taste.dart';

/// 작성: 2026-12-14 23:30 · 박건준
/// 변수: _welcomeNote, _pickNote, _stepCount, _resultInk
/// 목적: 가입 화면에서만 쓰는 글자 색(피그마 글자값 표, 15g).
///       - _welcomeNote: 환영 아래 안내 `#666666`
///       - _pickNote: "최대 3개까지 골라 주세요." `#424242`
///       - _stepCount: 취향 분석 "1/2" `#3E3E3E`
///       - _resultInk: 취향 결과 성향 문장 `#454545`
/// 근거: 기획 — 피그마 글자값 표 "시작-1"·"취향 분석 1·3"·"취향분석 - 책 추천"
const _welcomeNote = Color(0xFF666666); // 환영 아래 안내
const _pickNote = Color(0xFF424242); // 고르기 안내
const _stepCount = Color(0xFF3E3E3E); // 취향 분석 단계 수
const _resultInk = Color(0xFF454545); // 취향 결과 성향 문장

/// 작성: 2026-12-15 01:24 · 박건준
/// 변수: _progressTrack
/// 목적: 취향 분석 진행선 바탕 `#D9D9D9`(피그마 배치값 표 "취향 분석 1", 15g).
const _progressTrack = Color(0xFFD9D9D9);

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:54 · 박건준
/// 함수: signupError
/// 목적: 가입 정보 저장·읽기 실패를 화면 문구로 바꾼다.
/// 인자: error — 받은 오류
/// 반환: 직접 만든 `StateError`면 그 문구, 그 밖에는 연결 확인 안내
String signupError(Object error) => error is StateError ? error.message.toString()
  : '가입 정보를 저장하거나 불러오지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.';

/// 작성: 2026-12-01 19:54 · 박건준
/// 수정: 2026-12-09 19:14 · 박건준
/// 클래스: SignupDeps
/// 목적: 가입 절차가 쓰는 저장·서버·화면 이동(테스트에서 가짜로 바꾼다).
///       - store: 가입 정보 저장소
///       - recommend: 서버 가입 추천(감정·관심 분야 → 성향 문장·4권)
///       - onComplete: 가입을 마칠 때(표시 이름·Analytics)
///       - openBook: 추천 책을 누르면 추천 이유 시트(서재에 담기 등)를 연다
///       - openUrl: 약관 "보기"로 정책 문서(웹)를 연다
class SignupDeps {
  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-09 19:14 · 박건준
  /// 함수: SignupDeps
  /// 목적: 의존성을 묶는다.
  const SignupDeps({required this.store, required this.recommend, required this.onComplete,
    required this.openBook, this.openUrl = PolicyLinks.open});
  final SignupStore store;
  final UrlOpener openUrl;
  final Future<RecommendationResult> Function(List<String> emotions, List<String> interests) recommend;
  final Future<void> Function(String nickname) onComplete;
  final Future<void> Function(BuildContext context, String uid, String recommendationId,
      RecommendedBook item) openBook;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:50 · 박건준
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
    // → 로직 이동: showRecommendationBookSheet()
    openBook: (context, uid, recommendationId, item) => showRecommendationBookSheet(context, uid: uid,
        recommendationId: recommendationId, item: item),
  );
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-08 23:50 · 박건준
/// 클래스: SignupFlow
/// 목적: 가입 절차 화면(8단계). 단계마다 그 값과 다음 시작 단계를 저장해
///       중간에 닫아도 이어서 한다.
///       1 약관(필수 3개) → 2 연구 보관(선택, 기본 꺼짐) → 3 닉네임 → 4 환영 →
///       5 요즘 감정 → 6 관심 분야 → 7 성별·연령대(선택, 건너뛰기) →
///       8 취향 결과(대표 1권 + 선반 3권) → 앱(홈)
///       가입을 마쳤는데 약관 버전만 바뀌었으면 약관 화면만 보인다.
/// 근거: 기획 — 최종기획서 7장 "가입 절차", 12단계 결정 "가입 절차와 저장",
///       피그마 수정안 3장(캡처 02~08)과 D2(환영을 닉네임 뒤로)·D3(첫 책
///       튜토리얼 삭제)·D4(취향 결과 4권)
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
/// 수정: 2026-12-14 03:20 · 박건준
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

  /// `_loadingResult`: 추천을 부르는 중(결과가 와도 막대를 끝까지 채울
  /// 때까지). `_resultFailed`: 추천을 받지 못했다. `_resultArrived`: 결과가
  /// 와서 막대를 끝까지 채우는 중
  bool _loadingResult = false, _resultFailed = false, _resultArrived = false;

  /// `_busy`: 저장 중. `_error`: 마지막 오류 문구
  bool _busy = false;
  String? _error;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: initState
  /// 목적: 결과 단계에서 다시 시작하면 추천을 부른다.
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
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: _enter
  /// 목적: 단계에 들어갈 때 할 일(결과: 추천 부르기).
  /// 인자: step — 들어갈 단계
  void _enter(int step) {
    if (step == SignupStep.result && _result == null && !_resultFailed && !_loadingResult) _loadResult();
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
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: _next
  /// 목적: 지금 단계 값을 저장하고 다음 단계로 간다.
  ///       - 약관: 필수 3개를 모두 체크해야 한다. 약관만 다시 받는 중이면
  ///         저장 뒤 바로 앱으로 간다
  ///       - 닉네임: 규칙(`nicknameError`)을 지켜야 한다. 다음은 환영
  ///       - 취향 결과: 가입 완료를 저장하고 앱(홈)으로 간다
  Future<void> _next() async {
    final store = _deps.store;
    final uid = widget.uid;
    switch (_step) {
      case SignupStep.terms:
        if (!requiredConsents.every(_agreed.contains)) {
          setState(() => _error = '필수 항목에 모두 동의해 주세요.');
          return;
        }
        // → 로직 이동: SignupStore.saveConsents()
        await _save(() => store.saveConsents(uid, _reconsent ? SignupStep.result : SignupStep.research,
            first: !_exists), _reconsent ? null : SignupStep.research);
      case SignupStep.research:
        // → 로직 이동: SignupStore.saveResearch()
        await _save(() => store.saveResearch(uid, _research), SignupStep.nickname);
      case SignupStep.nickname:
        final problem = nicknameError(_name.text);
        if (problem != null) { setState(() => _error = problem); return; }
        await _save(() => store.save(uid, SignupStep.welcome, {'nickname': _name.text.trim()}), SignupStep.welcome);
      case SignupStep.welcome:
        await _save(() => store.save(uid, SignupStep.emotions, const {}), SignupStep.emotions);
      case SignupStep.emotions:
        await _save(() => store.save(uid, SignupStep.interests, {'taste': {'emotions': _ordered(_emotions, signupEmotions)}}),
            SignupStep.interests);
      case SignupStep.interests:
        await _save(() => store.save(uid, SignupStep.profile,
            {'taste': {'interests': _ordered(_interests, signupInterests)}}), SignupStep.profile);
      case SignupStep.profile:
        await _save(() => store.save(uid, SignupStep.result, {'profile': {'gender': _gender, 'ageBand': _ageBand}}),
            SignupStep.result);
      default:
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
  /// 수정: 2026-12-14 03:20 · 박건준
  /// 함수: _loadResult
  /// 목적: 서버 가입 추천을 부른다. 감정·관심 분야를 하나도 고르지 않았거나
  ///       실패하면 규칙 문장을 보이고 추천 칸은 "나중에 홈에서 추천받기"로
  ///       둔다. 성향 문장은 `taste.summary`에 저장한다(실패해도 넘어간다).
  ///       결과가 오면 취향 분석 중 막대를 끝까지 채운 뒤(`_finishLoading`)
  ///       결과 화면으로 넘어간다(15d).
  Future<void> _loadResult() async {
    final emotions = _ordered(_emotions, signupEmotions), interests = _ordered(_interests, signupInterests);
    setState(() { _loadingResult = true; _resultArrived = false; _resultFailed = false; _summary = ''; });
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
      _resultArrived = true; // 막대가 끝까지 차면 _finishLoading이 결과를 보인다
    });
    try {
      await _deps.store.save(widget.uid, SignupStep.result, {'taste': {'summary': summary}});
    } catch (_) {
      // 성향 문장 저장은 화면 진행과 따로라 실패해도 넘어간다
    }
  }

  /// 작성: 2026-12-14 03:20 · 박건준
  /// 함수: _finishLoading
  /// 목적: 결과가 온 뒤 막대가 끝까지 차면 취향 분석 중을 닫고 결과를
  ///       보인다. 결과가 오기 전(천천히 차오르는 중)에 끝난 움직임은
  ///       무시한다.
  void _finishLoading() {
    if (!mounted || !_resultArrived || !_loadingResult) return;
    setState(() { _loadingResult = false; _resultArrived = false; });
  }

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 함수: _openBook
  /// 목적: 추천 책을 누르면 추천 이유 시트를 연다(서재에 담기·이미
  ///       읽었어요·이 책 말고).
  /// 인자: item — 누른 책
  Future<void> _openBook(RecommendedBook item) async {
    if (_busy) return;
    // → 로직 이동: showRecommendationBookSheet()
    await _deps.openBook(context, widget.uid, _result?.id ?? '', item);
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: _back
  /// 목적: 앞 단계로 돌아간다. 약관 화면과 약관만 다시 받는 중에는 막는다.
  void _back() {
    if (_busy || _reconsent || _step <= SignupStep.terms) return;
    _go(_step - 1);
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-15 08:26 · 박건준
  /// 함수: _title
  /// 목적: 단계 제목 글(검정, medium 25, 줄 간격 29.5 = 1.2배. 피그마 글자값
  ///       표 15g·15h).
  /// 인자: text — 제목
  ///       align — 정렬. 기본은 왼쪽
  Widget _title(String text, {TextAlign align = TextAlign.start}) => Text(text, textAlign: align,
    style: const TextStyle(fontSize: 25, height: 1.2, fontWeight: FontWeight.w500, color: AppColors.black));

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-15 08:26 · 박건준
  /// 함수: _note
  /// 목적: 단계 설명 글(기본 회색 `#666666` 12 medium, 피그마 글자값 표 15g).
  /// 인자: text — 설명
  ///       color — 글자 색. 기본은 `_welcomeNote`
  ///       align — 정렬. 기본은 왼쪽
  ///       size — 글자 크기. 기본 12
  ///       weight — 굵기. 기본 medium
  ///       top — 위 요소와의 간격. 기본 10
  ///       height — 줄 높이 배율. 기본 1.6
  Widget _note(String text, {Color color = _welcomeNote, TextAlign align = TextAlign.start, double size = 12,
      FontWeight weight = FontWeight.w500, double top = 10, double height = 1.6}) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Text(text, textAlign: align, style: TextStyle(fontSize: size, height: height, fontWeight: weight,
      color: color)));

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 함수: _check
  /// 목적: 동그라미 체크 표시. 켜지면 주색 원 안에 흰 체크, 꺼지면 회색
  ///       테두리 원 안에 회색 체크.
  /// 인자: on — 켜졌으면 true
  /// 근거: 기획 — 피그마 수정안 3장 "약관 동의"·"연구 보관"(체크 아이콘을
  ///       동그라미 체크로)
  Widget _check(bool on) => Container(width: 22, height: 22,
    decoration: BoxDecoration(shape: BoxShape.circle, color: on ? AppColors.primary : Colors.white,
      border: Border.all(color: on ? AppColors.primary : AppColors.chipBorder, width: 1.4)),
    child: Icon(Icons.check_rounded, size: 15, color: on ? Colors.white : AppColors.chipBorder));

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: _openDocument
  /// 목적: 정책 문서(웹)를 연다. 열지 못하면 주소를 안내한다.
  /// 인자: uri — 문서 주소
  Future<void> _openDocument(Uri uri) async {
    // → 로직 이동: PolicyLinks.open()
    final opened = await _deps.openUrl(uri);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('문서를 열지 못했어요. $uri 에서 볼 수 있어요.')));
    }
  }

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 수정: 2026-12-15 08:26 · 박건준
  /// 함수: _checkRow
  /// 목적: 동그라미 체크 한 줄(누르면 켜고 끈다).
  /// 인자: label — 문구
  ///       on — 켜졌으면 true
  ///       onTap — 누를 때
  ///       trailing — 오른쪽 위젯(약관 "보기")
  ///       bold — 문구를 굵게 쓰면 true
  /// 근거: 기획 — 피그마 배치값 표 "서비스 약관 동의"(줄 높이 60, 글 x 105·
  ///       전체 동의 x 110, 15g·15h)
  Widget _checkRow(String label, bool on, VoidCallback onTap, {Widget? trailing, bool bold = false}) =>
    Semantics(checked: on, child: InkWell(onTap: _busy ? null : onTap, borderRadius: AppShapes.r10,
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 60), child: Row(children: [
        _check(on), SizedBox(width: bold ? 31 : 26),
        Expanded(child: Text(label, style: TextStyle(fontSize: bold ? 16 : 14,
          fontWeight: FontWeight.w500, color: AppColors.black))),
        ?trailing,
      ]))));

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-15 08:26 · 박건준
  /// 함수: _chips
  /// 목적: 고르기 칩 묶음(공용 `PickChip`: 반경 50, 테두리 `#A6A6A6`, 고르면
  ///       연초록 바탕에 주색 테두리). 이미 최대 개수를 골랐으면 안내만
  ///       띄운다.
  /// 인자: options — 선택지
  ///       picked — 고른 항목(바꾼다). null이면 하나만 고르는 칩
  ///       single — 하나만 고를 때 지금 값
  ///       onSingle — 하나만 고를 때 고른 값을 받는다
  ///       rows — 줄마다 칩 폭(피그마 값). 칩은 이 순서로 줄에 들어간다
  ///       spread — 줄 양 끝을 맞추면 true(감정 칩), 아니면 사이 9(성별·연령대)
  /// 근거: 기획 — 피그마 수정안 3장 "취향 분석 1"·"성별·연령대", 15h 3장
  Widget _chips(List<String> options, {Set<String>? picked, String? single, ValueChanged<String?>? onSingle,
      required List<List<double>> rows, bool spread = false}) {
    var index = 0;
    // 감정 칩(높이 43)은 줄 사이 18, 성별·연령대(높이 35)는 줄 사이 17
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var r = 0; r < rows.length; r++) Padding(padding: EdgeInsets.only(top: r == 0 ? 0 : picked == null ? 17 : 18),
        child: Row(mainAxisAlignment: spread ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start, children: [
          for (var i = 0; i < rows[r].length; i++) if (index < options.length) ...[
            if (!spread && i > 0) const SizedBox(width: 9),
            _pick(options[index++], rows[r][i], picked: picked, single: single, onSingle: onSingle),
          ],
        ])),
    ]);
  }

  /// 작성: 2026-12-15 08:26 · 박건준
  /// 함수: _pick
  /// 목적: 고르기 칩 하나(정한 폭). 이미 최대 개수를 골랐으면 안내만 띄운다.
  /// 인자: label — 선택지
  ///       width — 칩 폭(피그마 값)
  ///       picked — 고른 항목(바꾼다). null이면 하나만 고르는 칩
  ///       single — 하나만 고를 때 지금 값
  ///       onSingle — 하나만 고를 때 고른 값을 받는다
  Widget _pick(String label, double width, {Set<String>? picked, String? single,
      ValueChanged<String?>? onSingle}) => Builder(builder: (context) {
        final on = picked?.contains(label) ?? single == label;
        // → 로직 이동: PickChip()(오늘의 메뉴와 같은 칩)
        return PickChip(label: label, selected: on, height: picked == null ? 35 : 43,
          minWidth: width, fixedWidth: true, onTap: _busy ? null : () {
          if (picked == null) { onSingle?.call(on ? null : label); return; }
          if (!on && picked.length >= signupPickLimit) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('최대 $signupPickLimit개까지 고를 수 있어요.')));
            return;
          }
          setState(() => on ? picked.remove(label) : picked.add(label));
        });
      });

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-15 08:26 · 박건준
  /// 함수: _consentRow
  /// 목적: 필수 동의 한 줄(동그라미 체크·문구·보기).
  /// 인자: key — 동의 항목(terms·privacy·age14)
  ///       label — 문구
  ///       document — 문서 주소("보기"를 누르면 웹 문서를 연다)
  Widget _consentRow(String key, String label, {required Uri document}) => _checkRow(label,
    _agreed.contains(key),
    () => setState(() => _agreed.contains(key) ? _agreed.remove(key) : _agreed.add(key)),
    trailing: _viewButton(ValueKey('consent-view-$key'), document));

  /// 작성: 2026-12-15 08:26 · 박건준
  /// 함수: _viewButton
  /// 목적: 동의 줄 끝 "보기"(13/600 주색, 글 x 333). 누르면 웹 문서를 연다.
  /// 인자: key — 버튼 열쇠
  ///       document — 문서 주소
  /// 근거: 기획 — 피그마 글자값 표 "서비스 약관 동의"(15h)
  Widget _viewButton(Key key, Uri document) => TextButton(key: key, onPressed: () => _openDocument(document),
    style: TextButton.styleFrom(foregroundColor: AppColors.primary, minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 8), tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontFamily: AppText.fontFamily, fontSize: 13, fontWeight: FontWeight.w600)),
    child: const Text('보기'));

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-15 08:52 · 박건준
  /// 함수: _content
  /// 목적: 단계별 내용(피그마 수정안 3장 표와 캡처 02~08).
  List<Widget> _content() {
    final name = _name.text.trim().isEmpty ? '독서 친구' : _name.text.trim();
    switch (_step) {
      case SignupStep.terms:
        final all = requiredConsents.every(_agreed.contains);
        return [
          const SizedBox(height: 50),
          _title(_reconsent ? '약관이 바뀌었어요.\n다시 동의해 주세요.' : '서비스 이용을 위해\n약관에 동의해 주세요.'),
          const SizedBox(height: 46),
          // 전체 동의 상자(339×67, 반경 14.5, 테두리 #C7C7C7, x 25.5)
          Padding(padding: const EdgeInsets.only(right: 11), child: DecoratedBox(decoration: BoxDecoration(
              color: Colors.white, borderRadius: AppShapes.tileRadius, border: Border.all(color: AppColors.tileBorder)),
            child: Padding(padding: const EdgeInsets.fromLTRB(30, 3.5, 14, 3.5), child: _checkRow('전체 동의', all,
              () => setState(() => all ? _agreed.clear() : _agreed.addAll(requiredConsents)), bold: true)))),
          const SizedBox(height: 30),
          // 동의 줄은 모두 높이 60(체크 x 56, "보기" 글 x 333)
          Padding(padding: const EdgeInsets.only(left: 30, right: 14), child: Column(children: [
            _consentRow('terms', '[필수] 서비스 이용약관 동의', document: PolicyLinks.terms),
            _consentRow('privacy', '[필수] 개인정보 수집·이용 동의', document: PolicyLinks.privacy),
            _consentRow('age14', '[필수] 만 14세 이상입니다', document: PolicyLinks.termsAge),
          ])),
        ];
      case SignupStep.research:
        return [
          const SizedBox(height: 50),
          _title('연구 보관에 동의할까요?\n(선택)'),
          // 줄바꿈은 피그마 글상자(폭 약 290)와 같게 둔다
          _note('개굴이와 나눈 대화 원문을 이름 등 나를 알아볼 수 있는 정보를\n지운 상태로 따로 보관해 독서 대화 '
              '연구에 써요.\n동의하지 않아도 모든 기능을 똑같이 이용할 수 있어요.', color: AppColors.grayDeep,
            top: 17, height: 1.25),
          const SizedBox(height: 32),
          Padding(padding: const EdgeInsets.only(left: 30, right: 14), child: _checkRow('대화 연구 보관에 동의',
            _research, () => setState(() => _research = !_research),
            trailing: _viewButton(const ValueKey('consent-view-research'), PolicyLinks.privacy))),
        ];
      case SignupStep.nickname:
        final length = _name.text.characters.length;
        return [
          const SizedBox(height: 113),
          // 작은 개구리 두 얼굴
          Center(child: Image.asset(AppArtwork.nicknameFrog, width: 40,
            filterQuality: FilterQuality.medium, excludeFromSemantics: true)),
          const SizedBox(height: 12),
          const Text('개굴책방에서 사용할\n나만의 닉네임을 정해주세요!', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w400, color: AppColors.nicknameText)),
          const SizedBox(height: 90),
          // 닉네임 입력칸(338×52, 반경 26, 테두리 #7F7F7F, 가운데 x 32.5)
          Center(child: SizedBox(width: 338, child: TextField(controller: _name, maxLength: 12, enabled: !_busy, textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}), onSubmitted: (_) => _next(),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.black),
            decoration: InputDecoration(hintText: '닉네임을 입력해 주세요.', counterText: '',
              hintStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.grayLight),
              filled: true, fillColor: Colors.white,
              constraints: const BoxConstraints(minHeight: 52),
              contentPadding: const EdgeInsets.fromLTRB(25, 17, 23.5, 17),
              suffixText: '$length/12', suffixStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500,
                color: AppColors.grayLight),
              enabledBorder: const OutlineInputBorder(borderRadius: AppShapes.radiusPill,
                borderSide: BorderSide(color: AppColors.inputBorder)),
              focusedBorder: const OutlineInputBorder(borderRadius: AppShapes.radiusPill,
                borderSide: BorderSide(color: AppColors.primary)),
              disabledBorder: const OutlineInputBorder(borderRadius: AppShapes.radiusPill,
                borderSide: BorderSide(color: AppColors.buttonBorder)))))),
          const Padding(padding: EdgeInsets.fromLTRB(9.5, 8, 8, 0), child: Text('2자 이상, 12자 이내로 입력할 수 있어요.',
            style: TextStyle(fontSize: 10, color: AppColors.grayNote))),
        ];
      case SignupStep.welcome:
        return [
          const SizedBox(height: 74),
          Padding(padding: const EdgeInsets.only(left: 20), child: Text.rich(TextSpan(style: const TextStyle(fontSize: 25, height: 1.45, fontWeight: FontWeight.w500,
              color: AppColors.black), children: [
            TextSpan(text: '$name님,\n'),
            const TextSpan(text: '개굴책방', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
            const TextSpan(text: '에 오신 걸\n환영합니다.'),
          ]))),
          Padding(padding: const EdgeInsets.only(left: 20),
            child: _note('나만의 개굴이와 함께 독서하고 기록하며\n독서 습관을 만들어 가요.', top: 22)),
        ];
      case SignupStep.emotions:
        return [
          const SizedBox(height: 60),
          // 개굴이(68×69, x 33)는 말풍선(265×75, x 103.5)보다 34.5 아래에서
          // 시작해 안내 글 옆까지 내려온다(15h S7)
          Stack(clipBehavior: Clip.none, children: [
            Padding(padding: const EdgeInsets.only(left: 77.5), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 265, constraints: const BoxConstraints(minHeight: 75),
                alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.panelRadius,
                  border: Border.all(color: AppColors.bubbleBorder)),
                child: Text('최근 $name님에게\n어떤 감정이 드나요?', textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, height: 1.45, color: AppColors.charcoal,
                    fontWeight: FontWeight.w500))),
              Padding(padding: const EdgeInsets.only(left: 13.5),
                child: _note('최대 $signupPickLimit개까지 골라 주세요.', color: _pickNote, size: 13,
                  weight: FontWeight.w400, top: 8)),
            ])),
            Positioned(left: 7, top: 34.5, child: Image.asset(AppArtwork.signupEmotionFrog, width: 68, height: 69,
              filterQuality: FilterQuality.medium, excludeFromSemantics: true)),
          ]),
          const SizedBox(height: 71),
          // 피그마 칩 영역은 폭 378(화면 x 12.5~390.5)이라 내용 여백보다 양옆으로
          // 14씩 넓게 두고, 줄마다 피그마 폭으로 양 끝을 맞춘다(15h)
          LayoutBuilder(builder: (context, box) => OverflowBox(fit: OverflowBoxFit.deferToChild,
            minWidth: box.maxWidth + 28, maxWidth: box.maxWidth + 28,
            child: _chips(signupEmotions, picked: _emotions, spread: true, rows: const [
              [104, 125, 122], [139, 104, 104], [104, 104, 148]]))),
        ];
      case SignupStep.interests:
        return [
          const SizedBox(height: 14),
          // 제목과 부제는 화면 x 59에서 왼쪽 정렬(피그마, 15h)
          Padding(padding: const EdgeInsets.only(left: 33), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('관심 분야를 선택해주세요.',
              style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w400, color: AppColors.black)),
            _note('최대 $signupPickLimit개까지 골라 주세요.', color: _pickNote, size: 13,
              weight: FontWeight.w400, top: 12, height: 1.3),
          ])),
          const SizedBox(height: 27.5),
          // 늘 3칸씩 4줄. 좁은 폭에서도 칸을 줄여 3칸을 맞춘다(15b)
          LayoutBuilder(builder: (context, box) {
            // 칸 폭: 칸 사이 16씩 둘을 빼고 3등분, 최대 102(피그마 배치값 표)
            final width = ((box.maxWidth - 32) / 3).clamp(0.0, 102.0);
            return Center(child: Wrap(spacing: 16, runSpacing: 27 * width / 102, children: [
              for (final label in signupInterests) _gridChip(label, width),
            ]));
          }),
        ];
      case SignupStep.profile:
        return [
          const SizedBox(height: 32),
          Text.rich(const TextSpan(style: TextStyle(fontSize: 25, height: 1.2, fontWeight: FontWeight.w400,
              color: AppColors.black), children: [
            TextSpan(text: '성별과 연령대를\n알려 주세요.'),
            TextSpan(text: ' (선택)', style: TextStyle(fontSize: 20)),
          ])),
          // 피그마처럼 두 줄(15h)
          _note('통계와 추천 참고용이에요.\n개굴이와의 대화와 이야기 카드에는 쓰지 않아요.',
            color: AppColors.grayLight, size: 11, weight: FontWeight.w400, height: 1.2, top: 16),
          const SizedBox(height: 35),
          const Text('성별', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.black)),
          const SizedBox(height: 14.5),
          _chips(signupGenders, single: _gender, onSingle: (v) => setState(() => _gender = v),
            rows: const [[84, 84, 98]]),
          const SizedBox(height: 50),
          const Text('연령대', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.black)),
          const SizedBox(height: 14.5),
          // 연령대는 한 줄에 4개(10대~40대 / 50대·60대 이상·선택 안 함, 15h)
          _chips(signupAgeBands, single: _ageBand, onSingle: (v) => setState(() => _ageBand = v),
            rows: const [[84, 84, 84, 84], [84, 98, 98]]),
        ];
      default:
        return _resultContent(name);
    }
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 함수: _gridChip
  /// 목적: 관심 분야 칸 하나(기본 102×85, 반경 9.5, 누르면 고르기·풀기).
  ///       칸이 좁으면 높이·글씨를 폭에 맞춰 같은 비율로 줄인다.
  /// 인자: label — 분야, width — 칸 폭(최대 102)
  /// 근거: 기획 — 피그마 수정안 3장 "취향 분석 2"
  Widget _gridChip(String label, double width) {
    final on = _interests.contains(label);
    final scale = width / 102; // 피그마 칸(102×85)에 대한 비율
    return Semantics(selected: on, button: true, child: SizedBox(width: width, height: 85 * scale, child: Material(
      color: on ? AppColors.pickFill : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: AppShapes.loginRadius,
        side: BorderSide(color: on ? AppColors.primary : AppColors.chipBorder)),
      child: InkWell(borderRadius: AppShapes.loginRadius, onTap: _busy ? null : () {
        if (!on && _interests.length >= signupPickLimit) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('최대 $signupPickLimit개까지 고를 수 있어요.')));
          return;
        }
        setState(() => on ? _interests.remove(label) : _interests.add(label));
      }, child: Center(child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 16 * scale,
          fontWeight: on ? FontWeight.w500 : FontWeight.w400, color: on ? AppColors.primary : AppColors.black)))))));
  }

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 함수: _summaryText
  /// 목적: 성향 문장을 그린다. 작은따옴표로 감싼 마음 부분('…마음')은 굵게.
  ///       "당신은"으로 시작하면 "당신은"을 따로 한 줄에 둔다(15h S6).
  /// 인자: text — 성향 문장
  Widget _summaryText(String text) {
    final match = RegExp(r"'[^']+'").firstMatch(text); // 굵게 쓸 부분. 없으면 null
    const base = TextStyle(fontSize: 15, height: 1.27, fontWeight: FontWeight.w500, color: _resultInk);
    if (match == null) return Text(text, style: base);
    final lead = text.substring(0, match.start);
    return Text.rich(TextSpan(style: base, children: [
      // "당신은 " 뒤 띄어쓰기를 줄바꿈으로
      TextSpan(text: lead.trimRight() == '당신은' ? '당신은\n' : lead),
      TextSpan(text: match.group(0), style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.black)),
      TextSpan(text: text.substring(match.end)),
    ]));
  }

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 수정: 2026-12-14 03:30 · 박건준
  /// 함수: _tagsFor
  /// 목적: 대표책 카드 태그. 그 책의 주제 태그(서버 `tags`, 15c)를 쓰고,
  ///       비었으면 이번에 고른 관심 분야, 모자라면 요즘 감정에서 최대 3개로
  ///       대신한다(추천의 근거가 된 취향).
  /// 인자: item — 대표책
  /// 근거: 기획 — 피그마 취향 결과 대표책 태그("힐링 · 감성 · 일상", 캡처
  ///       24 오른쪽)
  List<String> _tagsFor(RecommendedBook item) => item.tags.isNotEmpty ? item.tags.take(3).toList()
      : [..._ordered(_interests, signupInterests), ..._ordered(_emotions, signupEmotions)].take(3).toList();

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 함수: _resultContent
  /// 목적: 취향 결과. 위 성향 카드(성향 문장 + 개굴이), 대표책 1권 카드(표지·
  ///       제목·저자·이유·태그), "○○님을 위한 추천 리스트" 선반(나머지 최대
  ///       3권). 4권 미만이면 있는 만큼, 0권이면 "나중에 홈에서 추천받기"
  ///       안내. 추천을 부르는 중에는 취향 분석 중 막대형 로딩
  ///       (`LoadingProgressScene`, 15d)을 보인다.
  /// 인자: name — 닉네임
  /// 근거: 기획 — 피그마 수정안 D4·D13, 3장 "취향 분석 중"·"취향 결과"(캡처
  ///       08·24)
  List<Widget> _resultContent(String name) {
    if (_loadingResult) {
      // 진행 단계가 없어 60초 동안 90%까지 느려지며 차오르고, 결과가 오면
      // 0.4초에 끝까지 채운 뒤 결과로 넘긴다
      return [const SizedBox(height: 150), LoadingProgressScene.waiting(key: const ValueKey('signup-result-waiting'),
        title: '개굴이가 취향을\n살펴보고 있어요', message: '잠시만 기다려 주세요 · · ·',
        done: _resultArrived, onFinished: _finishLoading)];
    }
    final books = _resultFailed ? const <RecommendedBook>[]
        : (_result?.books ?? const <RecommendedBook>[]).take(4).toList();
    final interests = _ordered(_interests, signupInterests);
    return [
      const SizedBox(height: 20),
      // 성향 카드(330×130 x 34.5, 반경 19.5, 그림자 0·3·5·20%). 글은 카드 안
      // x 23.5, 개굴이(92×87)는 카드 안 x 240.5·y 43.5에서 오른쪽 아래(15h S6)
      Padding(padding: const EdgeInsets.only(left: 8.5, right: 11.5), child: Stack(children: [
        Container(width: double.infinity, constraints: const BoxConstraints(minHeight: 130),
          padding: const EdgeInsets.fromLTRB(23.5, 25, 70, 18),
          decoration: BoxDecoration(color: AppColors.resultCard, borderRadius: AppShapes.panelRadius,
            border: Border.all(color: AppColors.cardBorder), boxShadow: AppShapes.liftShadow),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _summaryText(_summary),
            if (interests.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5), child: Text.rich(TextSpan(
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: _resultInk), children: [
                TextSpan(text: interests.join(' · '),
                  style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.black)),
                const TextSpan(text: ' 분야를 추천해 드려요.'),
              ]))),
          ])),
        Positioned(left: 240.5, top: 43.5, child: Image.asset(AppArtwork.signupResultFrog, width: 92,
          height: 87, filterQuality: FilterQuality.medium, excludeFromSemantics: true)),
      ])),
      const SizedBox(height: 31),
      if (books.isEmpty)
        DecoratedBox(decoration: BoxDecoration(color: AppColors.surface, borderRadius: AppShapes.tileRadius,
            border: Border.all(color: AppColors.cardBorder), boxShadow: AppShapes.liftShadow),
          child: const Padding(padding: EdgeInsets.all(18), child: Text(
            '지금은 추천 책을 가져오지 못했어요.\n나중에 홈에서 추천받기로 다시 찾아볼 수 있어요.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.6, color: AppColors.black))))
      else ...[
        // 대표책 카드(330×202, x 33.5)
        Padding(padding: const EdgeInsets.only(left: 7.5, right: 12.5), child: _leadBook(books.first)),
        if (books.length > 1) ...[
          const SizedBox(height: 50),
          // 머리말은 화면 x 20(내용 여백보다 6 왼쪽)
          Transform.translate(offset: const Offset(-6, 0), child: Text.rich(TextSpan(
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.black), children: [
            TextSpan(text: name, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
            const TextSpan(text: ' 님을 위한 추천 리스트'),
          ]))),
          const SizedBox(height: 31.5),
          // 선반은 폭 362(화면 x 20~382)라 내용 여백보다 양옆으로 6씩 넓다
          LayoutBuilder(builder: (context, box) => OverflowBox(fit: OverflowBoxFit.deferToChild,
            minWidth: box.maxWidth + 12, maxWidth: box.maxWidth + 12,
            child: _shelf(books.skip(1).toList()))),
        ],
        const SizedBox(height: 14),
        const Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 9, color: AppColors.grayLight)),
      ],
    ];
  }

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 함수: _leadBook
  /// 목적: "이런 책을 추천해 드려요" 대표책 카드. 누르면 추천 이유 시트.
  ///       카드 안 표지 x 28.5·y 65.5(70×102), 글 x 111.5(15h S6).
  /// 인자: item — 대표책(추천 첫 권)
  Widget _leadBook(RecommendedBook item) => DecoratedBox(
    decoration: const BoxDecoration(borderRadius: AppShapes.tileRadius, boxShadow: AppShapes.liftShadow),
    child: Material(color: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: AppShapes.tileRadius, side: BorderSide(color: AppColors.cardBorder)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: () => _openBook(item), child: Padding(padding: const EdgeInsets.fromLTRB(16.5, 15, 16, 36.5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [
        Icon(Icons.menu_book_rounded, size: 18, color: AppColors.primary), SizedBox(width: 3),
        Text('이런 책을 추천해 드려요', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500,
          color: AppColors.black)),
      ]),
      const SizedBox(height: 26.5),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(left: 12), child: BookCover(title: item.book.title,
          url: item.book.cover, width: 70, aspect: 102 / 70, shadow: const [])),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 2),
          Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13,
            fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 7),
          Text(item.book.author, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9, color: AppColors.grayAuthor)),
          const SizedBox(height: 9.5),
          Text(item.reason, maxLines: 4, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9, height: 1.5, color: AppColors.black)),
          // 태그(42×17, 반경 8.5, 바탕 #EBEFDE, 사이 3)
          if (_tagsFor(item).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 24.5), child: Wrap(spacing: 3,
            runSpacing: 6, key: const ValueKey('signup-lead-tags'), children: [for (final tag in _tagsFor(item)) Container(
              constraints: const BoxConstraints(minWidth: 42, minHeight: 17),
              decoration: const BoxDecoration(color: AppColors.resultCard, borderRadius: AppShapes.radiusPill),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Center(widthFactor: 1, heightFactor: 1,
                child: Text(tag, style: const TextStyle(fontSize: 8, color: AppColors.black))))])),
        ])),
      ]),
    ])))));

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 함수: _shelf
  /// 목적: 흰 선반 위 책 표지(최대 3권)와 그 아래 제목. 책을 누르면 추천
  ///       이유 시트.
  /// 인자: items — 선반 책(대표책을 뺀 나머지)
  /// 근거: 기획 — 피그마 수정안 3장 "취향 결과"(책 그림자 x3 y2 흐림6 20%,
  ///       흰 선반 x0 y7 흐림5 20%, 제목 regular), 15h S6(선반 362×5 x 20,
  ///       표지 70×105 x 47·166·285 = 칸 119의 가운데)
  Widget _shelf(List<RecommendedBook> items) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    // 칸 폭 119(선반 안 x 2.5부터), 표지는 칸 가운데
    Padding(padding: const EdgeInsets.only(left: 2.5), child: Row(
      crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final item in items.take(3)) SizedBox(width: 119, child: Center(child: GestureDetector(
        onTap: () => _openBook(item), child: BookCover(title: item.book.title, url: item.book.cover, width: 70,
          aspect: 1.5, shadow: AppShapes.bookShadow)))),
    ])),
    // 흰 선반(362×5, 반경 2)
    Container(width: 362, height: 5, decoration: const BoxDecoration(color: Colors.white,
      borderRadius: BorderRadius.all(Radius.circular(2)), boxShadow: AppShapes.shelfShadow)),
    const SizedBox(height: 18),
    Padding(padding: const EdgeInsets.only(left: 2.5), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final item in items.take(3)) SizedBox(width: 119, child: Text(item.book.title, maxLines: 2,
        overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, height: 1.4, fontWeight: FontWeight.w400, color: AppColors.black))),
    ])),
  ]);

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: _buttonLabel
  /// 목적: 아래 주 버튼 글.
  String get _buttonLabel {
    if (_busy) return '저장 중…';
    return _step == SignupStep.welcome ? '시작하기' : '다음';
  }

  /// 작성: 2026-12-08 23:50 · 박건준
  /// 수정: 2026-12-15 08:27 · 박건준
  /// 함수: _progress
  /// 목적: 취향 분석 진행선(굵은 `#2F2F2F` 선 + "○○님의 취향 분석에 필요해요."
  ///       + 1/2·2/2).
  /// 인자: name — 닉네임
  ///       index — 지금 칸(1·2)
  /// 근거: 기획 — 피그마 수정안 3장 "취향 분석 1·2", 피그마 배치값 표(15g)
  Widget _progress(String name, int index) => Padding(padding: const EdgeInsets.fromLTRB(36, 50, 36, 0),
    child: Column(children: [
      // 진행선 330×6(바탕 #D9D9D9, 모서리 없음)
      LinearProgressIndicator(value: index / 2, minHeight: 6, color: AppColors.progress,
        backgroundColor: _progressTrack, borderRadius: BorderRadius.zero),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: Text('$name님의 취향 분석에 활용돼요.', style: const TextStyle(fontSize: 13,
          color: AppColors.skip))),
        Text('$index/2', style: const TextStyle(fontSize: 14, color: _stepCount)),
      ]),
    ]));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:10 · 박건준
  /// 함수: build
  /// 목적: 위 막대(뒤로·'개굴책방'·건너뛰기·닫기), 진행선, 단계 내용, 아래 주
  ///       버튼(반경 15, `#98AB78`)을 그린다. 뒤로 가기는 앞 단계로 돌아간다.
  ///       취향 결과의 닫기와 [다음]은 가입을 마치고 홈으로 간다.
  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim().isEmpty ? '독서 친구' : _name.text.trim();
    final progress = _step == SignupStep.emotions ? 1 : _step == SignupStep.interests ? 2 : null;
    final canSkip = _step == SignupStep.emotions || _step == SignupStep.interests || _step == SignupStep.profile;
    // 환영 화면은 < 를 두지 않는다(피그마). Android 뒤로 가기는 앞 단계로 간다
    final canGoBack = !_reconsent && _step > SignupStep.terms && _step != SignupStep.welcome;
    final blocked = _busy || (_step == SignupStep.result && _loadingResult);
    return PopScope(canPop: false, onPopInvokedWithResult: (didPop, _) { if (!didPop) _back(); },
      child: Scaffold(backgroundColor: AppColors.background,
        appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, centerTitle: true,
          automaticallyImplyLeading: false,
          leading: canGoBack ? IconButton(onPressed: _busy ? null : _back, tooltip: '뒤로',
              icon: const Icon(Icons.chevron_left, color: AppColors.black)) : null,
          // 로고 글자는 피그마(y 71.4~88.9)보다 1.9 아래라 2만 올린다(15k)
          title: const AppBarTitle('개굴책방', lift: 2, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600,
            color: AppColors.primary)),
          actions: [
            if (canSkip) TextButton(onPressed: _busy ? null : _skip,
              style: TextButton.styleFrom(foregroundColor: AppColors.skip,
                textStyle: const TextStyle(fontFamily: AppText.fontFamily, fontSize: 13,
                  fontWeight: FontWeight.w400)),
              child: const Text('건너뛰기')),
            if (_step == SignupStep.result) IconButton(onPressed: blocked ? null : _next, tooltip: '닫기',
                icon: const Icon(Icons.close, color: AppColors.black)),
          ]),
        // 아래 버튼은 피그마처럼 화면 아래 32(아래 시스템 여백이 더 크면 그만큼)
        body: SafeArea(bottom: false, child: Column(children: [
          if (progress != null) _progress(name, progress),
          // 성별·연령대는 글·칩이 화면 x 21.5~384.5(연령대 한 줄 4개)라 여백이 좁다
          Expanded(child: ListView(padding: _step == SignupStep.profile
              ? const EdgeInsets.fromLTRB(21.5, 12, 17.5, 24) : const EdgeInsets.fromLTRB(26, 12, 26, 24),
            children: [
            ..._content(),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 18),
              child: Text(_error!, style: const TextStyle(color: AppColors.dangerText))),
          ])),
          Padding(padding: EdgeInsets.fromLTRB(27, 8, 27,
              math.max(32.0, MediaQuery.viewPaddingOf(context).bottom - 2)), child: SizedBox(width: double.infinity,
            child: FilledButton(onPressed: blocked ? null : _next,
              style: FilledButton.styleFrom(backgroundColor: AppColors.softButton, foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.softButton.withValues(alpha: .5),
                disabledForegroundColor: Colors.white, minimumSize: const Size.fromHeight(AppShapes.mainButtonHeight),
                shape: const RoundedRectangleBorder(borderRadius: AppShapes.r15),
                textStyle: const TextStyle(fontFamily: AppText.fontFamily, fontSize: 16,
                  fontWeight: FontWeight.w500)),
              child: Text(_buttonLabel)))),
        ]))));
  }
}
