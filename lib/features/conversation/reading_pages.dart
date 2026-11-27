import 'conversation_chat.dart';
import 'conversation_kind.dart';
import 'conversation_entry.dart';
import 'conversation_turn.dart';
import 'book_conversation_context.dart';
import '../story/story_highlight.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'reading_service.dart';
export 'reading_service.dart' show ReadingApi;
import '../profile/my_page.dart';
import '../recommendation/book_recommendation_page.dart';
import '../../core/data/reading_history.dart';
import '../../core/data/reading_history_view.dart';
import '../story/story_drafting_scene.dart';
import '../story/story_details.dart';
import '../../core/design/story_card_style.dart';
import '../story/story_save_feedback.dart';
import '../../app/library_navigation.dart';
import '../story/review_repository.dart';
import '../story/review_version.dart';
import 'reply_reveal.dart';
import '../../app/bookmark_completion.dart';
import 'frog_pose_controller.dart';
import '../story/review_story_view.dart';
import 'gaegul_tone.dart';
import 'tone_picker_sheet.dart';

/// 작성: 기존 개발팀
/// 변수: _cream, _brown, _green
/// 목적: 대화 작업 화면 색.
const _cream = Color(0xFFFCF7EB); // 바탕(오류·창)
const _brown = Color(0xFF6B553F); // 글자
const _green = Color(0xFF94A876); // 강조

/// 작성: 기존 개발팀
/// 클래스: ReviewWorkspace
/// 목적: 대화·이야기 작업 화면. 이야기 문서 하나의 상태에 따라 아래 중 하나를
///       보여 준다.
///       - 책 이야기 입구(`ConversationEntry`)
///       - 개굴이 대화(`ConversationChat`)
///       - 초안 만드는 연출(`StoryDraftingScene`)
///       - 이야기 카드 보기(`ReviewStoryView`)
///       - 이야기 편집(`ReviewStoryEditor`)
///       요청은 `ReadingApi.call`로 보내고, 저장 뒤 서버 문서를 다시 읽어
///       화면을 맞춘다.
class ReviewWorkspace extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ReviewWorkspace
  /// 목적: 작업 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       reviewId — 이야기 id
  ///       initialCoverUrl — 처음 보일 표지 주소
  ///       bookId — 서재 책 문서 id. 모르면 null
  ///       previousConversationAt — 마지막으로 감상을 나눈 시각. 입구에 보인다
  const ReviewWorkspace({super.key, required this.uid, required this.reviewId, this.initialCoverUrl = '', this.bookId, this.previousConversationAt});
  final String uid, reviewId;
  final String initialCoverUrl;
  final String? bookId;
  final DateTime? previousConversationAt;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 이야기 작업 상태를 가진 `_ReviewWorkspaceState`를 만든다.
  @override
  State<ReviewWorkspace> createState() => _ReviewWorkspaceState();
}

/// 작성: 기존 개발팀
/// 클래스: _ReviewWorkspaceState
/// 목적: 이야기 문서, 입력·편집 글, 보낼 요청, 화면 단계(입구·대화·보기·
///       편집), 성격을 관리한다.
class _ReviewWorkspaceState extends State<ReviewWorkspace> {
  /// 작성: 기존 개발팀
  /// 함수: _freeConversation
  /// 목적: 책 없는 대화인지 알려 준다. 최종기획서에서 삭제 결정(03단계 제거
  ///       예정).
  bool get _freeConversation => isFreeConversation(widget.reviewId);

  /// 마지막 개굴이 답을 글자씩 보여 주는 제어기
  final _reveal = ReplyRevealController();

  /// 답마다 개굴이 그림을 고르는 고르개
  final _poses = FrogPoseController();

  /// `_loadedOnce`: 한 번이라도 문서를 읽었다. `_enteredChat`: 입구에서 대화로
  /// 들어왔다
  bool _loadedOnce = false, _enteredChat = false;

  /// 작성: 기존 개발팀
  /// 함수: _showConversationEntry
  /// 목적: 책 이야기 입구를 보여 줄지 알려 준다(책 대화이고 아직 들어오기 전,
  ///       보기·편집 중이 아닐 때).
  bool get _showConversationEntry => !_freeConversation && !_enteredChat && !_editing && !_viewing;

  /// 대화 입력칸
  final _answer = TextEditingController();

  /// 이야기 편집 글: 제목, 본문, 내 말 요약, 처음의 나, 지금의 나
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _summary = TextEditingController();
  final _thoughtBefore = TextEditingController();
  final _thoughtAfter = TextEditingController();

  /// 카드의 내 말·개굴이 한마디·달라진 생각. 초안 전이면 null
  StoryDetails? _storyDetails;

  /// 카드 보기 설정(배경·섹션 표시)
  StoryCardStyle _storyStyle = const StoryCardStyle();

  /// 카드를 이미지로 내보내는 중이면 true
  bool _exportingCard = false;

  /// 저장 성공 안내를 띄울 때마다 늘리는 번호
  int _saveSequence = 0;

  /// 편집을 시작할 때의 글(취소하면 되돌린다). 편집 중이 아니면 null
  ({String title, String body, String summary, String before, String after,
  List<StoryHighlight> highlights, bool dirty})? _editBefore;

  /// 작성: 기존 개발팀
  /// 함수: _restoreStoryFields
  /// 목적: 문서에 저장된 제목·본문·형광펜·카드 정보·설정으로 편집 글을
  ///       되돌린다. 카드 정보가 없으면 대화에서 내 말을 뽑아 채운다.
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

  /// 형광펜 표시와 그 표시를 만든 본문
  List<StoryHighlight> _highlights = [];
  String _highlightBody = '';

  /// 서버에서 마지막으로 읽은 이야기 문서. 읽기 전이면 null
  Map<String, dynamic>? _doc;

  /// 보냈지만 결과를 확인하지 못한 요청. 다시 시도할 때 같은 요청 id로 보낸다
  Map<String, dynamic>? _pending;

  /// 카드 표지·서재 책 정보를 한 번만 읽는 작업
  Future<String>? _savedCoverFuture;
  Future<Map<String, dynamic>>? _bookInfoFuture;

  /// 초안 만드는 연출의 지금 단계
  StoryDraftStage _draftStage = StoryDraftStage.collecting;

  /// 책 배경 자료(소개 안내에 쓴다)
  BookConversationContext? _conversationContext;

  /// `_busy`: 요청 중. `_editing`: 편집 중. `_viewing`: 카드 보는 중.
  /// `_dirty`: 저장하지 않은 수정이 있다. `_allowPop`: 뒤로 가기를 허락했다
  bool _busy = false, _editing = false, _viewing = false, _dirty = false, _allowPop = false;

  /// 저장을 마치면 홈 탭으로 가면 true
  bool _homeAfterSave = false;

  /// 마지막 오류 문구
  String? _error;

  /// 지금 이야기하는 개굴이 성격
  GaegulTone _tone = GaegulTone.basic;

  /// 이 화면에서 성격 고르기 창을 이미 띄웠으면 true
  bool _tonePickerShown = false;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 이야기 문서와 저장된 성격을 읽기 시작한다.
  @override
  void initState() { super.initState(); _load(); _loadTone(); }

  /// 작성: 기존 개발팀
  /// 함수: _loadTone
  /// 목적: 기기에 저장된 성격을 읽는다.
  Future<void> _loadTone() async {
    final saved = await GaegulTone.load();
    if (mounted) setState(() => _tone = saved);
  }

  /// 작성: 기존 개발팀
  /// 함수: _maybePickTone
  /// 목적: 처음 대화에 들어올 때 한 번만, 성격을 고른 적이 없으면 고르기 창을
  ///       띄운다.
  Future<void> _maybePickTone() async {
    if (_tonePickerShown) return;
    _tonePickerShown = true;
    if (await GaegulTone.hasChosen() || !mounted) return;
    await _changeTone();
  }

  /// 작성: 기존 개발팀
  /// 함수: _changeTone
  /// 목적: 성격 고르기 창을 띄우고 고른 성격으로 바꾼다.
  Future<void> _changeTone() async {
    // → 로직 이동: showTonePicker()
    final picked = await showTonePicker(context, current: _tone);
    if (picked != null && mounted) setState(() => _tone = picked);
  }

  /// 작성: 기존 개발팀
  /// 함수: didChangeDependencies
  /// 목적: 움직임 줄이기 설정을 답 보여 주기에 반영한다.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reveal.setReducedMotion(MediaQuery.disableAnimationsOf(context));
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 제어기와 입력칸을 정리한다.
  @override
  void dispose() { _reveal.dispose(); _answer.dispose(); _title.dispose(); _body.dispose(); _summary.dispose(); _thoughtBefore.dispose(); _thoughtAfter.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _showReply
  /// 목적: 마지막 개굴이 답을 보여 주기 제어기에 넘긴다. 답 id는 이야기·문서
  ///       생성 시각·메시지 수·입장 여부로 만든다.
  /// 인자: doc — 이야기 문서
  ///       animate — 글자씩 보여 주면 true
  void _showReply(Map<String, dynamic> doc, {required bool animate}) {
    final messages = (doc['messages'] as List).cast<Map>();
    final last = messages.lastWhere((m) => m['role'] == 'assistant');
    _reveal.show(id: [widget.reviewId, doc['createdAt'], messages.length, _enteredChat].join('/'),
        text: last['content'] as String, animate: animate);
  }

  /// 작성: 기존 개발팀
  /// 함수: _celebrateSave
  /// 목적: 처음 저장(완성)이면 축하 이벤트를 앱 셸의 대기열에 넣는다. 책 없는
  ///       대화는 넣지 않는다.
  /// 인자: before — 저장 전 문서
  ///       after — 저장 후 문서
  ///       request — 보낸 요청
  void _celebrateSave(Map<String, dynamic> before, Map<String, dynamic> after,
      Map<String, dynamic> request) {
    if (_freeConversation) return;
    // → 로직 이동: isFirstBookmarkSave()
    if (!isFirstBookmarkSave(before: before, after: after, request: request)) return;
    LibraryNavigationScope.maybeOf(context)?.completions?.add(BookmarkCompletion(
        uid: widget.uid, reviewId: widget.reviewId, createdAt: after['createdAt'] as Object,
        title: after['bookTitle'] as String, coverUrl: widget.initialCoverUrl));
  }

  /// 작성: 기존 개발팀
  /// 함수: _load
  /// 목적: 서버에서 `readingUsers/{uid}/reviews/{reviewId}`를 읽어 화면을
  ///       맞춘다. 대화 중이면 책 배경 자료도 준비하고, 저장된 이야기면 카드
  ///       보기로 연다.
  /// 반환: 없음. 실패하면 `_error`에 문구를 채운다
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
        // → 로직 이동: ReadingApi.prepareConversation()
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

  /// 작성: 기존 개발팀
  /// 함수: _run
  /// 목적: 요청 하나(chat·draft·save)를 보내고 결과를 서버에서 다시 읽어 화면을
  ///       맞춘다.
  ///       - 같은 요청을 다시 시도하면 처음 만든 요청 id와 문서 버전을 쓴다
  ///       - 저장 뒤 문서가 다른 곳에서 바뀌었으면 오류로 알린다
  ///       - 처음 완성 저장이면 축하 이벤트를 넣고, 요청이 있으면 홈으로 간다
  /// 인자: action — 요청 동작
  ///       fields — 동작별 값(메시지, 제목·본문 등)
  /// 반환: 없음. 실패하면 `_error`에 문구를 채우고, 다시 보내도 안 되는
  ///       오류면 요청을 버린다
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
      // → 로직 이동: ReadingApi.call()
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
      if (mounted) {
        setState(() {
        _error = _pending?['action'] == 'chat' ? ReadingApi.conversationError(e) : ReadingApi.error(e);
        if (!ReadingApi.canRetry(e)) {
          _pending = null;
          _homeAfterSave = false;
        }
      });
      }
    }
    finally { if (mounted) setState(() => _busy = false); }
    if (mounted && returnHome) await _navigateTo(LibraryDestination.home);
  }

  /// 작성: 기존 개발팀
  /// 함수: _confirm
  /// 목적: 확인 창을 띄운다.
  /// 인자: message — 확인할 내용
  /// 반환: "계속"을 누르면 true
  Future<bool> _confirm(String message) async => await showDialog<bool>(context: context,
      builder: (ctx) => AlertDialog(title: const Text('잠깐만요'), content: Text(message), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('계속')),
      ])) ?? false;

  /// 작성: 기존 개발팀
  /// 함수: _recoverAfterFailure
  /// 목적: 실패 뒤 서버에 저장된 기록을 다시 읽는다. 저장하지 않은 수정이 있으면
  ///       버릴지 먼저 묻는다. 요청이 실제로는 저장됐으면 그 결과를 반영한다.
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

  /// 작성: 기존 개발팀
  /// 함수: _leave
  /// 목적: 화면을 떠난다. 보내지 않은 글·수정·요청이 있으면 먼저 묻는다.
  Future<void> _leave() async {
    if (_busy || _exportingCard) return;
    if ((_dirty || _answer.text.trim().isNotEmpty || _pending != null) &&
        !await _confirm('저장하거나 전송하지 않은 내용은 사라질 수 있어요. 목록으로 돌아갈까요?')) {
      return;
    }
    if (!mounted) return;
    setState(() => _allowPop = true);
    // → 로직 이동: 이전 화면(목록)
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context); });
  }

  /// 작성: 기존 개발팀
  /// 함수: _switchToChat
  /// 목적: 카드 보기·편집에서 대화로 돌아간다. 저장하지 않은 수정은 버릴지
  ///       묻는다.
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

  /// 작성: 기존 개발팀
  /// 함수: _draft
  /// 목적: 대화로 이야기 초안 만들기를 요청한다. 감상이 없거나 입력 중인 글이
  ///       있으면 안내만 한다. 기존 본문이 있으면 바꿀지 묻는다.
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

  /// 작성: 기존 개발팀
  /// 함수: _editStory
  /// 목적: 카드 편집을 시작한다. 지금 글을 기억해 취소할 때 되돌린다.
  void _editStory() {
    if (_busy || _pending != null || _exportingCard) return;
    FocusScope.of(context).unfocus();
    _editBefore = (title: _title.text, body: _body.text, summary: _summary.text,
    before: _thoughtBefore.text, after: _thoughtAfter.text,
    highlights: List<StoryHighlight>.of(_highlights), dirty: _dirty);
    setState(() { _editing = true; _viewing = false; _saveSequence = 0; _error = null; });
  }

  /// 작성: 기존 개발팀
  /// 함수: _cancelEdit
  /// 목적: 편집을 취소하고 카드 보기로 돌아간다. 바뀐 글이 있으면 먼저 묻는다.
  Future<void> _cancelEdit() async {
    if (_busy || _pending != null) return;
    final snapshot = _editBefore;
    if (snapshot != null && (_title.text != snapshot.title || _body.text != snapshot.body ||
        _summary.text != snapshot.summary || _thoughtBefore.text != snapshot.before ||
        _thoughtAfter.text != snapshot.after) &&
        !await _confirm('이번 수정을 취소하고 카드로 돌아갈까요?')) {
      return;
    }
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

  /// 작성: 기존 개발팀
  /// 함수: _finishEdit
  /// 목적: 편집 글을 검사하고 카드 정보에 반영한 뒤 카드 보기로 돌아간다(아직
  ///       저장하지 않음).
  /// 근거: 미확인 — 길이 기준(제목 150, 본문 12,000, 내 말 500, 달라진 생각
  ///       160자)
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

  /// 작성: 기존 개발팀
  /// 함수: _save
  /// 목적: 이야기 저장을 요청한다(제목·본문·형광펜·카드 설정·카드 정보).
  /// 인자: completed — 책갈피로 저장(완성)이면 true, 초안이면 false
  ///       goHome — 저장을 마치면 홈 탭으로 가면 true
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

  /// 작성: 기존 개발팀
  /// 함수: _navigateTo
  /// 목적: 하단 탭 목적지로 이동한다. 저장하지 않은 수정이 있으면 먼저 묻는다.
  ///       앱 셸 밖이면 첫 화면까지 닫는다.
  /// 인자: destination — 목적지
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
      // → 로직 이동: LibraryShell._select()
      navigation.open(destination);
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _deleteReview
  /// 목적: 이야기와 그 대화를 삭제한다. 확인 창을 거치고, 문서 버전이 같을
  ///       때만 지운다. 서재 책은 남긴다. 지우면 기록 보관소로 간다.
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
      // → 로직 이동: ReviewRepository.delete()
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

  /// 작성: 기존 개발팀
  /// 함수: _history
  /// 목적: 이전 대화 전체를 아래 창으로 보여 준다(나·개굴이 순서대로).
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

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 앱 바(뒤로, 제목, 기록 메뉴)와 지금 단계의 화면을 그린다. 초안 만드는
  ///       중·카드 보기·편집 중에는 하단 탭을 숨긴다. 뒤로 가기는 `_leave`로
  ///       확인한다.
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
                    // 기록 메뉴: 개굴이 바꾸기, 이전 대화 보기, 삭제
                    if (_doc != null && !_showConversationEntry && !_viewing) PopupMenuButton<String>(enabled: !blocked, tooltip: '기록 메뉴',
                        onSelected: (value) { if (value == 'delete') {
                          _deleteReview();
                        } else if (value == 'history') { _history(); } else if (value == 'tone') { _changeTone(); } },
                        itemBuilder: (_) => [
                          if (!_editing && !_viewing) PopupMenuItem(value: 'tone', child: Text('${_tone.emoji} 개굴이 바꾸기')),
                          if (_editing || _viewing) const PopupMenuItem(value: 'history', child: Text('이전 대화 보기')),
                          PopupMenuItem(value: 'delete',
                              child: Text(_freeConversation ? '이야기 삭제' : '독후감 삭제',
                                  style: const TextStyle(color: Color(0xFFB45745))))]),
                  ]),
              // 문서를 읽기 전: 준비 중 또는 다시 불러오기
              body: _doc == null
                  ? Center(child: _error == null ? Column(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/images/frog_reading.png', width: 100, height: 100,
                    errorBuilder: (_, _, _) => const Icon(Icons.menu_book, size: 60, color: _green)),
                const SizedBox(height: 16),
                const Text('책과 대화를 준비하고 있어…', style: TextStyle(color: _brown)),
                const SizedBox(height: 16), const CircularProgressIndicator(color: _green),
              ]) : Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: _brown))),
                TextButton(onPressed: _load, child: const Text('다시 불러오기'))]))
                  : SafeArea(top: organizing, child: LayoutBuilder(builder: (context, bounds) => Column(children: [
                if (_busy && !organizing) const LinearProgressIndicator(minHeight: 3, color: _green),
                // 오류 안내와 다시 시도·다시 불러오기
                if (_error != null && !inlineChatError) ConstrainedBox(constraints: BoxConstraints(maxHeight: bounds.maxHeight * .42),
                    child: SingleChildScrollView(child: Container(width: double.infinity, color: _cream,
                        padding: const EdgeInsets.all(12), child: Column(children: [
                          Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                          Wrap(alignment: WrapAlignment.center, children: [
                            if (_pending != null) TextButton(onPressed: _busy ? null : () => _run(_pending!['action'] as String), child: Text(_pending?['action'] == 'chat' ? '다시 보내기' : '같은 요청 다시 시도')),
                            TextButton(onPressed: _busy ? null : _recoverAfterFailure, child: const Text('저장된 기록 다시 불러오기')),
                          ]),
                        ])))),
                // → 로직 이동: StoryDraftingScene() / ReviewStoryView() /
                // ReviewStoryEditor()
                // / ConversationEntry() / ConversationChat()
                Expanded(child: organizing ? StoryDraftingScene(stage: _draftStage)
                    : _viewing ? _savedReview(blocked) : _editing ? _editor(blocked)
                    : _showConversationEntry ? _conversationEntry(blocked) : _chat(blocked)),
              ]))),
            )));
  }

  /// 작성: 기존 개발팀
  /// 함수: _conversationEntry
  /// 목적: 책 이야기 입구를 그린다. 서재 책 정보로 표지와 읽음 상태를 채운다.
  /// 인자: blocked — 요청 처리 중이면 true
  Widget _conversationEntry(bool blocked) => FutureBuilder<Map<String, dynamic>>(
      future: _bookInfoFuture ??= _bookInfo(),
      builder: (context, snapshot) {
        final book = snapshot.data ?? const <String, dynamic>{};
        final messages = (_doc!['messages'] as List).cast<Map>();
        // 대화의 `updatedAt`은 마지막으로 저장한 답 시각이다. 저장한 이야기를 고친
        // 시각은 새 대화 날로 보이지 않게 한다.
        final last = messages.any(isConversationMaterial) && _doc!['status'] == 'chat'
            ? _bookDate(_doc!['updatedAt']) : widget.previousConversationAt;
        // → 로직 이동: ConversationEntry()
        return ConversationEntry(bookTitle: readingText(_doc!['bookTitle']),
            coverUrl: widget.initialCoverUrl.isNotEmpty ? widget.initialCoverUrl : readingText(book['cover']),
            readingStatus: readingText(book['status']), lastTalkAt: last,
            blocked: blocked, onEnter: _enterConversation);
      });

  /// 작성: 기존 개발팀
  /// 함수: _enterConversation
  /// 목적: 입구에서 대화로 들어간다. 첫 답을 보여 주고 처음이면 성격 고르기
  ///       창을 띄운다.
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

  /// 작성: 기존 개발팀
  /// 함수: _chat
  /// 목적: 성격 띠와 대화 화면을 그리고 대화 화면의 버튼을 요청으로 잇는다.
  /// 인자: blocked — 요청 처리 중이면 true
  Widget _chat(bool blocked) {
    final messages = (_doc!['messages'] as List).cast<Map>();
    return FutureBuilder<Map<String, dynamic>>(
        future: _bookInfoFuture ??= _bookInfo(),
        builder: (context, snapshot) {
          final book = snapshot.data ?? const <String, dynamic>{};
          final cover = readingText(book['cover']);
          return Column(children: [
            _toneBar(blocked),
            // → 로직 이동: ConversationChat()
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

  /// 작성: 기존 개발팀
  /// 함수: _toneBar
  /// 목적: 대화 위 얇은 띠. 지금 이야기하는 성격을 보여 주고 누르면 바꾼다.
  /// 인자: blocked — 요청 처리 중이면 true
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

  /// 작성: 기존 개발팀
  /// 함수: _bookDate
  /// 목적: Firestore 시각 값을 기기 시간으로 바꾼다.
  /// 인자: value — `Timestamp` 또는 `DateTime`
  /// 반환: 시각. 다른 값이면 null
  DateTime? _bookDate(Object? value) => value is Timestamp ? value.toDate().toLocal()
      : value is DateTime ? value.toLocal() : null;

  /// 작성: 기존 개발팀
  /// 함수: _bookInfo
  /// 목적: 이 이야기와 연결된 서재 책 문서를 읽는다. 첫 메시지의
  ///       `bookDocumentId`(또는 넘겨받은 `bookId`)로 찾고, 없으면 책 문서의
  ///       `reviewId`로 찾는다. 10초 안에 읽지 못하면 빈 값이다.
  /// 반환: 책 문서 필드. 책 없는 대화·실패면 빈 맵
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
      // 머리말용 정보가 없어도 대화를 막거나 `bookNotes` 권한을 요구하지 않는다
      return {};
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _refreshBookContext
  /// 목적: 책 소개를 다시 확인한다(기억한 배경 자료를 버리고 다시 찾는다).
  Future<void> _refreshBookContext() async {
    if (_busy || _doc == null || _freeConversation || _pending != null) return;
    setState(() => _busy = true);
    try {
      // → 로직 이동: ReadingApi.prepareConversation()
      final context = await ReadingApi.prepareConversation(uid: widget.uid,
          reviewId: widget.reviewId, review: _doc!, bookId: widget.bookId, refresh: true);
      if (mounted) setState(() => _conversationContext = context);
    } catch (e) {
      if (mounted) setState(() => _error = ReadingApi.error(e));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 함수: _sendChoice
  /// 목적: 선택지 칩의 글을 순번과 함께 보낸다. 입력 중인 글이 있으면 보내지
  ///       않는다.
  /// 인자: index — 칩 순번
  Future<void> _sendChoice(int index) async {
    if (_busy || _pending != null || _doc == null || _answer.text.trim().isNotEmpty) return;
    final messages = (_doc!['messages'] as List).cast<Map>();
    final last = messages.lastWhere((message) => message['role'] == 'assistant');
    final choices = conversationChoices(last);
    if (index < 0 || index >= choices.length) return;
    await _run('chat', {'message': choices[index].value, 'choiceIndex': index});
  }

  /// 작성: 기존 개발팀
  /// 함수: _continueConversation
  /// 목적: 이야기 제안 뒤 "조금 더 이야기하고 싶어"를 보낸다.
  Future<void> _continueConversation() async {
    if (_answer.text.trim().isNotEmpty) {
      setState(() => _error = '입력 중인 답변을 먼저 보내 줘.');
      return;
    }
    await _run('chat', {'message': conversationContinueRequest});
  }

  /// 작성: 기존 개발팀
  /// 함수: _differentQuestion
  /// 목적: "다른 질문을 해 줘"를 보낸다. 입력 중인 글이 있으면 버릴지 묻는다.
  Future<void> _differentQuestion() async {
    if (_answer.text.trim().isNotEmpty &&
        !await _confirm('입력 중인 답변을 보내지 않고 다른 질문을 받아볼까요?')) {
      return;
    }
    if (!mounted) return;
    await _run('chat', {'message': conversationQuestionRequest});
  }

  /// 작성: 기존 개발팀
  /// 함수: _editor
  /// 목적: 이야기 편집 화면을 그린다. 본문이 바뀌면 형광펜 표시를 지우고
  ///       안내한다.
  /// 인자: blocked — 요청 처리 중이면 true
  // → 로직 이동: ReviewStoryEditor()
  Widget _editor(bool blocked) => ReviewStoryEditor(
      bookTitle: _doc!['bookTitle'] as String, author: _doc!['author'] as String? ?? '',
      titleController: _title, bodyController: _body, summaryController: _summary,
      beforeController: _thoughtBefore, afterController: _thoughtAfter, blocked: blocked,
      onChanged: () {
        _dirty = true;
        if (_body.text != _highlightBody) {
          if (_highlights.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('본문을 수정해서 기존 강조를 초기화했어요. 카드에서 다시 표시해 주세요.')));
          }
          _highlights = []; _highlightBody = _body.text;
        }
      }, onBack: _cancelEdit, onDone: _finishEdit);

  /// 작성: 기존 개발팀
  /// 함수: _savedCover
  /// 목적: 카드에 쓸 표지 주소를 정한다(넘겨받은 주소 → 서재 책 표지).
  /// 반환: 표지 주소. 책 없는 대화·로그인 변경이면 빈 문자열
  Future<String> _savedCover() async {
    if (_freeConversation) return '';
    if (widget.initialCoverUrl.isNotEmpty) return widget.initialCoverUrl;
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return '';
    final book = await (_bookInfoFuture ??= _bookInfo());
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return '';
    return readingText(book['cover']);
  }

  /// 작성: 기존 개발팀
  /// 함수: _savedReview
  /// 목적: 이야기 카드 보기 화면을 그리고 카드의 버튼을 저장·편집·이동으로
  ///       잇는다.
  /// 인자: blocked — 요청 처리 중이면 true
  Widget _savedReview(bool blocked) => FutureBuilder<String>(
      future: _savedCoverFuture ??= _savedCover(), initialData: widget.initialCoverUrl,
      // → 로직 이동: ReviewStoryView()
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

/// 작성: 기존 개발팀
/// 클래스: ReadingMyPage
/// 목적: 마이페이지 탭. 독서 기록을 구독해 남긴 이야기 수, 다 읽은 책 수를
///       계산하고 `MyPage`에 넘긴다.
class ReadingMyPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ReadingMyPage
  /// 목적: 마이페이지 탭을 만든다.
  /// 인자: uid — 사용자 id. null이면 로그아웃 상태
  ///       onBack — `MyPage`에 넘기지만 쓰지 않는 값
  ///       onLogin — 로그인이 필요할 때 부른다
  ///       onLogout — 로그아웃할 때 부른다
  ///       onAllStories — 남긴 이야기 통계를 누르면 부른다
  const ReadingMyPage({super.key, required this.uid, required this.onBack, required this.onLogin,
    required this.onLogout, required this.onAllStories});
  final String? uid;
  final VoidCallback onBack, onAllStories;
  final Future<void> Function() onLogin, onLogout;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: `_ReadingMyPageState`를 만든다.
  @override
  State<ReadingMyPage> createState() => _ReadingMyPageState();
}

/// 작성: 기존 개발팀
/// 클래스: _ReadingMyPageState
/// 목적: 독서 기록 구독을 `MyPage`로 잇는다.
class _ReadingMyPageState extends State<ReadingMyPage> {
  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 로그인 상태면 독서 기록을 구독하고, 아니면 빈 기록으로 그린다.
  @override
  Widget build(BuildContext context) {
    if (widget.uid == null) return _page(context, const ReadingHistoryState(history: ReadingHistory()));
    return ReadingHistoryView(key: ValueKey(widget.uid), uid: widget.uid!, builder: _page);
  }

  /// 작성: 기존 개발팀
  /// 함수: _page
  /// 목적: 독서 기록으로 마이페이지 값을 계산한다.
  ///       - 남긴 이야기: 저장을 마친 이야기 수
  ///       - 다 읽은 책: 서재에서 다 읽음 상태인 책 수(같은 책은 한 번)
  /// 인자: context — 화면 위치
  ///       state — 독서 기록 읽기 상태
  Widget _page(BuildContext context, ReadingHistoryState state) {
    final saved = state.history.saved;
    final error = state.reviewsError != null ? '독후감 목록을 불러오지 못했어요. ${ReadingApi.error(state.reviewsError!)}'
        : state.booksError != null ? '책 표지를 불러오지 못했어요. ${ReadingApi.error(state.booksError!)}' : null;
    // → 로직 이동: MyPage()
    return MyPage(onBack: widget.onBack, onLogin: widget.onLogin, onLogout: widget.onLogout,
      onAllStories: widget.onAllStories,
      reviewCount: state.reviewsLoading || state.reviewsError != null || widget.uid == null ? null : saved.length,
      // 추천 근거에는 이야기를 남긴 안 읽은 책도 있어, 다 읽은 책 수는 서재의
      // 다 읽음 상태로 센다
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
        // → 로직 이동: BookRecommendationPage()
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
            BookRecommendationPage(uid: widget.uid!, history: state.history)));
      },
      stories: saved.map((story) => MyBookStory(title: story.bookTitle, coverUrl: story.coverUrl,
          // → 로직 이동: ReviewWorkspace()
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
              ReviewWorkspace(uid: widget.uid!, reviewId: story.reviewId, initialCoverUrl: story.coverUrl))))).toList(),
    );
  }
}