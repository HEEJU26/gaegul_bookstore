import 'package:flutter/material.dart';
import '../../core/analytics/app_events.dart';
import 'signup_preferences.dart';
import 'book_recommendation_service.dart';
import '../../core/data/reading_history.dart';
import '../../core/widgets/book_cover.dart';
import '../library/shelf_repository.dart';
import '../../core/design/app_colors.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 16:22 · 박건준
/// 함수: signupError
/// 목적: 가입 정보 저장·읽기 실패를 화면 문구로 바꾼다.
/// 인자: error — 받은 오류
/// 반환: 직접 만든 `StateError`면 그 문구, 그 밖에는 연결·규칙 확인 안내
String signupError(Object error) => error is StateError ? error.message.toString()
  : '가입 정보를 저장하거나 불러오지 못했어요. 인터넷 연결과 Firestore users 규칙을 확인해 주세요.';

/// 작성: 기존 개발팀
/// 클래스: SignupFlow
/// 목적: 가입 절차 화면. 네 단계로 진행한다.
///       0. 환영 인사
///       1. 닉네임 입력
///       2. 책의 의미 고르기(최대 3개)
///       3. 관심 분야 고르기(최대 3개) → 저장 후 첫 추천 화면으로 이동
/// 근거: 기획 — 최종기획서 3장 "가입 후 첫 추천". 12단계에서 약관·연구 보관
///       동의·성별·연령대·튜토리얼이 추가된다
class SignupFlow extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: SignupFlow
  /// 목적: 가입 절차 화면을 만든다.
  /// 인자: uid — 가입하는 사용자 id
  ///       initial — 지난번까지 저장한 가입 정보. 닉네임이 있으면 2단계부터
  ///       onDone — 가입과 첫 추천을 마쳤을 때 부른다
  const SignupFlow({super.key, required this.uid, required this.initial, required this.onDone});
  final String uid;
  final SignupPreferences initial;
  final VoidCallback onDone;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 입력·선택 상태를 가진 `_SignupFlowState`를 만든다.
  @override State<SignupFlow> createState() => _SignupFlowState();
}

/// 작성: 기존 개발팀
/// 클래스: _SignupFlowState
/// 목적: 단계, 닉네임, 고른 항목, 저장 중 여부를 관리한다.
class _SignupFlowState extends State<SignupFlow> {
  /// 닉네임 입력칸
  late final _name = TextEditingController(text: widget.initial.nickname);

  /// 고른 의미 항목
  late final Set<String> _topics = widget.initial.topics.toSet();

  /// 고른 관심 분야
  late final Set<String> _genres = widget.initial.genres.toSet();

  /// 지금 단계(0~3). 닉네임을 이미 저장했으면 2단계에서 시작한다
  late int _step = widget.initial.nickname.isEmpty ? 0 : 2;

  /// 저장 중이면 true. 버튼과 선택을 막는다
  bool _busy = false;

  /// 마지막 오류 문구
  String? _error;

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 닉네임 입력칸을 정리한다.
  @override void dispose() { _name.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _data
  /// 목적: 지금 입력·선택한 값을 가입 정보로 묶는다.
  SignupPreferences get _data => SignupPreferences(nickname: _name.text.trim(), topics: _topics.toList(), genres: _genres.toList());

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 16:17 · 박건준
  /// 함수: _next
  /// 목적: 다음 단계로 넘어간다. 1단계부터는 단계마다 가입 정보를 저장하고,
  ///       마지막 단계는 완료로 저장한 뒤 첫 추천 화면을 연다.
  /// 반환: 없음. 실패하면 `_error`에 문구를 채운다
  Future<void> _next() async {
    if (_busy) return;
    if (_step == 0) { setState(() => _step = 1); return; }
    if (_name.text.trim().length < 2 || _name.text.trim().length > 12) {
      setState(() => _error = '닉네임을 2~12자로 입력해 주세요.'); return;
    }
    FocusScope.of(context).unfocus();
    setState(() { _busy = true; _error = null; });
    try {
      // → 로직 이동: SignupPreferenceStore.save()
      await SignupPreferenceStore.save(widget.uid, _data, complete: _step == 3);
      if (!mounted) return;
      if (_step == 3) {
        // → 로직 이동: AppEvents.signUpCompleted()
        AppEvents.signUpCompleted();
        // → 로직 이동: SignupBookSuggestions()
        await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => SignupBookSuggestions(onDone: widget.onDone, uid: widget.uid)));
      } else { setState(() => _step++); }
    } catch (e) { if (mounted) setState(() => _error = signupError(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 함수: _toggle
  /// 목적: 항목 선택을 켜고 끈다. 이미 3개를 골랐으면 안내만 띄운다.
  /// 인자: value — 누른 항목
  ///       set — 바꿀 선택 모음(의미 항목 또는 관심 분야)
  void _toggle(String value, Set<String> set) {
    if (_busy) return;
    if (!set.contains(value) && set.length == 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('최대 3개까지 선택할 수 있어요.'))); return;
    }
    setState(() { set.contains(value) ? set.remove(value) : set.add(value); });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _frog
  /// 목적: 책 읽는 개굴이 그림. 파일이 없으면 책 아이콘으로 대신한다.
  Widget _frog() => Image.asset('assets/images/frog_reading.png', height: 95,
    errorBuilder: (_, _, _) => const Icon(Icons.auto_stories_outlined, size: 70, color: AppColors.sage));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 단계에 맞는 내용과 다음 버튼을 그린다. 뒤로 가기는 앞 단계로
  ///       돌아간다(0단계에서는 막는다).
  @override Widget build(BuildContext context) => PopScope(canPop: false,
    onPopInvokedWithResult: (didPop, _) { if (!didPop && !_busy && _step > 0) setState(() => _step--); },
    child: Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, centerTitle: true,
        title: Text(_step < 2 ? '개굴책방' : '가입 취향', style: const TextStyle(fontSize: 14, color: AppColors.sage)),
        automaticallyImplyLeading: false,
        leading: _step > 0 ? IconButton(onPressed: _busy ? null : () => setState(() => _step--),
          icon: const Icon(Icons.chevron_left)) : null),
      body: SafeArea(child: Column(children: [
        // 단계별 내용(스크롤)
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(26, 36, 26, 24), children: [
          // 0단계: 환영 인사
          if (_step == 0) ...[
            const SizedBox(height: 50), _frog(), const SizedBox(height: 22),
            const Text('개굴책방에 온 걸 환영해!', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: AppColors.inkBrown)),
            const SizedBox(height: 15),
            const Text('너의 이야기가 차곡차곡 쌓이는 공간.\n개굴이에게 너의 책 취향을 알려 줘.',
              textAlign: TextAlign.center, style: TextStyle(height: 1.7, color: AppColors.inkBrown)),
          // 1단계: 닉네임 입력
          ] else if (_step == 1) ...[
            _frog(), const SizedBox(height: 20),
            const Text('어떤 이름으로 불러 줄까?', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.inkBrown)),
            const SizedBox(height: 30),
            TextField(controller: _name, maxLength: 12, enabled: !_busy,
              textInputAction: TextInputAction.done, onSubmitted: (_) => _next(),
              decoration: const InputDecoration(hintText: '닉네임을 입력해 주세요', helperText: '2~12자 · 나중에 마이페이지에서 수정할 수 있어요.')),
          // 2·3단계: 진행 막대와 항목 고르기
          ] else ...[
            LinearProgressIndicator(value: _step == 2 ? .5 : 1, color: AppColors.sage, backgroundColor: const Color(0xFFE7E5DC)),
            const SizedBox(height: 24),
            Text(_step == 2 ? '책은 ${_name.text.trim()}에게\n어떤 의미인가요?' : '관심 분야를 선택해 주세요.',
              style: const TextStyle(fontSize: 22, height: 1.5, color: AppColors.inkBrown, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text('최대 3개까지 선택해 주세요. 선택하지 않고 넘어가도 괜찮아요.',
              style: TextStyle(fontSize: 12, color: AppColors.inkBrown, height: 1.6)),
            const SizedBox(height: 18), _frog(), const SizedBox(height: 24),
            Wrap(spacing: 10, runSpacing: 14, children: (_step == 2 ? signupTopics : signupGenres).map((label) {
              final set = _step == 2 ? _topics : _genres;
              return FilterChip(label: Text(label), selected: set.contains(label),
                selectedColor: const Color(0xFFE6ECD7), backgroundColor: AppColors.background,
                side: BorderSide(color: set.contains(label) ? AppColors.sage : const Color(0xFFD5D0C3)),
                onSelected: _busy ? null : (_) => _toggle(label, set));
            }).toList()),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 18),
            child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
        ])),
        // 아래 고정: 다음 버튼
        Padding(padding: const EdgeInsets.all(24), child: SizedBox(width: double.infinity,
          child: FilledButton(onPressed: _busy ? null : _next,
            style: FilledButton.styleFrom(backgroundColor: AppColors.sage, minimumSize: const Size.fromHeight(48)),
            child: Text(_busy ? '저장 중…' : _step == 0 ? '개굴이와 시작하기' : _step == 3 ? '내 취향으로 책 추천받기' : '다음')))),
      ]))));
}

/// 작성: 기존 개발팀
/// 클래스: SignupBookSuggestions
/// 목적: 가입 직후 첫 추천 화면. 가입 취향으로 찾은 책을 보여 주고 서재에
///       담게 한다. 닫거나 "개굴책방으로 가기"를 누르면 앱 본 화면으로 간다.
class SignupBookSuggestions extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: SignupBookSuggestions
  /// 목적: 첫 추천 화면을 만든다.
  /// 인자: uid — 책을 담을 사용자 id
  ///       onDone — 화면을 끝낼 때 부른다
  const SignupBookSuggestions({super.key, required this.uid, required this.onDone});
  final String uid;
  final VoidCallback onDone;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 추천 결과와 담기 상태를 가진 `_SignupBookSuggestionsState`를 만든다.
  @override State<SignupBookSuggestions> createState() => _SignupBookSuggestionsState();
}

/// 작성: 기존 개발팀
/// 클래스: _SignupBookSuggestionsState
/// 목적: 추천을 불러오고 책 담기 진행 상태를 관리한다.
class _SignupBookSuggestionsState extends State<SignupBookSuggestions> {
  /// 카카오 검색으로 추천을 만드는 서비스
  final _service = BookRecommendationService();

  /// 추천 결과. 불러오기 전이면 null
  BookRecommendationResult? _result;

  /// 추천을 불러오는 중이면 true
  bool _busy = true;

  /// `_error`: 마지막 오류 문구. `_saving`: 지금 담는 중인 책 id
  String? _error, _saving;

  /// 이 화면에서 서재에 담은 책 id
  final _added = <String>{};

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 화면을 열면 추천을 불러온다.
  @override void initState() { super.initState(); _load(); }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 검색 연결을 닫는다.
  @override void dispose() { _service.close(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _load
  /// 목적: 빈 독서 기록으로 추천을 요청한다. 가입 직후라 읽은 책이 없으므로
  ///       가입 취향 검색어만 쓰인다.
  Future<void> _load() async {
    setState(() { _busy = true; _error = null; });
    try {
      // → 로직 이동: BookRecommendationService.recommend()
      final result = await _service.recommend(const ReadingHistory());
      if (mounted) setState(() => _result = result);
    } catch (_) { if (mounted) setState(() => _error = '추천을 불러오지 못했어요. 다시 시도하거나 홈으로 이동해 주세요.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 함수: _add
  /// 목적: 추천 책을 서재에 등록한다. 한 번에 한 권씩만 담는다.
  /// 인자: item — 담을 추천 책
  Future<void> _add(RecommendedBook item) async {
    if (_saving != null || _added.contains(item.book.id)) return;
    setState(() => _saving = item.book.id);
    try {
      // → 로직 이동: ShelfRepository.register()
      await ShelfRepository().register(widget.uid, item.book);
      if (mounted) setState(() => _added.add(item.book.id));
    } catch (_) { if (mounted) setState(() => _error = '책을 담지 못했어요. 연결을 확인하고 다시 시도해 주세요.'); }
    finally { if (mounted) setState(() => _saving = null); }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 추천 목록과 담기 버튼, 아래 고정 버튼을 그린다. 뒤로 가기는 담는
  ///       중이 아닐 때 `onDone`으로 끝낸다.
  @override Widget build(BuildContext context) => PopScope(canPop: false,
    onPopInvokedWithResult: (didPop, _) { if (!didPop && _saving == null) widget.onDone(); },
    child: Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(automaticallyImplyLeading: false, title: const Text('취향으로 찾은 책'),
        backgroundColor: AppColors.background, actions: [IconButton(onPressed: _saving == null ? widget.onDone : null,
          tooltip: '홈으로', icon: const Icon(Icons.close))]),
      body: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.all(24), children: [
          const Text('처음 만나는 나만의 책 추천', style: TextStyle(fontSize: 20, color: AppColors.inkBrown, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text('가입할 때 알려 준 취향으로 골랐어요. 마음에 드는 책을 서재에 담아 봐요.', style: TextStyle(height: 1.6)),
          if (_busy) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          if (_result?.warning != null) Text(_result!.warning!),
          if (!_busy && (_error != null || _result?.warning != null)) TextButton(onPressed: _load, child: const Text('다시 시도')),
          if (!_busy && _result?.books.isEmpty == true) const Padding(padding: EdgeInsets.all(16),
            child: Text('지금은 추천 도서가 없어요. 홈에서 원하는 책을 검색할 수 있어요.')),
          // 추천 책 한 권: 표지, 제목·저자·추천 이유, 담기 버튼
          for (final item in _result?.books ?? <RecommendedBook>[]) Card(color: AppColors.surface,
            child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                BookCover(title: item.book.title, url: item.book.cover, width: 58), const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.book.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(item.book.author, style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 8), Text(item.reason, style: const TextStyle(fontSize: 12, height: 1.5)),
                ])),
              ]),
              TextButton(onPressed: _saving != null || _added.contains(item.book.id) ? null : () => _add(item),
                child: Text(_added.contains(item.book.id) ? '서재에 담았어요' : _saving == item.book.id ? '담는 중…' : '서재에 담기')),
            ]))),
          // 카카오 책 검색 출처 표시
          const SizedBox(height: 16), const Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 10)),
        ])),
        // 아래 고정: 앱 본 화면으로 가기
        Padding(padding: const EdgeInsets.all(24), child: SizedBox(width: double.infinity,
          child: FilledButton(onPressed: _saving == null ? widget.onDone : null, child: const Text('개굴책방으로 가기')))),
      ])));
}
