import 'dart:async';
import 'conversation_chat.dart';
import 'conversation_turn.dart';
import 'previous_conversation.dart';
import '../../core/data/draft_store.dart';
import '../../core/data/session_repository.dart';
import '../../core/server/server_api.dart';
import '../../core/widgets/loading_progress_scene.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'reading_service.dart';
export 'reading_service.dart' show ReadingApi;
import '../profile/my_page.dart';
import '../../core/data/reading_history.dart';
import '../../core/data/reading_history_view.dart';
import '../library/shelf_repository.dart';
import '../story/book_card_page.dart';
import '../story/daily_card_page.dart';
import 'reply_reveal.dart';
import 'frog_pose_controller.dart';
import 'gaegul_tone.dart';
import 'tone_picker_sheet.dart';
import '../story/story_book_header.dart';
import '../home/story_start_sheet.dart' show kstToday, storyDayLabel;
import '../../core/design/app_colors.dart';
import '../../core/widgets/app_bar_title.dart';

/// 작성: 2026-12-15 16:17 · 박건준
/// 함수: conversationAppBar
/// 목적: 대화 화면 앱 바(< 와 가운데 제목, 높이 54). 화면 모음 도구도 같은
///       앱 바를 써서 제목 모양이 앱과 같다(15k).
/// 인자: title — 제목("이야기"·"다 읽은 이야기")
///       onBack — < 를 누르면 할 일. null이면 눌리지 않는다
/// 반환: `Scaffold.appBar`에 넣을 앱 바
PreferredSizeWidget conversationAppBar({required String title, VoidCallback? onBack}) => AppBar(
  backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
  elevation: 0, scrolledUnderElevation: 0, centerTitle: true, foregroundColor: AppColors.inkBrown,
  leading: IconButton(onPressed: onBack, icon: const Icon(Icons.chevron_left)),
  toolbarHeight: 54, title: AppBarTitle(title, toolbarHeight: 54));

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:44 · 박건준
/// 클래스: ConversationWorkspace
/// 목적: 개굴이 대화 화면(09단계 전 이름 `ReviewWorkspace`, 피그마 이야기
///       3·7). 대화 세션 하나를 보여 준다.
///       - 열면 바로 개굴이 대화(`ConversationChat`). 12f부터 책 이야기
///         입구는 없고, 시작 시트 다음 책 화면(`StoryBookPage`)이 대신한다
///       - 앱 바에 ⋮ 메뉴가 없다(D9). 개굴이 바꾸기는 위 띠, 이전 대화는
///         머리말의 "이전 대화 처음부터 보기"
///       - 머리말 칩은 이 세션 날짜까지 센 "N번째 이야기"(D8)
///       - "이야기 만들기"를 누르면 하루 카드 화면(`DailyCardPage`)으로,
///         마무리 대화(completion)면 다 읽은 이야기 화면(`BookCardPage`)으로
///         가서 서버가 카드를 만든다
///       카드 보기·편집·삭제는 카드 화면이 맡는다. 요청은 `ReadingApi`로 보내고
///       저장 뒤 서버의 세션을 다시 읽어 화면을 맞춘다.
class ConversationWorkspace extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:30 · 박건준
  /// 함수: ConversationWorkspace
  /// 목적: 대화 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       sessionId — 대화 세션 id
  ///       initialCoverUrl — 처음 보일 표지 주소
  ///       bookId — 서재 책 문서 id. 모르면 null(세션 값을 쓴다)
  ///       loadConversation — 세션 읽기(테스트용, 기본 `ReadingApi`)
  ///       sendTurn — 대화 한 턴 보내기(테스트용, 기본 `ReadingApi.chat`)
  const ConversationWorkspace({super.key, required this.uid, required this.sessionId, this.initialCoverUrl = '',
    this.bookId, this.loadConversation = ReadingApi.loadConversation, this.sendTurn = ReadingApi.chat});
  final String uid, sessionId;
  final String initialCoverUrl;
  final String? bookId;
  final Future<Map<String, dynamic>?> Function(String uid, String sessionId) loadConversation;
  final Future<void> Function({required String sessionId, required String message, int? choiceIndex,
    required String requestId, bool locked}) sendTurn;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 대화 상태를 가진 `_ConversationWorkspaceState`를 만든다.
  @override
  State<ConversationWorkspace> createState() => _ConversationWorkspaceState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:44 · 박건준
/// 클래스: _ConversationWorkspaceState
/// 목적: 세션(메시지 포함), 입력 글, 보낼 요청, 성격, 이야기 순서를 관리한다.
class _ConversationWorkspaceState extends State<ConversationWorkspace> {
  /// 마지막 개굴이 답을 글자씩 보여 주는 제어기
  final _reveal = ReplyRevealController();

  /// 답마다 개굴이 그림을 고르는 고르개
  final _poses = FrogPoseController();

  /// 한 번이라도 세션을 읽었다
  bool _loadedOnce = false;

  /// 이 세션 날짜까지 센 이야기 수("N번째 이야기"). 읽기 전이면 null
  int? _storyOrder;

  /// 대화 입력칸
  final _answer = TextEditingController();

  /// 입력칸 임시 글 저장소와, 입력이 멈춘 뒤 저장하는 타이머
  final _drafts = DraftStore();
  Timer? _draftTimer;

  /// 서버에서 마지막으로 읽은 세션(메시지 포함). 읽기 전이면 null
  Map<String, dynamic>? _doc;

  /// 보냈지만 결과를 확인하지 못한 대화 요청. 다시 보낼 때 같은 요청 id를 쓴다.
  /// 입력칸 글을 보낸 요청이면 `typed`가 true다(15j)
  Map<String, dynamic>? _pending;

  /// 다시 보낼 수 없는 오류로 버린, 입력칸에서 보낸 글. "저장된 대화 다시
  /// 불러오기"에서 서버에 실제로 저장됐는지 볼 때 쓴다(15j)
  String? _unsent;

  /// 서재 책 정보를 한 번만 읽는 작업
  Future<Map<String, dynamic>>? _bookInfoFuture;

  /// `_busy`: 요청 중. `_allowPop`: 뒤로 가기를 허락했다
  bool _busy = false, _allowPop = false;

  /// 대화 준비 중 막대를 끝까지 채웠으면 true(그 뒤에 대화 화면을 보인다, 15e)
  bool _prepared = false;

  /// 마지막 오류 문구
  String? _error;

  /// 지금 이야기하는 개굴이 성격
  GaegulTone _tone = GaegulTone.basic;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 19:32 · 박건준
  /// 함수: initState
  /// 목적: 세션·저장된 성격·쓰다 만 글을 읽기 시작하고, 처음 대화면 개굴이
  ///       고르기를 띄운다.
  @override
  void initState() {
    super.initState();
    _load(); _loadTone(); _restoreDraft();
    _answer.addListener(_onAnswerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _maybePickTone(); });
  }

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: _restoreDraft
  /// 목적: 이 세션에 쓰다 만 글이 있으면 빈 입력칸에 채운다.
  Future<void> _restoreDraft() async {
    try {
      // → 로직 이동: DraftStore.load()
      final draft = await _drafts.load(DraftStore.chatKey(widget.sessionId), widget.uid);
      final text = draft?['message'] ?? '';
      if (mounted && text.isNotEmpty && _answer.text.isEmpty) _answer.text = text;
    } catch (_) {/* 임시 글 없이 대화한다 */}
  }

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: _onAnswerChanged
  /// 목적: 입력이 0.5초 멈추면 쓰던 글을 임시 저장한다. 보내서 입력칸이
  ///       비면 임시 글도 지운다.
  void _onAnswerChanged() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 500), _saveDraft);
  }

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: _saveDraft
  /// 목적: 입력칸 글을 임시 저장한다(비었으면 지운다). 실패해도 무시한다.
  void _saveDraft() {
    // → 로직 이동: DraftStore.save()
    unawaited(_drafts.save(DraftStore.chatKey(widget.sessionId), widget.uid,
        {'message': _answer.text}).catchError((_) {}));
  }

  /// 작성: 기존 개발팀
  /// 함수: _loadTone
  /// 목적: 기기에 저장된 성격을 읽는다.
  Future<void> _loadTone() async {
    final saved = await GaegulTone.load();
    if (mounted) setState(() => _tone = saved);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:44 · 박건준
  /// 함수: _maybePickTone
  /// 목적: 성격을 고른 적이 없으면 개굴이 고르기 전체 화면을 띄운다. 책
  ///       화면을 거치지 않고 연 대화(완독 뒤 마무리 대화, 책 상세에서 이어서
  ///       하기)에서도 처음 한 번은 고르게 한다.
  Future<void> _maybePickTone() async {
    // → 로직 이동: pickToneIfFirst()
    if (await pickToneIfFirst(context) && mounted) await _loadTone();
  }

  /// 작성: 2026-12-09 11:44 · 박건준
  /// 함수: _loadStoryOrder
  /// 목적: 이 세션 날짜까지 센 이야기 수를 읽는다(마무리 대화는 세지 않는다).
  ///       실패하면 칩 없이 둔다.
  Future<void> _loadStoryOrder(Map<String, dynamic> doc) async {
    final bookId = widget.bookId ?? readingText(doc['bookId']);
    final date = readingText(doc['date']);
    if (_storyOrder != null || doc['mode'] != 'daily' || bookId.isEmpty || date.isEmpty) return;
    try {
      // → 로직 이동: SessionRepository.storyCount()
      final count = await SessionRepository().storyCount(widget.uid, bookId, upTo: date);
      if (mounted) setState(() => _storyOrder = count);
    } catch (_) {/* 칩 없이 대화를 이어 간다 */}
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
  /// 수정: 2026-12-09 19:32 · 박건준
  /// 함수: dispose
  /// 목적: 제어기와 입력칸을 정리한다(쓰던 글은 임시 저장). 열린 대화 세션을
  ///       마친다(서버가 여운 질문을 저장하고 하루 카드를 만든다. 기다리지
  ///       않고 실패해도 무시).
  @override
  void dispose() {
    if (_draftTimer?.isActive ?? false) _saveDraft();
    _draftTimer?.cancel();
    _answer.removeListener(_onAnswerChanged);
    if (_doc?['status'] == 'active') {
      // → 로직 이동: ReadingApi.endSession()
      unawaited(ReadingApi.endSession(widget.sessionId));
    }
    _reveal.dispose(); _answer.dispose(); super.dispose();
  }

  /// 작성: 기존 개발팀
  /// 함수: _completion
  /// 목적: 다 읽은 뒤 마무리 대화인지 알려 준다.
  bool get _completion => _doc?['mode'] == 'completion';

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:44 · 박건준
  /// 함수: _showReply
  /// 목적: 마지막 개굴이 답을 보여 주기 제어기에 넘긴다. 답 id는 세션·메시지
  ///       수로 만든다.
  /// 인자: doc — 세션(메시지 포함)
  ///       animate — 글자씩 보여 주면 true
  void _showReply(Map<String, dynamic> doc, {required bool animate}) {
    final messages = (doc['messages'] as List).cast<Map>();
    if (messages.isEmpty) return;
    final last = messages.lastWhere((m) => m['role'] == 'assistant', orElse: () => messages.last);
    _reveal.show(id: [widget.sessionId, messages.length].join('/'),
        text: last['content'] as String? ?? '', animate: animate);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:30 · 박건준
  /// 함수: _load
  /// 목적: 서버에서 세션과 메시지를 읽어 화면을 맞춘다
  ///       (`ReadingApi.loadConversation`).
  /// 반환: 없음. 실패하면 `_error`에 문구를 채운다
  Future<void> _load() async {
    setState(() { _busy = true; _error = null; });
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      // → 로직 이동: ReadingApi.loadConversation()
      final loaded = await widget.loadConversation(widget.uid, widget.sessionId);
      if (loaded == null) throw StateError('missing');
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      if (!mounted) return;
      _showReply(loaded, animate: !_loadedOnce && (loaded['messages'] as List).length == 1);
      _loadedOnce = true;
      setState(() => _doc = loaded);
      unawaited(_loadStoryOrder(loaded));
    } catch (e) { if (mounted) setState(() => _error = ReadingApi.error(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  /// 작성: 2026-12-15 10:30 · 박건준
  /// 함수: _sendAnswer
  /// 목적: 입력칸 글을 보낸다. 요청을 시작하는 순간 입력칸과 쓰던 글 임시
  ///       저장을 비우고, 보낸 글은 흐린 사용자 말풍선으로 보인다(15j).
  void _sendAnswer() {
    final text = _answer.text.trim();
    if (_busy || _pending != null || _doc == null || text.isEmpty) return;
    _answer.clear();
    _draftTimer?.cancel();
    _saveDraft(); // 빈 글을 저장하면 임시 글을 지운다
    _send({'message': text, 'typed': true});
  }

  /// 작성: 2026-12-15 10:30 · 박건준
  /// 함수: _restoreTyped
  /// 목적: 보내지 못한 글을 입력칸에 되돌리고 임시 저장한다. 그새 입력칸에
  ///       새 글을 쓰고 있으면 덮지 않는다(15j).
  /// 인자: text — 보냈던 글
  void _restoreTyped(String text) {
    if (text.trim().isEmpty || _answer.text.trim().isNotEmpty) return;
    _answer.text = text;
    _draftTimer?.cancel();
    _saveDraft();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:30 · 박건준
  /// 함수: _send
  /// 목적: 대화 요청 하나를 보내고 결과를 서버에서 다시 읽어 화면을 맞춘다.
  ///       다시 시도하면 처음 만든 요청 id를 쓴다. 입력칸은 건드리지 않는다
  ///       (입력칸 글은 `_sendAnswer`가 보내기 전에 비운다, 15j).
  /// 인자: fields — 보낼 말(`message`), 선택지 순번(`choiceIndex`), 입력칸
  ///       글이면 `typed: true`
  /// 반환: 없음. 실패하면 `_error`에 문구를 채운다. 다시 보내도 안 되는
  ///       오류면 요청을 버리고, 입력칸 글이었으면 입력칸에 되돌린다
  Future<void> _send([Map<String, dynamic> fields = const {}]) async {
    if (_busy || _doc == null) return;
    _reveal.finish();
    // 서버 중복 요청 처리에 쓰는 UUID. 다시 보낼 때는 `_pending`의 같은 값을 쓴다
    _pending ??= {'requestId': ServerApi.newRequestId(), ...fields};
    setState(() { _busy = true; _error = null; _unsent = null; });
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      // → 로직 이동: ReadingApi.chat()
      await widget.sendTurn(sessionId: widget.sessionId, message: _pending!['message'] as String,
        choiceIndex: _pending!['choiceIndex'] as int?, requestId: _pending!['requestId'] as String,
        locked: _doc!['crisisLocked'] == true);
      // → 로직 이동: ReadingApi.loadConversation()
      final loaded = await widget.loadConversation(widget.uid, widget.sessionId);
      if (loaded == null) throw StateError('missing');
      if (!mounted) return;
      _showReply(loaded, animate: true);
      setState(() { _doc = loaded; _pending = null; });
    } catch (e) {
      if (mounted) {
        // 다시 보낼 수 없어 버리는 요청
        final dropped = ReadingApi.canRetry(e) ? null : _pending;
        setState(() {
          _error = ReadingApi.conversationError(e);
          if (dropped != null) _pending = null;
        });
        if (dropped?['typed'] == true) {
          _unsent = dropped!['message'] as String;
          _restoreTyped(_unsent!);
        }
      }
    } finally { if (mounted) setState(() => _busy = false); }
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
  /// 수정: 2026-12-15 10:30 · 박건준
  /// 함수: _recoverAfterFailure
  /// 목적: 실패 뒤 서버에 저장된 대화를 다시 읽는다. 입력칸에서 보낸 글이
  ///       - 실제로는 저장됐으면 입력칸에 되돌려 둔 그 글을 지운다(입력칸 비움)
  ///       - 저장되지 않았으면 입력칸에 되돌린다(새로 쓴 글이 있으면 덮지 않는다)
  Future<void> _recoverAfterFailure() async {
    if (_busy) return;
    final pending = _pending;
    // 보낸 입력칸 글
    final typed = _unsent ?? (pending?['typed'] == true ? pending!['message'] as String : null);
    await _load();
    if (!mounted || _error != null) return;
    setState(() {
      _pending = null;
      _unsent = null;
    });
    if (typed == null) return;
    if (!_lastUserSaid(typed)) {
      _restoreTyped(typed);
    } else if (_answer.text.trim() == typed.trim()) {
      _answer.clear();
      _draftTimer?.cancel();
      _saveDraft();
    }
  }

  /// 작성: 2026-11-30 19:23 · 박건준
  /// 함수: _lastUserSaid
  /// 목적: 실패한 줄 알았던 대화 요청이 실제로는 저장됐는지 본다(마지막
  ///       사용자 말이 보낸 글과 같은지).
  /// 인자: message — 보낸 글
  /// 반환: 저장됐으면 true
  bool _lastUserSaid(Object? message) {
    final messages = (_doc?['messages'] as List?)?.cast<Map>() ?? const [];
    final users = messages.where((m) => m['role'] == 'user');
    return message is String && users.isNotEmpty && users.last['content'] == message.trim();
  }

  /// 작성: 기존 개발팀
  /// 함수: _leave
  /// 목적: 화면을 떠난다. 보내지 않은 글·요청이 있으면 먼저 묻는다.
  Future<void> _leave() async {
    if (_busy) return;
    if ((_answer.text.trim().isNotEmpty || _pending != null) &&
        !await _confirm('전송하지 않은 내용은 사라질 수 있어요. 목록으로 돌아갈까요?')) {
      return;
    }
    if (!mounted) return;
    setState(() => _allowPop = true);
    // → 로직 이동: 이전 화면(목록)
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context); });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 09:50 · 박건준
  /// 함수: _draft
  /// 목적: 카드 화면으로 가서 서버가 카드를 만들게 한다. 감상이 없거나 입력 중인
  ///       글이 있으면 안내만 한다.
  ///       - 읽는 동안의 대화: 하루 카드(`DailyCardPage`)
  ///       - 마무리 대화: 다 읽은 이야기(`BookCardPage`)
  Future<void> _draft() async {
    if (_busy || _pending != null || _doc == null) return;
    if (!hasConversationReply((_doc!['messages'] as List).cast<Map>())) {
      setState(() => _error = '생각이나 느낌을 먼저 들려주세요. 그 대화로 이야기를 만들어 드려요.');
      return;
    }
    if (_answer.text.trim().isNotEmpty) {
      setState(() => _error = '입력 중인 답을 먼저 보내거나 지운 뒤에 정리해 주세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    final cover = widget.initialCoverUrl.isNotEmpty ? widget.initialCoverUrl
        : readingText((await (_bookInfoFuture ??= _bookInfo()))['cover']);
    if (!mounted) return;
    final bookId = widget.bookId ?? readingText(_doc!['bookId']);
    // → 로직 이동: DailyCardPage() / BookCardPage()
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _completion
        ? BookCardPage(uid: widget.uid, bookKey: readingText(_doc!['bookKey']), bookId: bookId, coverUrl: cover, build: true)
        : DailyCardPage(uid: widget.uid, entryId: readingText(_doc!['entryId']), coverUrl: cover, build: true)));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:44 · 박건준
  /// 함수: _history
  /// 목적: 이 책으로 나눈 대화를 처음부터 아래 창으로 보여 준다("이전 대화
  ///       처음부터 보기"). 지난 세션(위기로 잠긴 대화 제외)을 날짜 순으로
  ///       읽고, 끝에 지금 대화를 둔다. 이어 온 대화가 아니어도 볼 수 있다.
  void _history() {
    final current = (_doc!['messages'] as List).map((m) => Map<String, dynamic>.from(m as Map)).toList();
    final today = readingText(_doc!['date']);
    final bookId = widget.bookId ?? readingText(_doc!['bookId']);
    // → 로직 이동: showConversationHistory()
    showConversationHistory(context, load: () async {
      final repo = SessionRepository();
      final days = <ConversationDay>[];
      if (bookId.isNotEmpty && !bookId.contains('/')) {
        // → 외부 API: Firestore(이 책의 대화 세션, 읽기만)
        final rows = (await repo.forBook(widget.uid, bookId).get()).docs
            .where((d) => d.id != widget.sessionId && d.data()['crisisFlagged'] != true).toList()
          ..sort((a, b) {
            final byDate = readingText(a.data()['date']).compareTo(readingText(b.data()['date']));
            final at = a.data()['createdAt'], bt = b.data()['createdAt'];
            return byDate != 0 ? byDate : at is Timestamp && bt is Timestamp ? at.compareTo(bt) : 0;
          });
        for (final row in rows) {
          final read = await repo.read(widget.uid, row.id);
          final date = readingText(row.data()['date']);
          if (days.isNotEmpty && days.last.date == date) {
            days.last.messages.addAll(read.messages);
          } else {
            days.add(ConversationDay(date, [...read.messages]));
          }
        }
      }
      if (days.isNotEmpty && days.last.date == today) {
        days.last.messages.addAll(current);
      } else {
        days.add(ConversationDay(today, current));
      }
      return days;
    });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:17 · 박건준
  /// 함수: build
  /// 목적: 앱 바(뒤로, 제목 "이야기")와 대화 화면을 그린다. ⋮ 메뉴는 없다
  ///       (D9). 뒤로 가기는 `_leave`로 확인한다. 세션을 읽는 동안은 막대형
  ///       "개굴이와 이야기를 준비하고 있어요"(15e)를 보이고, 읽으면 막대를
  ///       끝까지 채운 뒤 대화로 넘긴다. 처음 읽기에 실패하면 다시 불러오기.
  @override
  Widget build(BuildContext context) {
    final blocked = _busy || _pending != null;
    return PopScope(canPop: _allowPop,
        onPopInvokedWithResult: (didPop, result) { if (!didPop) _leave(); },
        child: Scaffold(backgroundColor: AppColors.background,
          resizeToAvoidBottomInset: true,
          appBar: conversationAppBar(title: _completion ? '다 읽은 이야기' : '이야기', onBack: _busy ? null : _leave),
          // 세션을 읽기 전: 준비 중(막대형) 또는 다시 불러오기
          body: _doc == null || !_prepared
              ? Center(child: _doc != null || _error == null ? Padding(padding: const EdgeInsets.only(bottom: 80),
            child: LoadingProgressScene.waiting(key: const ValueKey('conversation-preparing'),
              title: '개굴이와 이야기를\n준비하고 있어요', message: '책 정보를 살펴보는 중 · · ·',
              done: _doc != null, onFinished: () { if (mounted) setState(() => _prepared = true); }))
              : Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: AppColors.inkBrown))),
            TextButton(onPressed: _load, child: const Text('다시 불러오기'))]))
              : SafeArea(top: false, child: LayoutBuilder(builder: (context, bounds) => Column(children: [
            if (_busy) const LinearProgressIndicator(minHeight: 3, color: AppColors.sage),
            // 대화 밖 오류 안내와 다시 불러오기(대화 요청 실패는 대화 화면 안에 보인다)
            if (_error != null && _pending == null) ConstrainedBox(constraints: BoxConstraints(maxHeight: bounds.maxHeight * .42),
                child: SingleChildScrollView(child: Container(width: double.infinity, color: AppColors.background,
                    padding: const EdgeInsets.all(12), child: Column(children: [
                      Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                      TextButton(onPressed: _busy ? null : _recoverAfterFailure, child: const Text('저장된 대화 다시 불러오기')),
                    ])))),
            // → 로직 이동: ConversationChat()
            Expanded(child: _chat(blocked)),
          ]))),
        ));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:30 · 박건준
  /// 함수: _chat
  /// 목적: 성격 띠와 대화 화면을 그리고 대화 화면의 버튼을 요청으로 잇는다
  ///       (개굴이 말 신고는 `ReadingApi.reportReply`).
  ///       이전 대화는 "이전 대화 처음부터 보기"(`_history`) 하나로 본다.
  ///       "어제 이야기 이어서"로 연 세션(`carryOver`)의 이전 세션도 같은
  ///       책 세션이라 거기 들어 있다. 대화 위에는 오늘 날짜 구분선을
  ///       둔다. 머리말 칩은 "N번째 이야기"(마무리 대화는 "다 읽은 이야기")다.
  /// 인자: blocked — 요청 처리 중이면 true
  Widget _chat(bool blocked) {
    final messages = (_doc!['messages'] as List).cast<Map>();
    final carry = _doc!['carryOver'];
    final previousId = carry is Map ? readingText(carry['sessionId']) : '';
    // → 로직 이동: PreviousConversation()(이전 세션 메시지는 읽기만 한다)
    final earlier = previousId.isEmpty || previousId.contains('/') ? null : PreviousConversation(
        key: ValueKey('previous-$previousId'), previousDate: readingText((carry as Map)['date']),
        todayDate: readingText(_doc!['date']),
        load: () async => (await SessionRepository().read(widget.uid, previousId)).messages);
    return FutureBuilder<Map<String, dynamic>>(
        future: _bookInfoFuture ??= _bookInfo(),
        builder: (context, snapshot) {
          final book = snapshot.data ?? const <String, dynamic>{};
          final cover = readingText(book['cover']);
          return Column(children: [
            _toneBar(blocked),
            // → 로직 이동: ConversationChat()
            Expanded(child: ConversationChat(messages: messages, controller: _answer, reveal: _reveal, poses: _poses,
                blocked: blocked, thinking: _busy && _pending != null,
                pendingText: _pending?['message'] as String?,
                failed: _error != null && !_busy && _pending != null,
                failureText: _error ?? '',
                onRetry: _pending != null ? () => _send() : null,
                locked: _doc!['crisisLocked'] == true, onFinish: _leave,
                onChoice: _sendChoice, onContinue: _continueConversation,
                bookTitle: readingText(_doc!['bookTitle']), author: readingText(_doc!['author']),
                publisher: readingText(book['publisher']),
                coverUrl: widget.initialCoverUrl.isNotEmpty ? widget.initialCoverUrl : cover,
                draftLabel: _completion ? '다 읽은 이야기 만들기' : '이야기 만들기', earlier: earlier,
                storyLabel: _completion ? '다 읽은 이야기'
                    : _storyOrder == null || _storyOrder! < 1 ? '' : '${storyOrdinal(_storyOrder!)} 이야기',
                // 처음부터 보기는 읽기만 해서 답을 기다리는 중에도 연다. 버튼이
                // 사라지면 이어보기가 대신 나타나 깜박이므로 늘 넘긴다(15b)
                todayLabel: _todayLabel(), onHistory: _history,
                onSend: _sendAnswer,
                onTopic: _differentQuestion, onDraft: _draft,
                // → 로직 이동: ReadingApi.reportReply()
                onReport: (order, reason, note) => ReadingApi.reportReply(sessionId: widget.sessionId,
                    order: order, reason: reason, note: note))),
          ]);
        });
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:45 · 박건준
  /// 함수: _toneBar
  /// 목적: 대화 위 얇은 띠("T 개굴이와 이야기 중 · 바꾸기 ›"). 지금 성격의
  ///       캐릭터 그림과 이름을 보여 주고 누르면 바꾸기 창(이야기 10)을 연다.
  ///       글씨는 검정 13 medium·11 regular다(피그마 글자값 표 "이야기 3",
  ///       15g. 띠 바탕만 성격 색).
  /// 인자: blocked — 요청 처리 중이면 true
  Widget _toneBar(bool blocked) => Material(
    color: _tone.bg,
    child: InkWell(
      key: const ValueKey('conversation-tone-bar'),
      onTap: blocked ? null : _changeTone,
      child: Padding(
        // 띠 높이 41, 이름 왼쪽 37·바꾸기 오른쪽 18(피그마 배치값 표 "이야기 3")
        padding: const EdgeInsets.fromLTRB(12, 9.5, 18, 9.5),
        child: Row(children: [
          Image.asset(_tone.image, width: 22, height: 22, fit: BoxFit.contain, excludeFromSemantics: true,
              filterQuality: FilterQuality.medium),
          const SizedBox(width: 3),
          Expanded(child: Text('${_tone.withWa} 이야기 중',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.black))),
          const Text('바꾸기 ›', style: TextStyle(fontSize: 11, color: AppColors.black)),
        ]),
      ),
    ),
  );

  /// 작성: 2026-12-09 11:44 · 박건준
  /// 함수: _todayLabel
  /// 목적: 대화 위 날짜 구분선 문구("오늘 · 12월 9일의 이야기"). 오늘이 아닌
  ///       세션이면 "오늘 · "을 붙이지 않는다.
  String _todayLabel() {
    final date = readingText(_doc!['date']);
    final day = storyDayLabel(date);
    if (day.isEmpty) return '';
    return date == kstToday() ? '오늘 · $day의 이야기' : '$day의 이야기';
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _bookInfo
  /// 목적: 이 대화와 연결된 서재 책 문서를 읽는다(넘겨받은 `bookId` → 세션의
  ///       `bookId`). 10초 안에 읽지 못하면 빈 값이다.
  /// 반환: 책 문서 필드. 읽지 못하면 빈 맵
  Future<Map<String, dynamic>> _bookInfo() async {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return {};
    try {
      final id = widget.bookId ?? readingText(_doc?['bookId']);
      if (id.isEmpty || id.contains('/')) return {};
      final book = await ShelfRepository().books(widget.uid).doc(id).get().timeout(const Duration(seconds: 10));
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) return {};
      return book.data() ?? {};
    } catch (_) {
      // 머리말용 정보가 없어도 대화를 막지 않는다
      return {};
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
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
    await _send({'message': choices[index].value, 'choiceIndex': index});
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 09:50 · 박건준
  /// 함수: _continueConversation
  /// 목적: 이야기 제안 뒤 "조금 더 이야기하고 싶어"를 보낸다.
  Future<void> _continueConversation() async {
    if (_answer.text.trim().isNotEmpty) {
      setState(() => _error = '입력 중인 답변을 먼저 보내 주세요.');
      return;
    }
    await _send({'message': conversationContinueRequest});
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _differentQuestion
  /// 목적: "다른 질문을 해 줘"를 보낸다. 입력 중인 글이 있으면 버릴지 묻는다.
  Future<void> _differentQuestion() async {
    if (_answer.text.trim().isNotEmpty &&
        !await _confirm('입력 중인 답변을 보내지 않고 다른 질문을 받아볼까요?')) {
      return;
    }
    if (!mounted) return;
    await _send({'message': conversationQuestionRequest});
  }
}

/// 작성: 기존 개발팀
/// 클래스: ReadingMyPage
/// 목적: 마이페이지 탭. 독서 기록을 구독해 남긴 이야기 수, 다 읽은 책 수를
///       계산하고 `MyPage`에 넘긴다.
class ReadingMyPage extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:34 · 박건준
  /// 함수: ReadingMyPage
  /// 목적: 마이페이지 탭을 만든다.
  /// 인자: uid — 사용자 id. null이면 로그아웃 상태
  ///       onLogin — 로그인이 필요할 때 부른다
  ///       onLogout — 로그아웃할 때 부른다
  ///       onAllStories — 남긴 이야기 통계를 누르면 부른다
  const ReadingMyPage({super.key, required this.uid, required this.onLogin,
    required this.onLogout, required this.onAllStories});
  final String? uid;
  final VoidCallback onAllStories;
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
  /// 수정: 2026-12-14 20:25 · 박건준
  /// 함수: _page
  /// 목적: 독서 기록으로 마이페이지 값을 계산한다.
  ///       - 남긴 이야기: 다 만든 하루 카드 수
  ///       - 다 읽은 책: 서재에서 다 읽음 상태인 책 수(같은 책은 한 번)
  /// 인자: context — 화면 위치
  ///       state — 독서 기록 읽기 상태
  Widget _page(BuildContext context, ReadingHistoryState state) {
    final saved = state.history.saved;
    final error = state.reviewsError != null ? '이야기 목록을 불러오지 못했어요. ${ReadingApi.error(state.reviewsError!)}'
        : state.booksError != null ? '책 표지를 불러오지 못했어요. ${ReadingApi.error(state.booksError!)}' : null;
    // → 로직 이동: MyPage()
    return MyPage(onLogin: widget.onLogin, onLogout: widget.onLogout,
      onAllStories: widget.onAllStories,
      reviewCount: state.reviewsLoading || state.reviewsError != null || widget.uid == null ? null : saved.length,
      // 추천 근거에는 이야기를 남긴 안 읽은 책도 있어, 다 읽은 책 수는 서재의
      // 다 읽음 상태로 센다
      completedBooks: widget.uid == null || state.booksLoading || state.booksError != null ? null
          : state.history.books.where((book) => book.completed)
          .map((book) => book.book.id.isEmpty ? book.documentId : book.book.id).toSet().length,
      recordsError: error,
    );
  }
}
