import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../archive/archive_records.dart';
import '../../app/library_navigation.dart';
import 'monthly_story_card.dart';
import 'monthly_story_data.dart';
import '../conversation/reading_pages.dart';
import '../story/story_image_export.dart';

class MonthlyStoryPage extends StatefulWidget {
  const MonthlyStoryPage({super.key, required this.uid, required this.initialMonth});
  final String uid;
  final DateTime initialMonth;
  @override State<MonthlyStoryPage> createState() => _MonthlyStoryPageState();
}

class _MonthlyStoryPageState extends State<MonthlyStoryPage> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _books, _reviews;
  late final Stream<User?> _auth;
  int _reload = 0;
  bool _opening = false;
  @override void initState() {
    super.initState();
    _auth = FirebaseAuth.instance.authStateChanges();
    _subscribe();
  }
  void _subscribe() {
    final root = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid);
    _books = root.collection('books').snapshots();
    _reviews = root.collection('reviews').snapshots();
  }
  Future<void> _openStory(MonthlyStoryEntry entry) async {
    if (_opening || FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
    _opening = true;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ReviewWorkspace(
        uid: widget.uid, reviewId: entry.story.id,
        initialCoverUrl: entry.group.cover, bookId: entry.group.book?.id)));
    } finally { _opening = false; }
  }
  Future<void> _export(MonthlyStorySummary summary, String? selectedWord) async {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      throw StateError('로그인이 바뀌었어. 기록 보관소에서 다시 열어 줘.');
    }
    await StoryImageExport.save(context, frogAsset: monthlyFrogAsset,
      coverUrls: summary.books.take(5).map((entry) => entry.group.cover),
      card: Padding(padding: const EdgeInsets.fromLTRB(8, 12, 8, 20), child: Column(
        mainAxisSize: MainAxisSize.min, children: [
          Text('${summary.month.year}년 ${summary.month.month}월 · 이달의 단어',
            style: const TextStyle(fontSize: 12, color: monthlyGreen)),
          MonthlyStoryCard(summary: summary, selectedWord: selectedWord),
        ])));
  }
  Widget _notice(String text, {bool retry = false, bool loading = false}) => Scaffold(
    backgroundColor: monthlyPaper,
    appBar: AppBar(backgroundColor: monthlyPaper, surfaceTintColor: Colors.transparent,
      title: const Text('이달의 이야기', style: TextStyle(fontSize: 16)),
      leading: IconButton(tooltip: '기록 보관소로', onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.close, color: monthlyInk))),
    body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        if (loading) const Padding(padding: EdgeInsets.only(bottom: 18),
          child: CircularProgressIndicator(color: monthlyGreen)),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: monthlyInk, height: 1.6)),
        if (retry) TextButton(onPressed: () => setState(() { _reload++; _subscribe(); }),
          child: const Text('다시 불러오기')),
      ]))));

  @override Widget build(BuildContext context) => StoryPageMode(active: true,
    child: StreamBuilder<User?>(stream: _auth, initialData: FirebaseAuth.instance.currentUser,
      builder: (context, auth) {
        if (auth.data?.uid != widget.uid) return _notice('로그인 후 이달의 이야기를 확인해 주세요.');
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(key: ValueKey('monthly-books-$_reload'),
          stream: _books, builder: (context, books) =>
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(key: ValueKey('monthly-reviews-$_reload'),
            stream: _reviews, builder: (context, reviews) {
              if (books.hasError || reviews.hasError) {
                return _notice('이달의 이야기를 불러오지 못했어. 잠시 뒤 다시 열어 줘.', retry: true);
              }
              if (!books.hasData || !reviews.hasData) return _notice('이야기를 모으고 있어…', loading: true);
              final collection = MonthlyStoryCollection.fromDocuments(
                books: books.data!.docs.map((doc) => ArchiveDocument(doc.id, doc.data())).toList(),
                reviews: reviews.data!.docs.map((doc) => ArchiveDocument(doc.id, doc.data())).toList(),
                now: DateTime.now());
              return MonthlyStoryView(key: ValueKey(widget.uid), collection: collection,
                initialMonth: widget.initialMonth, onClose: () => Navigator.pop(context),
                onOpenStory: _openStory, onExport: _export);
            }));
      }));
}

/// Presentation is separate from Firebase so month navigation, large text,
/// selected-word evidence, and saving states can be tested without signing in.
class MonthlyStoryView extends StatefulWidget {
  const MonthlyStoryView({super.key, required this.collection, required this.initialMonth,
    required this.onClose, required this.onOpenStory, required this.onExport});
  final MonthlyStoryCollection collection;
  final DateTime initialMonth;
  final VoidCallback onClose;
  final Future<void> Function(MonthlyStoryEntry entry) onOpenStory;
  final Future<void> Function(MonthlyStorySummary summary, String? word) onExport;
  @override State<MonthlyStoryView> createState() => _MonthlyStoryViewState();
}

class _MonthlyStoryViewState extends State<MonthlyStoryView> {
  late DateTime _month;
  String? _selectedWord;
  bool _saving = false;
  @override void initState() {
    super.initState();
    final now = storyMonth(widget.collection.now);
    _month = storyMonth(widget.initialMonth).isAfter(now) ? now : storyMonth(widget.initialMonth);
  }
  bool get _canGoNext => _month.isBefore(storyMonth(widget.collection.now));
  void _moveMonth(int offset) {
    if (_saving) return;
    final next = DateTime(_month.year, _month.month + offset);
    if (next.isAfter(storyMonth(widget.collection.now))) return;
    setState(() { _month = next; _selectedWord = null; });
  }
  void _showCountingRule() => showModalBottomSheet<void>(context: context,
    backgroundColor: monthlyPaper, showDragHandle: true, useSafeArea: true,
    builder: (_) => const SingleChildScrollView(padding: EdgeInsets.fromLTRB(24, 4, 24, 30),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('이달의 단어는 이렇게 모았어', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: monthlyInk)),
        SizedBox(height: 14),
        Text('책갈피로 저장한 이야기의 대화에서 네가 직접 답한 말만 모았어. '
          '개굴이의 답과 주제 고르기·다른 질문·잘 모르겠어 같은 진행 문구는 세지 않았어.\n\n'
          '‘선택·선택이·선택을’처럼 조사와 일부 활용형을 묶고, 나온 횟수가 많은 단어 다섯 개를 보여줘. '
          '한 답에서 같은 단어를 두 번 말하면 두 번으로 세어. 횟수가 같으면 글자 순서로 보여줘.\n\n'
          '월은 이야기를 처음 시작한 날짜 기준이야. 이전 이야기를 수정해도 그달에 그대로 남아. '
          '‘대화’는 저장한 이야기에서 네가 생각이나 느낌을 답한 횟수야.\n\n'
          '이야기 카드가 세 장 모이면 이달의 이야기를 만들 수 있어.',
          style: TextStyle(fontSize: 13, height: 1.7, color: monthlyInk)),
      ])));

  Future<void> _saveImage(MonthlyStorySummary summary) async {
    if (_saving || !summary.ready) return;
    setState(() => _saving = true);
    try {
      await widget.onExport(summary, summary.word(_selectedWord)?.word);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이달의 이야기를 이미지로 저장했어 📥')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error is StateError ? error.message.toString() : '이미지를 저장하지 못했어. 다시 눌러 줘.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openFromSheet(BuildContext sheetContext, MonthlyStoryEntry entry) async {
    Navigator.pop(sheetContext);
    await widget.onOpenStory(entry);
  }
  void _showStories(MonthlyStorySummary summary) => showModalBottomSheet<void>(
    context: context, backgroundColor: monthlyPaper, showDragHandle: true,
    isScrollControlled: true, useSafeArea: true,
    builder: (sheetContext) => SizedBox(height: MediaQuery.sizeOf(sheetContext).height * .76,
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text('${_month.month}월의 이야기 카드 ${summary.storyCount}장',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: monthlyInk))),
        Expanded(child: ListView.separated(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: summary.entries.length, separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, index) {
            final entry = summary.entries[index];
            return Material(color: Colors.white, borderRadius: BorderRadius.circular(16),
              child: ListTile(key: ValueKey('monthly-story-${entry.story.id}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                title: Text(archiveStoryTitle(entry.story), style: const TextStyle(fontSize: 14,
                  height: 1.5, fontWeight: FontWeight.w600, color: monthlyInk)),
                subtitle: Padding(padding: const EdgeInsets.only(top: 5),
                  child: Text('${entry.bookTitle} · ${entry.date.month}/${entry.date.day}',
                    style: const TextStyle(fontSize: 12, height: 1.5, color: monthlyGreen))),
                trailing: const Icon(Icons.chevron_right, color: monthlyGreen),
                onTap: () => _openFromSheet(sheetContext, entry)));
          })),
      ])));

  void _showEvidence(MonthlyWord word) => showModalBottomSheet<void>(context: context,
    backgroundColor: monthlyPaper, showDragHandle: true, isScrollControlled: true, useSafeArea: true,
    builder: (sheetContext) => SizedBox(height: MediaQuery.sizeOf(sheetContext).height * .76,
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Column(children: [
          Text('‘${word.word}’ · ${word.count}번', style: const TextStyle(fontSize: 18,
            fontWeight: FontWeight.w700, color: monthlyInk)),
          const SizedBox(height: 6),
          const Text('네가 실제로 답한 말이야. 누르면 그 이야기로 갈 수 있어.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.5, color: monthlyGreen)),
        ])),
        Expanded(child: ListView.separated(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: word.evidence.length, separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, index) {
            final evidence = word.evidence[index];
            return Material(color: Colors.white, borderRadius: BorderRadius.circular(16),
              child: InkWell(borderRadius: BorderRadius.circular(16),
                onTap: () => _openFromSheet(sheetContext, evidence.entry),
                child: Padding(padding: const EdgeInsets.all(16), child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('“${evidence.text}”', style: const TextStyle(fontSize: 13, height: 1.7, color: monthlyInk)),
                    const SizedBox(height: 10),
                    Text('${evidence.entry.bookTitle} · ${evidence.entry.date.month}/${evidence.entry.date.day} · ${evidence.occurrences}번',
                      style: const TextStyle(fontSize: 11, height: 1.5, color: monthlyGreen)),
                  ]))));
          })),
      ])));

  @override Widget build(BuildContext context) {
    final summary = widget.collection.month(_month);
    final textScale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1.0, 2.0).toDouble();
    return PopScope(canPop: !_saving, child: Scaffold(backgroundColor: monthlyPaper,
      appBar: AppBar(backgroundColor: monthlyPaper, surfaceTintColor: Colors.transparent,
        toolbarHeight: 64.0 * textScale, titleSpacing: 0, leadingWidth: 48, elevation: 0,
        leading: IconButton(tooltip: '기록 보관소로', onPressed: _saving ? null : widget.onClose,
          icon: const Icon(Icons.close, size: 21, color: monthlyInk)),
        title: Row(children: [
          _monthArrow(Icons.chevron_left, '이전 달', _saving ? null : () => _moveMonth(-1)),
          Expanded(child: Text('${_month.year}년 ${_month.month}월', textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w700, color: monthlyInk))),
          _monthArrow(Icons.chevron_right, '다음 달', !_canGoNext || _saving ? null : () => _moveMonth(1)),
        ]), actions: const [SizedBox(width: 48)]),
      // Keep actions beside the content, with a bounded gap. An Expanded above
      // a pinned footer used to leave a large empty area on taller phones.
      body: SafeArea(top: false, child: SingleChildScrollView(
          key: ValueKey('monthly-${_month.year}-${_month.month}'),
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 32), child: Center(
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 390),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xFFE2E9CB),
                      border: Border.all(color: const Color(0xFF99AA70)), borderRadius: BorderRadius.circular(16)),
                    child: const Text('이달의 단어', style: TextStyle(fontSize: 11, color: monthlyInk))),
                  IconButton(onPressed: _showCountingRule, tooltip: '단어 집계 기준',
                    icon: const Icon(Icons.info_outline, size: 17, color: monthlyGreen)),
                ]),
                if (summary.ready) MonthlyStoryCard(summary: summary, selectedWord: _selectedWord,
                  onSelectWord: (word) => setState(() => _selectedWord = word), onShowEvidence: _showEvidence)
                else Padding(padding: const EdgeInsets.only(top: 14), child: MonthlyStoryWaitingCard(
                  summary: summary, currentMonth: sameStoryMonth(_month, widget.collection.now))),
                const SizedBox(height: 28),
                SizedBox(key: const ValueKey('monthly-story-actions'), width: double.infinity,
                  child: _footer(summary)),
              ])))))));
  }
  Widget _monthArrow(IconData icon, String tooltip, VoidCallback? action) => IconButton(
    tooltip: tooltip, onPressed: action,
    icon: Container(width: 28, height: 28,
      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: monthlyLine)),
      child: Icon(icon, size: 17, color: action == null ? const Color(0xFFD3CEC1) : monthlyInk)));

  Widget _footer(MonthlyStorySummary summary) {
    if (summary.isEmpty) {
      return SizedBox(width: double.infinity, child: _button(
      key: const ValueKey('monthly-empty-next'),
      label: _canGoNext ? '다음 달 이야기 보기 ›' : '기록 보관소로 돌아가기',
      onPressed: _canGoNext ? () => _moveMonth(1) : widget.onClose));
    }
    final cards = _button(key: const ValueKey('monthly-open-cards'), label: '이야기 카드 모아 보기',
      onPressed: _saving ? null : () => _showStories(summary));
    if (!summary.ready) return SizedBox(width: double.infinity, child: cards);
    final save = _button(key: const ValueKey('monthly-export'),
      label: _saving ? '이미지 저장 중…' : '📥 이미지로 저장', primary: true,
      onPressed: _saving ? null : () => _saveImage(summary));
    return LayoutBuilder(builder: (context, bounds) {
      final stack = bounds.maxWidth < 320 || MediaQuery.textScalerOf(context).scale(13) > 17;
      return stack ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min,
        children: [cards, const SizedBox(height: 8), save])
        : Row(children: [Expanded(child: cards), const SizedBox(width: 8), Expanded(child: save)]);
    });
  }
  Widget _button({required Key key, required String label, required VoidCallback? onPressed,
      bool primary = false}) => OutlinedButton(key: key, onPressed: onPressed,
    style: OutlinedButton.styleFrom(backgroundColor: primary ? const Color(0xFFA3AE86) : Colors.white,
      foregroundColor: primary ? Colors.white : monthlyInk, disabledForegroundColor: monthlyGreen,
      minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
      side: BorderSide(color: primary ? Colors.transparent : const Color(0xFFDAD5C8)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    child: Text(label, textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w700)));
}
