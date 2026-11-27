import 'package:flutter/material.dart';
import 'signup_preferences.dart';
import 'book_recommendation_service.dart';
import '../../core/data/reading_history.dart';
import '../../core/widgets/book_cover.dart';
import '../library/shelf_repository.dart';

const _paper = Color(0xFFFAF7F0);
const _sage = Color(0xFF99AA7D);
const _ink = Color(0xFF61533F);

String signupError(Object error) => error is StateError ? error.message.toString()
  : '가입 정보를 저장하거나 불러오지 못했어요. 인터넷 연결과 Firestore readingProfiles 규칙을 확인해 주세요.';

class SignupFlow extends StatefulWidget {
  const SignupFlow({super.key, required this.uid, required this.initial, required this.onDone});
  final String uid;
  final SignupPreferences initial;
  final VoidCallback onDone;
  @override State<SignupFlow> createState() => _SignupFlowState();
}
class _SignupFlowState extends State<SignupFlow> {
  late final _name = TextEditingController(text: widget.initial.nickname);
  late final Set<String> _topics = widget.initial.topics.toSet();
  late final Set<String> _genres = widget.initial.genres.toSet();
  late int _step = widget.initial.nickname.isEmpty ? 0 : 2;
  bool _busy = false;
  String? _error;
  @override void dispose() { _name.dispose(); super.dispose(); }
  SignupPreferences get _data => SignupPreferences(nickname: _name.text.trim(), topics: _topics.toList(), genres: _genres.toList());
  Future<void> _next() async {
    if (_busy) return;
    if (_step == 0) { setState(() => _step = 1); return; }
    if (_name.text.trim().length < 2 || _name.text.trim().length > 12) {
      setState(() => _error = '닉네임을 2~12자로 입력해 주세요.'); return;
    }
    FocusScope.of(context).unfocus();
    setState(() { _busy = true; _error = null; });
    try {
      await SignupPreferenceStore.save(widget.uid, _data, complete: _step == 3);
      if (!mounted) return;
      if (_step == 3) {
        await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => SignupBookSuggestions(onDone: widget.onDone, uid: widget.uid)));
      } else { setState(() => _step++); }
    } catch (e) { if (mounted) setState(() => _error = signupError(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  void _toggle(String value, Set<String> set) {
    if (_busy) return;
    if (!set.contains(value) && set.length == 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('최대 3개까지 선택할 수 있어요.'))); return;
    }
    setState(() { set.contains(value) ? set.remove(value) : set.add(value); });
  }
  Widget _frog() => Image.asset('assets/images/frog_reading.png', height: 95,
    errorBuilder: (_, _, _) => const Icon(Icons.auto_stories_outlined, size: 70, color: _sage));
  @override Widget build(BuildContext context) => PopScope(canPop: false,
    onPopInvokedWithResult: (didPop, _) { if (!didPop && !_busy && _step > 0) setState(() => _step--); },
    child: Scaffold(backgroundColor: _paper,
      appBar: AppBar(backgroundColor: _paper, surfaceTintColor: Colors.transparent, centerTitle: true,
        title: Text(_step < 2 ? '개굴책방' : '가입 취향', style: const TextStyle(fontSize: 14, color: _sage)),
        automaticallyImplyLeading: false,
        leading: _step > 0 ? IconButton(onPressed: _busy ? null : () => setState(() => _step--),
          icon: const Icon(Icons.chevron_left)) : null),
      body: SafeArea(child: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(26, 36, 26, 24), children: [
          if (_step == 0) ...[
            const SizedBox(height: 50), _frog(), const SizedBox(height: 22),
            const Text('개굴책방에 온 걸 환영해!', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: _ink)),
            const SizedBox(height: 15),
            const Text('너의 이야기가 차곡차곡 쌓이는 공간.\n개굴이에게 너의 책 취향을 알려 줘.',
              textAlign: TextAlign.center, style: TextStyle(height: 1.7, color: _ink)),
          ] else if (_step == 1) ...[
            _frog(), const SizedBox(height: 20),
            const Text('어떤 이름으로 불러 줄까?', textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _ink)),
            const SizedBox(height: 30),
            TextField(controller: _name, maxLength: 12, enabled: !_busy,
              textInputAction: TextInputAction.done, onSubmitted: (_) => _next(),
              decoration: const InputDecoration(hintText: '닉네임을 입력해 주세요', helperText: '2~12자 · 나중에 마이페이지에서 수정할 수 있어요.')),
          ] else ...[
            LinearProgressIndicator(value: _step == 2 ? .5 : 1, color: _sage, backgroundColor: const Color(0xFFE7E5DC)),
            const SizedBox(height: 24),
            Text(_step == 2 ? '책은 ${_name.text.trim()}에게\n어떤 의미인가요?' : '관심 분야를 선택해 주세요.',
              style: const TextStyle(fontSize: 22, height: 1.5, color: _ink, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text('최대 3개까지 선택해 주세요. 선택하지 않고 넘어가도 괜찮아요.',
              style: TextStyle(fontSize: 12, color: _ink, height: 1.6)),
            const SizedBox(height: 18), _frog(), const SizedBox(height: 24),
            Wrap(spacing: 10, runSpacing: 14, children: (_step == 2 ? signupTopics : signupGenres).map((label) {
              final set = _step == 2 ? _topics : _genres;
              return FilterChip(label: Text(label), selected: set.contains(label),
                selectedColor: const Color(0xFFE6ECD7), backgroundColor: _paper,
                side: BorderSide(color: set.contains(label) ? _sage : const Color(0xFFD5D0C3)),
                onSelected: _busy ? null : (_) => _toggle(label, set));
            }).toList()),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 18),
            child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
        ])),
        Padding(padding: const EdgeInsets.all(24), child: SizedBox(width: double.infinity,
          child: FilledButton(onPressed: _busy ? null : _next,
            style: FilledButton.styleFrom(backgroundColor: _sage, minimumSize: const Size.fromHeight(48)),
            child: Text(_busy ? '저장 중…' : _step == 0 ? '개굴이와 시작하기' : _step == 3 ? '내 취향으로 책 추천받기' : '다음')))),
      ]))));
}

class SignupBookSuggestions extends StatefulWidget {
  const SignupBookSuggestions({super.key, required this.uid, required this.onDone});
  final String uid;
  final VoidCallback onDone;
  @override State<SignupBookSuggestions> createState() => _SignupBookSuggestionsState();
}
class _SignupBookSuggestionsState extends State<SignupBookSuggestions> {
  final _service = BookRecommendationService();
  BookRecommendationResult? _result;
  bool _busy = true;
  String? _error, _saving;
  final _added = <String>{};
  @override void initState() { super.initState(); _load(); }
  @override void dispose() { _service.close(); super.dispose(); }
  Future<void> _load() async {
    setState(() { _busy = true; _error = null; });
    try {
      final result = await _service.recommend(const ReadingHistory());
      if (mounted) setState(() => _result = result);
    } catch (_) { if (mounted) setState(() => _error = '추천을 불러오지 못했어요. 다시 시도하거나 홈으로 이동해 주세요.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _add(RecommendedBook item) async {
    if (_saving != null || _added.contains(item.book.id)) return;
    setState(() => _saving = item.book.id);
    try {
      await ShelfRepository().register(widget.uid, item.book);
      if (mounted) setState(() => _added.add(item.book.id));
    } catch (_) { if (mounted) setState(() => _error = '책을 담지 못했어요. 연결을 확인하고 다시 시도해 주세요.'); }
    finally { if (mounted) setState(() => _saving = null); }
  }
  @override Widget build(BuildContext context) => PopScope(canPop: false,
    onPopInvokedWithResult: (didPop, _) { if (!didPop && _saving == null) widget.onDone(); },
    child: Scaffold(backgroundColor: _paper,
      appBar: AppBar(automaticallyImplyLeading: false, title: const Text('취향으로 찾은 책'),
        backgroundColor: _paper, actions: [IconButton(onPressed: _saving == null ? widget.onDone : null,
          tooltip: '홈으로', icon: const Icon(Icons.close))]),
      body: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.all(24), children: [
          const Text('처음 만나는 나만의 책 추천', style: TextStyle(fontSize: 20, color: _ink, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text('가입할 때 알려 준 취향으로 골랐어요. 마음에 드는 책을 서재에 담아 봐요.', style: TextStyle(height: 1.6)),
          if (_busy) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          if (_result?.warning != null) Text(_result!.warning!),
          if (!_busy && (_error != null || _result?.warning != null)) TextButton(onPressed: _load, child: const Text('다시 시도')),
          if (!_busy && _result?.books.isEmpty == true) const Padding(padding: EdgeInsets.all(16),
            child: Text('지금은 추천 도서가 없어요. 홈에서 원하는 책을 검색할 수 있어요.')),
          for (final item in _result?.books ?? <RecommendedBook>[]) Card(color: const Color(0xFFFFFDF7),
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
          const SizedBox(height: 16), const Text('도서 정보 제공: Daum 검색 · Kakao', style: TextStyle(fontSize: 10)),
        ])),
        Padding(padding: const EdgeInsets.all(24), child: SizedBox(width: double.infinity,
          child: FilledButton(onPressed: _saving == null ? widget.onDone : null, child: const Text('개굴책방으로 가기')))),
      ])));
}
