import 'conversation_chat.dart';
import 'conversation_kind.dart';
import 'conversation_entry.dart';
import 'conversation_turn.dart';
import 'book_conversation_context.dart';
import 'story_highlight.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'reading_service.dart';
export 'reading_service.dart' show ReadingApi;
import 'my_page.dart';
import 'book_recommendation_page.dart';
import 'reading_history.dart';
import 'reading_history_view.dart';
import 'story_drafting_scene.dart';
import 'story_details.dart';
import 'story_card_style.dart';
import 'story_save_feedback.dart';
import 'library_navigation.dart';
import 'review_repository.dart';
import 'review_version.dart';
import 'reply_reveal.dart';
import 'bookmark_completion.dart';
import 'record_archive.dart';
import 'record_archive_model.dart';
import 'frog_pose_controller.dart';
import 'review_story_view.dart';
import 'gaegul_tone.dart';
import 'tone_picker_sheet.dart';

const _cream = Color(0xFFFCF7EB);
const _brown = Color(0xFF6B553F);
const _green = Color(0xFF94A876);

class ReadingRecordsPage extends StatefulWidget {
  const ReadingRecordsPage({super.key, required this.onLogin, this.onOpenBook});
  final Future<void> Function() onLogin;
  final void Function(String uid, String bookDocumentId)? onOpenBook;
  @override
  State<ReadingRecordsPage> createState() => _ReadingRecordsPageState();
}
class _ReadingRecordsPageState extends State<ReadingRecordsPage> {
  late final Stream<User?> _auth = FirebaseAuth.instance.userChanges();

  void _back() {
    final navigation = LibraryNavigationScope.maybeOf(context);
    if (navigation != null) {
      navigation.open(LibraryDestination.home);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
      stream: _auth, initialData: FirebaseAuth.instance.currentUser,
      builder: (context, auth) {
        final user = auth.data;
        if (user == null) return StoryArchiveView(
            history: const ReadingHistory(), signedIn: false,
            onLogin: () { widget.onLogin(); }, onOpen: (_) {}, onBack: _back);
        return _RecordList(key: ValueKey(user.uid), uid: user.uid,
            displayName: user.displayName ?? '', onBack: _back,
            onOpenBook: widget.onOpenBook);
      });
}
class _RecordList extends StatefulWidget {
  const _RecordList({super.key, required this.uid, required this.displayName,
    required this.onBack, this.onOpenBook});
  final String uid, displayName;
  final VoidCallback onBack;
  final void Function(String uid, String bookDocumentId)? onOpenBook;
  @override
  State<_RecordList> createState() => _RecordListState();
}
class _RecordListState extends State<_RecordList> {
  int _reloadVersion = 0;

  void _open(ArchiveEntry entry) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return;
    final story = entry.story;
    if (story != null) {
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
          ReviewWorkspace(uid: widget.uid, reviewId: story.reviewId,
              initialCoverUrl: entry.cover)));
      return;
    }
    final book = entry.shelfBook;
    if (book != null && widget.onOpenBook != null) {
      widget.onOpenBook!(widget.uid, book.documentId);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('홈에서 이 책을 선택해 이야기를 시작해 주세요.')));
  }

  @override
  Widget build(BuildContext context) => ReadingHistoryView(
      key: ValueKey('${widget.uid}/$_reloadVersion'), uid: widget.uid,
      builder: (context, state) => StoryArchiveView(
        history: state.history, displayName: widget.displayName,
        loading: state.loading,
        error: state.reviewsError == null ? null
            : '이야기를 불러오지 못했어요. ${ReadingApi.error(state.reviewsError!)}',
        notice: state.booksError == null ? null
            : '등록한 책을 불러오지 못했어요. 지금은 저장된 이야기만 표시해요.',
        onRetry: () => setState(() => _reloadVersion++),
        onBack: widget.onBack, onOpen: _open,
      ));
}

class BookEntryPage extends StatefulWidget {
  const BookEntryPage({super.key, required this.uid, this.initialTitle = '', this.initialAuthor = ''});
  final String uid, initialTitle, initialAuthor;
  @override
  State<BookEntryPage> createState() => _BookEntryPageState();
}
class _BookEntryPageState extends State<BookEntryPage> {
  late final _title = TextEditingController(text: widget.initialTitle);
  late final _author = TextEditingController(text: widget.initialAuthor);
  final _form = GlobalKey<FormState>();
  final _reviewId = ReadingApi.id();
  final _requestId = ReadingApi.id();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _pending;
  @override
  void dispose() { _title.dispose(); _author.dispose(); super.dispose(); }
  Future<void> _start() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    _pending ??= {'action': 'start', 'reviewId': _reviewId, 'requestId': _requestId,
      'bookTitle': _title.text.trim(), 'author': _author.text.trim()};
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      await ReadingApi.call(_pending!);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => ReviewWorkspace(uid: widget.uid, reviewId: _reviewId)));
    } catch (e) { if (mounted) setState(() => _error = ReadingApi.error(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: _cream,
    appBar: AppBar(title: const Text('어떤 책을 읽었나요?'), backgroundColor: _cream),
    body: Form(key: _form, autovalidateMode: AutovalidateMode.onUserInteraction, child: ListView(padding: const EdgeInsets.all(24), children: [
      const SizedBox(height: 24), const Icon(Icons.menu_book, size: 70, color: _green),
      const SizedBox(height: 32),
      TextFormField(controller: _title, maxLength: 150, enabled: !_busy && _pending == null,
          decoration: const InputDecoration(labelText: '책 제목', hintText: '읽은 책 제목을 적어 주세요'),
          validator: (v) => v == null || v.trim().isEmpty ? '책 제목을 입력해 주세요.' : null),
      const SizedBox(height: 16),
      TextFormField(controller: _author, maxLength: 100, enabled: !_busy && _pending == null,
          decoration: const InputDecoration(labelText: '저자 (선택)')),
      const SizedBox(height: 28),
      const Text('개굴이는 AI 독서 친구예요. 책 정보와 대화 내용이 Google Gemini로 전송되어 답변과 초안을 만들어요. 대화는 내 계정에 저장돼요. 무료 AI 서비스의 데이터 처리 정책을 확인하고 민감한 개인정보는 입력하지 마세요.', style: TextStyle(fontSize: 12, height: 1.6)),
      const SizedBox(height: 20),
      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
      FilledButton(onPressed: _busy ? null : _start,
          child: Text(_busy ? '책을 준비하고 있어요…' : _pending == null ? '개굴이와 대화 시작' : '같은 요청 다시 시도')),
    ])),
  );
}

class ReviewWorkspace extends StatefulWidget {
  const ReviewWorkspace({super.key, required this.uid, required this.reviewId, this.initialCoverUrl = '', this.bookId, this.previousConversationAt});
  final String uid, reviewId;
  final String initialCoverUrl;
  final String? bookId;
  final DateTime? previousConversationAt;
  @override
  State<ReviewWorkspace> createState() => _ReviewWorkspaceState();
}
class _ReviewWorkspaceState extends State<ReviewWorkspace> {
  bool get _freeConversation => isFreeConversation(widget.reviewId);
  final _reveal = ReplyRevealController();
  final _poses = FrogPoseController();
  bool _loadedOnce = false, _enteredChat = false;
  bool get _showConversationEntry => !_freeConversation && !_enteredChat && !_editing && !_viewing;
  final _answer = TextEditingController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _summary = TextEditingController();
  final _thoughtBefore = TextEditingController();
  final _thoughtAfter = TextEditingController();
  StoryDetails? _storyDetails;
  StoryCardStyle _storyStyle = const StoryCardStyle();
  bool _exportingCard = false;
  int _saveSequence = 0;
  ({String title, String body, String summary, String before, String after,
  List<StoryHighlight> highlights, bool dirty})? _editBefore;
  void _restoreStoryFields() {
    _title.text = _doc!['title'] as String? ?? '';
    _body.text = _doc!['body'] as String? ?? '';
    _highlightBody = _body.text;
    _highlights = StoryHighlight.read(_doc!['highlights'], _body.text);
    _storyDetails = StoryDetails.read(_doc!['storyDetails']);
    _storyStyle = StoryCardStyle.read(_doc!['storyStyle']);
    _summary.text = _storyDetails?.summary ?? storyConversationExcerpt((_doc!['messages'] as List));
    _thoughtBefore.text = _storyDetails?.thoughtBefore ?? '';
    _thoughtAfter.text = _storyDetails?.thoughtAfter ?? '';
    _editBefore = null;
  }
  List<StoryHighlight> _highlights = [];
  String _highlightBody = '';
  Map<String, dynamic>? _doc;
  Map<String, dynamic>? _pending;
  Future<String>? _savedCoverFuture;
  Future<Map<String, dynamic>>? _bookInfoFuture;
  StoryDraftStage _draftStage = StoryDraftStage.collecting;
  BookConversationContext? _conversationContext;
  bool _busy = false, _editing = false, _viewing = false, _dirty = false, _allowPop = false;
  bool _homeAfterSave = false;
  String? _error;
  // 개굴이 타입 (🐸 개굴이 / 💗 말랑개굴 / 🧊 팩트개굴 / 🪞 나라면개굴)
  GaegulTone _tone = GaegulTone.basic;
  bool _tonePickerShown = false;
  @override
  void initState() { super.initState(); _load(); _loadTone(); }
  Future<void> _loadTone() async {
    final saved = await GaegulTone.load();
    if (mounted) setState(() => _tone = saved);
  }
  /// 처음 대화에 들어올 때 한 번만, 개굴이를 고른 적이 없으면 고르기 시트를 띄워요.
  Future<void> _maybePickTone() async {
    if (_tonePickerShown) return;
    _tonePickerShown = true;
    if (await GaegulTone.hasChosen() || !mounted) return;
    await _changeTone();
  }
  Future<void> _changeTone() async {
    final picked = await showTonePicker(context, current: _tone);
    if (picked != null && mounted) setState(() => _tone = picked);
  }
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reveal.setReducedMotion(MediaQuery.disableAnimationsOf(context));
  }
  @override
  void dispose() { _reveal.dispose(); _answer.dispose(); _title.dispose(); _body.dispose(); _summary.dispose(); _thoughtBefore.dispose(); _thoughtAfter.dispose(); super.dispose(); }
  void _showReply(Map<String, dynamic> doc, {required bool animate}) {
    final messages = (doc['messages'] as List).cast<Map>();
    final last = messages.lastWhere((m) => m['role'] == 'assistant');
    _reveal.show(id: [widget.reviewId, doc['createdAt'], messages.length, _enteredChat].join('/'),
        text: last['content'] as String, animate: animate);
  }
  void _celebrateSave(Map<String, dynamic> before, Map<String, dynamic> after,
      Map<String, dynamic> request) {
    if (_freeConversation) return;
    if (!isFirstBookmarkSave(before: before, after: after, request: request)) return;
    LibraryNavigationScope.maybeOf(context)?.completions?.add(BookmarkCompletion(
        uid: widget.uid, reviewId: widget.reviewId, createdAt: after['createdAt'] as Object,
        title: after['bookTitle'] as String, coverUrl: widget.initialCoverUrl));
  }
  Future<void> _load() async {
    setState(() { _busy = true; _error = null; });
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      final snap = await ReadingApi.reviews(widget.uid).doc(widget.reviewId).get(const GetOptions(source: Source.server));
      if (!snap.exists) throw StateError('missing');
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      if (!mounted) return;
      final loaded = snap.data()!;
      if (!_freeConversation && loaded['status'] == 'chat') {
        _conversationContext = await ReadingApi.prepareConversation(uid: widget.uid,
            reviewId: widget.reviewId, review: loaded, bookId: widget.bookId);
        if (!mounted) return;
      }
      _showReply(loaded, animate: (_freeConversation || _enteredChat) && !_loadedOnce && (loaded['messages'] as List).length == 1 &&
          loaded['status'] == 'chat');
      _loadedOnce = true;
      setState(() {
        _doc = snap.data()!;
        _restoreStoryFields();
        _editing = _doc!['status'] != 'chat';
        _viewing = _doc!['status'] != 'chat' && _body.text.trim().isNotEmpty;
        _dirty = false;
      });
      if (_freeConversation && _doc!['status'] == 'chat') {
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _maybePickTone(); });
      }
    } catch (e) { if (mounted) setState(() => _error = ReadingApi.error(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _run(String action, [Map<String, dynamic> fields = const {}]) async {
    if (_busy || _doc == null) return;
    _reveal.finish();
    _pending ??= {'action': action, 'reviewId': widget.reviewId, 'requestId': ReadingApi.id(),
      'revision': _doc!['revision'], 'expectedCreatedAt': _doc!['createdAt'], ...fields};
    var returnHome = false;
    setState(() {
      _busy = true; _error = null;
      if (_pending?['action'] == 'draft') _draftStage = StoryDraftStage.collecting;
    });
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      final pendingAction = _pending!['action'];
      await ReadingApi.call(_pending!, onDraftProgress: (stage) {
        if (mounted && _busy && _pending?['action'] == 'draft') setState(() => _draftStage = stage);
      });
      final snap = await ReadingApi.reviews(widget.uid).doc(widget.reviewId).get(const GetOptions(source: Source.server));
      if (!snap.exists) throw StateError('missing');
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      ReviewVersion.fromMap(_doc!).requireSameCreation(snap.data());
      if (!mounted) return;
      final savedCompleted = storyBookmarkAcknowledged(_pending, snap.data());
      if (pendingAction == 'save' && _pending!['status'] == 'completed' && !savedCompleted) {
        throw StateError('저장 후 기록이 다른 화면에서 바뀌었어요. 저장된 기록을 다시 불러와 확인해 주세요.');
      }
      returnHome = savedCompleted && snap.data()!['status'] == 'completed' && _homeAfterSave;
      _celebrateSave(_doc!, snap.data()!, _pending!);
      _showReply(snap.data()!, animate: pendingAction == 'chat');
      setState(() {
        _doc = snap.data()!;
        _restoreStoryFields();
        if (savedCompleted) _saveSequence++;
        _editing = pendingAction != 'chat';
        _viewing = pendingAction != 'chat' && _body.text.trim().isNotEmpty;
        _dirty = false;
        if (pendingAction == 'chat' || savedCompleted) _answer.clear();
        _pending = null;
        _homeAfterSave = false;
      });
      if (pendingAction == 'save' && _doc!['status'] == 'draft') {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('초안을 저장했어요.')));
      }
    } catch (e) {
      if (mounted) setState(() {
        _error = _pending?['action'] == 'chat' ? ReadingApi.conversationError(e) : ReadingApi.error(e);
        if (!ReadingApi.canRetry(e)) {
          _pending = null;
          _homeAfterSave = false;
        }
      });
    }
    finally { if (mounted) setState(() => _busy = false); }
    if (mounted && returnHome) await _navigateTo(LibraryDestination.home);
  }
  Future<bool> _confirm(String message) async => await showDialog<bool>(context: context,
      builder: (ctx) => AlertDialog(title: const Text('잠깐만요'), content: Text(message), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('계속')),
      ])) ?? false;
  Future<void> _recoverAfterFailure() async {
    if (_busy) return;
    if (_dirty && !await _confirm('저장 전 수정 내용을 버리고 서버에 저장된 기록을 다시 불러올까요?')) return;
    if (!mounted) return;
    final pending = _pending;
    final before = _doc;
    await _load();
    if (!mounted || _error != null) return;
    if (pending != null && before != null) _celebrateSave(before, _doc!, pending);
    setState(() {
      if (storyBookmarkAcknowledged(pending, _doc)) _saveSequence++;
      if (pending != null && _doc?['lastRequestId'] == pending['requestId'] && pending['action'] == 'chat') {
        _answer.clear();
      }
      _pending = null;
      _homeAfterSave = false;
    });
  }
  Future<void> _leave() async {
    if (_busy || _exportingCard) return;
    if ((_dirty || _answer.text.trim().isNotEmpty || _pending != null) &&
        !await _confirm('저장하거나 전송하지 않은 내용은 사라질 수 있어요. 목록으로 돌아갈까요?')) return;
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context); });
  }
  Future<void> _switchToChat() async {
    if (_dirty && !await _confirm('아직 저장하지 않은 수정 내용이 있어요. 수정을 버리고 대화로 돌아갈까요?')) return;
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _restoreStoryFields();
      _dirty = false;
      _editing = false;
      _viewing = false;
      _enteredChat = true;
    });
  }
  Future<void> _draft() async {
    if (_busy || _pending != null || _doc == null) return;
    if (!hasConversationReply((_doc!['messages'] as List).cast<Map>())) {
      setState(() => _error = '생각이나 느낌을 먼저 들려주면, 그 대화로 이야기를 만들어 줄게요.');
      return;
    }
    if (_answer.text.trim().isNotEmpty) {
      setState(() => _error = '입력 중인 답변을 먼저 보내거나 지운 뒤 정리해 주세요.');
      return;
    }
    if (_body.text.isNotEmpty && !await _confirm('새 초안으로 기존 본문을 바꿀까요?')) return;
    if (mounted) {
      FocusScope.of(context).unfocus();
      await _run('draft');
    }
  }
  void _editStory() {
    if (_busy || _pending != null || _exportingCard) return;
    FocusScope.of(context).unfocus();
    _editBefore = (title: _title.text, body: _body.text, summary: _summary.text,
    before: _thoughtBefore.text, after: _thoughtAfter.text,
    highlights: List<StoryHighlight>.of(_highlights), dirty: _dirty);
    setState(() { _editing = true; _viewing = false; _saveSequence = 0; _error = null; });
  }
  Future<void> _cancelEdit() async {
    if (_busy || _pending != null) return;
    final snapshot = _editBefore;
    if (snapshot != null && (_title.text != snapshot.title || _body.text != snapshot.body ||
        _summary.text != snapshot.summary || _thoughtBefore.text != snapshot.before ||
        _thoughtAfter.text != snapshot.after) &&
        !await _confirm('이번 수정을 취소하고 카드로 돌아갈까요?')) return;
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      if (snapshot != null) {
        _title.text = snapshot.title; _body.text = snapshot.body;
        _summary.text = snapshot.summary; _thoughtBefore.text = snapshot.before;
        _thoughtAfter.text = snapshot.after; _highlights = snapshot.highlights;
        _highlightBody = snapshot.body; _dirty = snapshot.dirty;
      }
      _editBefore = null; _viewing = true; _error = null;
    });
  }
  void _finishEdit() {
    if (_busy || _pending != null) return;
    final summary = _summary.text.trim();
    final before = _thoughtBefore.text.trim(), after = _thoughtAfter.text.trim();
    if (_title.text.trim().isEmpty || _title.text.trim().length > 150 ||
        _body.text.trim().isEmpty || _body.text.trim().length > 12000 ||
        summary.isEmpty || summary.length > 500 || before.length > 160 || after.length > 160 ||
        before.isEmpty != after.isEmpty) {
      setState(() => _error = '제목·내 말·본문을 확인해 주세요. 달라진 생각은 처음과 지금을 함께 쓰거나 둘 다 비워 주세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _storyDetails = StoryDetails(summary: summary,
          comment: _storyDetails?.comment ?? legacyStoryComment(widget.reviewId),
          frogIndex: _storyDetails?.frogIndex ?? legacyStoryFrogIndex(widget.reviewId),
          thoughtBefore: before, thoughtAfter: after);
      _editBefore = null; _viewing = true; _dirty = true; _error = null;
    });
  }
  void _save(bool completed, {bool goHome = false}) {
    if (_busy || _pending != null) return;
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      setState(() => _error = _freeConversation
          ? '이야기 제목과 본문을 입력해 주세요.' : '독후감 제목과 본문을 입력해 주세요.'); return;
    }
    _homeAfterSave = completed && goHome;
    FocusScope.of(context).unfocus();
    _run('save', {'title': _title.text.trim(), 'body': _body.text.trim(),
      'highlights': StoryHighlight.trimmed(_highlights, _body.text).map((h) => h.toMap()).toList(),
      'storyStyle': _storyStyle.toMap(),
      if (_storyDetails != null) 'storyDetails': _storyDetails!.toMap(),
      'status': completed ? 'completed' : 'draft'});
  }
  Future<void> _navigateTo(LibraryDestination destination) async {
    if (!mounted || _busy || _exportingCard) return;
    FocusScope.of(context).unfocus();
    if (_dirty && !await _confirm('저장하지 않은 강조 또는 수정 내용을 버리고 이동할까요?')) return;
    if (!mounted) return;
    final navigation = LibraryNavigationScope.maybeOf(context);
    setState(() => _allowPop = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (navigation != null) {
      navigation.open(destination);
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }
  Future<void> _deleteReview() async {
    if (_busy || _pending != null || _doc == null) return;
    late final ReviewVersion version;
    try {
      version = ReviewVersion.fromMap(_doc!);
    } catch (e) {
      setState(() => _error = ReadingApi.error(e));
      return;
    }
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) =>
        AlertDialog(backgroundColor: _cream,
            title: Text(_freeConversation ? '이 이야기를 삭제할까요?' : '이 독후감을 삭제할까요?'),
            content: Text(_freeConversation
                ? '이야기와 이 기록의 대화가 함께 삭제돼요.\n\n삭제한 기록은 되돌릴 수 없어요.'
                : '독후감과 이 기록의 대화가 함께 삭제돼요.\n'
                '서재에 등록한 책은 남아 있어요.\n\n삭제한 기록은 되돌릴 수 없어요.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('취소')),
              TextButton(onPressed: () => Navigator.pop(dialogContext, true),
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFFB45745)),
                  child: const Text('삭제하기')),
            ])) ?? false;
    if (!accepted || !mounted) return;
    setState(() { _busy = true; _error = null; });
    var deleted = false;
    try {
      await ReviewRepository().delete(uid: widget.uid, reviewId: widget.reviewId, expected: version);
      ReadingApi.clearReviewCache(widget.uid, widget.reviewId);
      if (!mounted) return;
      LibraryNavigationScope.maybeOf(context)?.completions?.removeReview(widget.uid, widget.reviewId);
      deleted = true;
      _dirty = false;
      _answer.clear();
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_freeConversation
              ? '이야기를 삭제했어요.' : '독후감을 삭제했어요. 서재의 책은 그대로 있어요.')));
    } catch (e) {
      if (mounted) setState(() => _error = ReadingApi.error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && deleted) await _navigateTo(LibraryDestination.records);
  }
  void _history() {
    final messages = (_doc!['messages'] as List).cast<Map>();
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
        backgroundColor: _cream, builder: (_) => SafeArea(child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .65,
          child: ListView.builder(padding: const EdgeInsets.all(20), itemCount: messages.length,
            itemBuilder: (_, i) => Padding(padding: const EdgeInsets.only(bottom: 18), child: Text(
                '${messages[i]['role'] == 'user' ? '나' : '개굴이'}\n${messages[i]['content']}', style: const TextStyle(height: 1.6))),
          ),
        )));
  }
  @override
  Widget build(BuildContext context) {
    final blocked = _busy || _pending != null || _exportingCard;
    final organizing = _busy && _pending?['action'] == 'draft';
    final background = _viewing || _editing ? storyBackground : conversationPaper;
    final cardScale = storyLayoutScale(MediaQuery.sizeOf(context).width);
    final inlineChatError = !_viewing && !_editing && !_showConversationEntry &&
        _pending?['action'] == 'chat';
    return StoryPageMode(active: organizing || _viewing || _editing,
        child: PopScope(canPop: _allowPop,
            onPopInvokedWithResult: (didPop, result) { if (!didPop) _leave(); },
            child: Scaffold(backgroundColor: background,
              resizeToAvoidBottomInset: true,
              appBar: organizing ? null : AppBar(backgroundColor: background, surfaceTintColor: Colors.transparent,
                  elevation: 0, scrolledUnderElevation: 0,
                  centerTitle: true,
                  foregroundColor: _editing || _viewing ? const Color(0xFF38382F) : _brown,
                  leadingWidth: _editing || _viewing ? 40 * cardScale : null,
                  leading: IconButton(onPressed: _busy ? null : _leave,
                      icon: Icon(Icons.chevron_left, size: _editing || _viewing ? 24 * cardScale : 24)),
                  toolbarHeight: _editing || _viewing ? 60 * cardScale : 54,
                  shape: _showConversationEntry || _editing || _viewing ? null : const Border(bottom: BorderSide(color: Color(0xFFE6DFCE))),
                  title: !_editing && !_viewing
                      ? Text(_showConversationEntry ? '책 이야기' : _freeConversation ? '개굴이와 대화' : '이야기 나누기',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF393B34)))
                      : Text('나의 이야기', style: TextStyle(fontSize: 15 * cardScale, color: const Color(0xFF87925F))),
                  actions: [
                    if (_doc != null && !_showConversationEntry && !_viewing) PopupMenuButton<String>(enabled: !blocked, tooltip: '기록 메뉴',
                        onSelected: (value) { if (value == 'delete') _deleteReview(); else if (value == 'history') _history(); else if (value == 'tone') _changeTone(); },
                        itemBuilder: (_) => [
                          if (!_editing && !_viewing) PopupMenuItem(value: 'tone', child: Text('${_tone.emoji} 개굴이 바꾸기')),
                          if (_editing || _viewing) const PopupMenuItem(value: 'history', child: Text('이전 대화 보기')),
                          PopupMenuItem(value: 'delete',
                              child: Text(_freeConversation ? '이야기 삭제' : '독후감 삭제',
                                  style: const TextStyle(color: Color(0xFFB45745))))]),
                  ]),
              body: _doc == null
                  ? Center(child: _error == null ? Column(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/images/frog_reading.png', width: 100, height: 100,
                    errorBuilder: (_, __, ___) => const Icon(Icons.menu_book, size: 60, color: _green)),
                const SizedBox(height: 16),
                const Text('책과 대화를 준비하고 있어…', style: TextStyle(color: _brown)),
                const SizedBox(height: 16), const CircularProgressIndicator(color: _green),
              ]) : Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: _brown))),
                TextButton(onPressed: _load, child: const Text('다시 불러오기'))]))
                  : SafeArea(top: organizing, child: LayoutBuilder(builder: (context, bounds) => Column(children: [
                if (_busy && !organizing) const LinearProgressIndicator(minHeight: 3, color: _green),
                if (_error != null && !inlineChatError) ConstrainedBox(constraints: BoxConstraints(maxHeight: bounds.maxHeight * .42),
                    child: SingleChildScrollView(child: Container(width: double.infinity, color: _cream,
                        padding: const EdgeInsets.all(12), child: Column(children: [
                          Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                          Wrap(alignment: WrapAlignment.center, children: [
                            if (_pending != null) TextButton(onPressed: _busy ? null : () => _run(_pending!['action'] as String), child: Text(_pending?['action'] == 'chat' ? '다시 보내기' : '같은 요청 다시 시도')),
                            TextButton(onPressed: _busy ? null : _recoverAfterFailure, child: const Text('저장된 기록 다시 불러오기')),
                          ]),
                        ])))),
                Expanded(child: organizing ? StoryDraftingScene(stage: _draftStage)
                    : _viewing ? _savedReview(blocked) : _editing ? _editor(blocked)
                    : _showConversationEntry ? _conversationEntry(blocked) : _chat(blocked)),
              ]))),
            )));
  }
  Widget _conversationEntry(bool blocked) => FutureBuilder<Map<String, dynamic>>(
      future: _bookInfoFuture ??= _bookInfo(),
      builder: (context, snapshot) {
        final book = snapshot.data ?? const <String, dynamic>{};
        final messages = (_doc!['messages'] as List).cast<Map>();
        // A chat's updatedAt is its last saved reply. Completed-story edits are
        // deliberately not presented as a new conversation date.
        final last = messages.any(isConversationMaterial) && _doc!['status'] == 'chat'
            ? _bookDate(_doc!['updatedAt']) : widget.previousConversationAt;
        return ConversationEntry(bookTitle: readingText(_doc!['bookTitle']),
            coverUrl: widget.initialCoverUrl.isNotEmpty ? widget.initialCoverUrl : readingText(book['cover']),
            readingStatus: readingText(book['status']), lastTalkAt: last,
            blocked: blocked, onEnter: _enterConversation);
      });

  void _enterConversation() {
    if (_busy || _pending != null || _doc == null || _enteredChat) return;
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      setState(() => _error = '로그인 계정이 바뀌었어. 홈에서 다시 열어 줘.');
      return;
    }
    setState(() => _enteredChat = true);
    _showReply(_doc!, animate: (_doc!['messages'] as List).length == 1);
    _maybePickTone();
  }

  Widget _chat(bool blocked) {
    final messages = (_doc!['messages'] as List).cast<Map>();
    return FutureBuilder<Map<String, dynamic>>(
        future: _bookInfoFuture ??= _bookInfo(),
        builder: (context, snapshot) {
          final book = snapshot.data ?? const <String, dynamic>{};
          final cover = readingText(book['cover']);
          return Column(children: [
            _toneBar(blocked),
            Expanded(child: ConversationChat(messages: messages, controller: _answer, reveal: _reveal, poses: _poses,
                blocked: blocked, thinking: _busy && _pending?['action'] == 'chat', freeConversation: _freeConversation,
                pendingText: _pending?['action'] == 'chat' ? _pending!['message'] as String? : null,
                failed: _error != null && !_busy,
                failureText: _error ?? '',
                onRetry: _pending?['action'] == 'chat' ? () => _run('chat') : null,
                bookNotice: _conversationContext?.notice ?? '', onRetryBook: _refreshBookContext,
                onChoice: _sendChoice, onContinue: _continueConversation,
                bookCompleted: book['status'] == 'completed',
                bookTitle: readingText(_doc!['bookTitle']), author: readingText(_doc!['author']),
                publisher: readingText(book['publisher']),
                coverUrl: widget.initialCoverUrl.isNotEmpty ? widget.initialCoverUrl : cover,
                registeredAt: _bookDate(book['registeredAt']),
                completedAt: book['status'] == 'completed' ? _bookDate(book['completedAt']) : null,
                conversationStartedAt: _bookDate(_doc!['createdAt']),
                onSend: () => _run('chat', {'message': _answer.text.trim()}),
                onTopic: _differentQuestion, onDraft: _draft)),
          ]);
        });
  }

  /// 채팅 위 얇은 띠: 지금 어떤 개굴이랑 이야기 중인지 + 바꾸기
  Widget _toneBar(bool blocked) => Material(
    color: _tone.bg,
    child: InkWell(
      onTap: blocked ? null : _changeTone,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(children: [
          Text(_tone.emoji, style: const TextStyle(fontSize: 15)),
          const SizedBox(width: 6),
          Expanded(child: Text('${_tone.withRang} 이야기 중',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _tone.fg))),
          Text('바꾸기 ›', style: TextStyle(fontSize: 12, color: _tone.fg)),
        ]),
      ),
    ),
  );

  DateTime? _bookDate(Object? value) => value is Timestamp ? value.toDate().toLocal()
      : value is DateTime ? value.toLocal() : null;

  Future<Map<String, dynamic>> _bookInfo() async {
    if (_freeConversation || FirebaseAuth.instance.currentUser?.uid != widget.uid) return {};
    try {
      final books = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid).collection('books');
      Map<String, dynamic>? data;
      final messages = _doc?['messages'];
      final first = messages is List && messages.isNotEmpty && messages.first is Map ? messages.first as Map : const {};
      final linkedId = widget.bookId ?? (first['bookDocumentId'] is String ? first['bookDocumentId'] as String : null);
      if (linkedId != null && linkedId.isNotEmpty && !linkedId.contains('/')) {
        final book = await books.doc(linkedId).get().timeout(const Duration(seconds: 10));
        data = book.data();
      } else {
        final matches = await books.where('reviewId', isEqualTo: widget.reviewId).limit(2)
            .get().timeout(const Duration(seconds: 10));
        if (matches.docs.length == 1) data = matches.docs.single.data();
      }
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return {};
      return data ?? {};
    } catch (_) {
      // Optional header data must never block chat or require bookNotes access.
      return {};
    }
  }

  Future<void> _refreshBookContext() async {
    if (_busy || _doc == null || _freeConversation || _pending != null) return;
    setState(() => _busy = true);
    try {
      final context = await ReadingApi.prepareConversation(uid: widget.uid,
          reviewId: widget.reviewId, review: _doc!, bookId: widget.bookId, refresh: true);
      if (mounted) setState(() => _conversationContext = context);
    } catch (e) {
      if (mounted) setState(() => _error = ReadingApi.error(e));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _sendChoice(int index) async {
    if (_busy || _pending != null || _doc == null || _answer.text.trim().isNotEmpty) return;
    final messages = (_doc!['messages'] as List).cast<Map>();
    final last = messages.lastWhere((message) => message['role'] == 'assistant');
    final choices = conversationChoices(last);
    if (index < 0 || index >= choices.length) return;
    await _run('chat', {'message': choices[index].value, 'choiceIndex': index});
  }

  Future<void> _continueConversation() async {
    if (_answer.text.trim().isNotEmpty) {
      setState(() => _error = '입력 중인 답변을 먼저 보내 줘.');
      return;
    }
    await _run('chat', {'message': conversationContinueRequest});
  }

  Future<void> _differentQuestion() async {
    if (_answer.text.trim().isNotEmpty &&
        !await _confirm('입력 중인 답변을 보내지 않고 다른 질문을 받아볼까요?')) return;
    if (!mounted) return;
    await _run('chat', {'message': conversationQuestionRequest});
  }

  Widget _editor(bool blocked) => ReviewStoryEditor(
      bookTitle: _doc!['bookTitle'] as String, author: _doc!['author'] as String? ?? '',
      titleController: _title, bodyController: _body, summaryController: _summary,
      beforeController: _thoughtBefore, afterController: _thoughtAfter, blocked: blocked,
      onChanged: () {
        _dirty = true;
        if (_body.text != _highlightBody) {
          if (_highlights.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('본문을 수정해서 기존 강조를 초기화했어요. 카드에서 다시 표시해 주세요.')));
          _highlights = []; _highlightBody = _body.text;
        }
      }, onBack: _cancelEdit, onDone: _finishEdit);

  Future<String> _savedCover() async {
    if (_freeConversation) return '';
    if (widget.initialCoverUrl.isNotEmpty) return widget.initialCoverUrl;
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return '';
    final book = await (_bookInfoFuture ??= _bookInfo());
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return '';
    return readingText(book['cover']);
  }

  Widget _savedReview(bool blocked) => FutureBuilder<String>(
      future: _savedCoverFuture ??= _savedCover(), initialData: widget.initialCoverUrl,
      builder: (context, cover) => ReviewStoryView(
          bookTitle: _doc!['bookTitle'] as String? ?? '나의 책',
          author: _doc!['author'] as String? ?? '',
          highlights: _highlights,
          onHighlightsChanged: (marks) => setState(() { _highlights = marks; _dirty = true; }),
          hasUnsavedHighlights: _dirty, saveSequence: _saveSequence,
          title: _title.text, body: _body.text, coverUrl: cover.data ?? '',
          storyId: widget.reviewId,
          storyDetails: _storyDetails, style: _storyStyle,
          onStyleChanged: (style) => setState(() { _storyStyle = style; _dirty = true; }),
          onExportingChanged: (exporting) => setState(() => _exportingCard = exporting),
          messages: (_doc!['messages'] as List).cast<Map>(),
          completed: _doc!['status'] == 'completed', blocked: blocked,
          onEdit: _editStory, onChat: _switchToChat,
          onSave: () => _save(true), onSaveAndHome: () => _save(true, goHome: true),
          onHome: () => _navigateTo(LibraryDestination.home),
          onRecords: () => _navigateTo(LibraryDestination.stories), onDelete: _deleteReview));

}

/// 마이페이지도 같은 저장소에서 작성 완료한 독후감을 읽습니다.
class ReadingMyPage extends StatefulWidget {
  const ReadingMyPage({super.key, required this.uid, required this.onBack, required this.onLogin,
    required this.onLogout, required this.onAllStories});
  final String? uid;
  final VoidCallback onBack, onAllStories;
  final Future<void> Function() onLogin, onLogout;
  @override
  State<ReadingMyPage> createState() => _ReadingMyPageState();
}
class _ReadingMyPageState extends State<ReadingMyPage> {
  @override
  Widget build(BuildContext context) {
    if (widget.uid == null) return _page(context, const ReadingHistoryState(history: ReadingHistory()));
    return ReadingHistoryView(key: ValueKey(widget.uid), uid: widget.uid!, builder: _page);
  }

  Widget _page(BuildContext context, ReadingHistoryState state) {
    final saved = state.history.saved;
    final error = state.reviewsError != null ? '독후감 목록을 불러오지 못했어요. ${ReadingApi.error(state.reviewsError!)}'
        : state.booksError != null ? '책 표지를 불러오지 못했어요. ${ReadingApi.error(state.booksError!)}' : null;
    return MyPage(onBack: widget.onBack, onLogin: widget.onLogin, onLogout: widget.onLogout,
      onAllStories: widget.onAllStories,
      reviewCount: state.reviewsLoading || state.reviewsError != null || widget.uid == null ? null : saved.length,
      // Recommendation seeds also contain unfinished books with saved stories.
      // The profile's completed-book total must use the explicit shelf status.
      completedBooks: widget.uid == null || state.booksLoading || state.booksError != null ? null
          : state.history.books.where((book) => book.completed)
          .map((book) => book.book.id.isEmpty ? book.documentId : book.book.id).toSet().length,
      storiesLoading: state.reviewsLoading, recordsError: error,
      recommendationsLoading: state.loading,
      onRecommendations: () {
        if (widget.uid == null) { widget.onLogin(); return; }
        if (state.hasError) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('독서 기록을 불러오지 못했어요. 연결을 확인한 뒤 다시 열어 주세요.')));
          return;
        }
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
            BookRecommendationPage(uid: widget.uid!, history: state.history)));
      },
      stories: saved.map((story) => MyBookStory(title: story.bookTitle, coverUrl: story.coverUrl,
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
              ReviewWorkspace(uid: widget.uid!, reviewId: story.reviewId, initialCoverUrl: story.coverUrl))))).toList(),
    );
  }
}