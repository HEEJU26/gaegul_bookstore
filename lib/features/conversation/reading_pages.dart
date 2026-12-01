import 'dart:async';
import 'conversation_chat.dart';
import 'conversation_entry.dart';
import 'conversation_turn.dart';
import 'previous_conversation.dart';
import '../../core/data/session_repository.dart';
import '../../core/server/server_api.dart';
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
import '../../core/design/app_colors.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 클래스: ConversationWorkspace
/// 목적: 개굴이 대화 화면(09단계 전 이름 `ReviewWorkspace`). 대화 세션 하나를
///       보여 준다.
///       - 책 이야기 입구(`ConversationEntry`) → 개굴이 대화(`ConversationChat`)
///       - "이야기 만들기"를 누르면 하루 카드 화면(`DailyCardPage`)으로,
///         마무리 대화(completion)면 다 읽은 이야기 화면(`BookCardPage`)으로
///         가서 서버가 카드를 만든다
///       카드 보기·편집·삭제는 카드 화면이 맡는다. 요청은 `ReadingApi`로 보내고
///       저장 뒤 서버의 세션을 다시 읽어 화면을 맞춘다.
class ConversationWorkspace extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: ConversationWorkspace
  /// 목적: 대화 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       sessionId — 대화 세션 id
  ///       initialCoverUrl — 처음 보일 표지 주소
  ///       bookId — 서재 책 문서 id. 모르면 null(세션 값을 쓴다)
  ///       previousConversationAt — 마지막으로 감상을 나눈 시각. 입구에 보인다
  const ConversationWorkspace({super.key, required this.uid, required this.sessionId, this.initialCoverUrl = '',
    this.bookId, this.previousConversationAt});
  final String uid, sessionId;
  final String initialCoverUrl;
  final String? bookId;
  final DateTime? previousConversationAt;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 대화 상태를 가진 `_ConversationWorkspaceState`를 만든다.
  @override
  State<ConversationWorkspace> createState() => _ConversationWorkspaceState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 클래스: _ConversationWorkspaceState
/// 목적: 세션(메시지 포함), 입력 글, 보낼 요청, 입구·대화 단계, 성격을
///       관리한다.
class _ConversationWorkspaceState extends State<ConversationWorkspace> {
  /// 마지막 개굴이 답을 글자씩 보여 주는 제어기
  final _reveal = ReplyRevealController();

  /// 답마다 개굴이 그림을 고르는 고르개
  final _poses = FrogPoseController();

  /// `_loadedOnce`: 한 번이라도 세션을 읽었다. `_enteredChat`: 입구에서 대화로
  /// 들어왔다
  bool _loadedOnce = false, _enteredChat = false;

  /// 대화 입력칸
  final _answer = TextEditingController();

  /// 서버에서 마지막으로 읽은 세션(메시지 포함). 읽기 전이면 null
  Map<String, dynamic>? _doc;

  /// 보냈지만 결과를 확인하지 못한 대화 요청. 다시 보낼 때 같은 요청 id를 쓴다
  Map<String, dynamic>? _pending;

  /// 서재 책 정보를 한 번만 읽는 작업
  Future<Map<String, dynamic>>? _bookInfoFuture;

  /// `_busy`: 요청 중. `_allowPop`: 뒤로 가기를 허락했다
  bool _busy = false, _allowPop = false;

  /// 마지막 오류 문구
  String? _error;

  /// 지금 이야기하는 개굴이 성격
  GaegulTone _tone = GaegulTone.basic;

  /// 이 화면에서 성격 고르기 창을 이미 띄웠으면 true
  bool _tonePickerShown = false;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 세션과 저장된 성격을 읽기 시작한다.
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
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: dispose
  /// 목적: 제어기와 입력칸을 정리한다. 대화에 들어왔던 화면이면 대화 세션을
  ///       마친다(서버가 여운 질문을 저장하고 하루 카드를 만든다. 기다리지 않고
  ///       실패해도 무시).
  @override
  void dispose() {
    if (_enteredChat && _doc?['status'] == 'active') {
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
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _showReply
  /// 목적: 마지막 개굴이 답을 보여 주기 제어기에 넘긴다. 답 id는 세션·메시지
  ///       수·입장 여부로 만든다.
  /// 인자: doc — 세션(메시지 포함)
  ///       animate — 글자씩 보여 주면 true
  void _showReply(Map<String, dynamic> doc, {required bool animate}) {
    final messages = (doc['messages'] as List).cast<Map>();
    if (messages.isEmpty) return;
    final last = messages.lastWhere((m) => m['role'] == 'assistant', orElse: () => messages.last);
    _reveal.show(id: [widget.sessionId, messages.length, _enteredChat].join('/'),
        text: last['content'] as String? ?? '', animate: animate);
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _load
  /// 목적: 서버에서 세션과 메시지를 읽어 화면을 맞춘다
  ///       (`ReadingApi.loadConversation`).
  /// 반환: 없음. 실패하면 `_error`에 문구를 채운다
  Future<void> _load() async {
    setState(() { _busy = true; _error = null; });
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      // → 로직 이동: ReadingApi.loadConversation()
      final loaded = await ReadingApi.loadConversation(widget.uid, widget.sessionId);
      if (loaded == null) throw StateError('missing');
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      if (!mounted) return;
      _showReply(loaded, animate: _enteredChat && !_loadedOnce && (loaded['messages'] as List).length == 1);
      _loadedOnce = true;
      setState(() => _doc = loaded);
    } catch (e) { if (mounted) setState(() => _error = ReadingApi.error(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _send
  /// 목적: 대화 요청 하나를 보내고 결과를 서버에서 다시 읽어 화면을 맞춘다.
  ///       다시 시도하면 처음 만든 요청 id를 쓴다.
  /// 인자: fields — 보낼 말(`message`)과 선택지 순번(`choiceIndex`)
  /// 반환: 없음. 실패하면 `_error`에 문구를 채우고, 다시 보내도 안 되는
  ///       오류면 요청을 버린다
  Future<void> _send([Map<String, dynamic> fields = const {}]) async {
    if (_busy || _doc == null) return;
    _reveal.finish();
    // 서버 중복 요청 처리에 쓰는 UUID. 다시 보낼 때는 `_pending`의 같은 값을 쓴다
    _pending ??= {'requestId': ServerApi.newRequestId(), ...fields};
    setState(() { _busy = true; _error = null; });
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      // → 로직 이동: ReadingApi.chat()
      await ReadingApi.chat(sessionId: widget.sessionId, message: _pending!['message'] as String,
        choiceIndex: _pending!['choiceIndex'] as int?, requestId: _pending!['requestId'] as String,
        locked: _doc!['crisisLocked'] == true);
      final loaded = await ReadingApi.loadConversation(widget.uid, widget.sessionId);
      if (loaded == null) throw StateError('missing');
      if (!mounted) return;
      _showReply(loaded, animate: true);
      setState(() { _doc = loaded; _answer.clear(); _pending = null; });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ReadingApi.conversationError(e);
          if (!ReadingApi.canRetry(e)) _pending = null;
        });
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
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _recoverAfterFailure
  /// 목적: 실패 뒤 서버에 저장된 대화를 다시 읽는다. 요청이 실제로는 저장됐으면
  ///       입력칸을 비운다.
  Future<void> _recoverAfterFailure() async {
    if (_busy) return;
    final pending = _pending;
    await _load();
    if (!mounted || _error != null) return;
    setState(() {
      if (pending != null && _lastUserSaid(pending['message'])) _answer.clear();
      _pending = null;
    });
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
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _draft
  /// 목적: 카드 화면으로 가서 서버가 카드를 만들게 한다. 감상이 없거나 입력 중인
  ///       글이 있으면 안내만 한다.
  ///       - 읽는 동안의 대화: 하루 카드(`DailyCardPage`)
  ///       - 마무리 대화: 다 읽은 이야기(`BookCardPage`)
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
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _history
  /// 목적: 이전 대화 전체를 아래 창으로 보여 준다(나·개굴이 순서대로).
  void _history() {
    final messages = (_doc!['messages'] as List).cast<Map>();
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
        backgroundColor: AppColors.background, builder: (_) => SafeArea(child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .65,
          child: ListView.builder(padding: const EdgeInsets.all(20), itemCount: messages.length,
            itemBuilder: (_, i) => Padding(padding: const EdgeInsets.only(bottom: 18), child: Text(
                '${messages[i]['role'] == 'user' ? '나' : '개굴이'}\n${messages[i]['content']}', style: const TextStyle(height: 1.6))),
          ),
        )));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: build
  /// 목적: 앱 바(뒤로, 제목, 기록 메뉴)와 입구 또는 대화 화면을 그린다. 뒤로
  ///       가기는 `_leave`로 확인한다.
  @override
  Widget build(BuildContext context) {
    final blocked = _busy || _pending != null;
    final entry = !_enteredChat;
    return PopScope(canPop: _allowPop,
        onPopInvokedWithResult: (didPop, result) { if (!didPop) _leave(); },
        child: Scaffold(backgroundColor: AppColors.background,
          resizeToAvoidBottomInset: true,
          appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
              elevation: 0, scrolledUnderElevation: 0, centerTitle: true, foregroundColor: AppColors.inkBrown,
              leading: IconButton(onPressed: _busy ? null : _leave, icon: const Icon(Icons.chevron_left)),
              toolbarHeight: 54,
              shape: entry ? null : const Border(bottom: BorderSide(color: AppColors.line)),
              title: Text(entry ? '책 이야기' : _completion ? '다 읽은 이야기 나누기' : '이야기 나누기',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF393B34))),
              actions: [
                // 기록 메뉴: 개굴이 바꾸기, 이전 대화 보기
                if (_doc != null && !entry) PopupMenuButton<String>(enabled: !blocked, tooltip: '기록 메뉴',
                    onSelected: (value) { if (value == 'history') { _history(); } else if (value == 'tone') { _changeTone(); } },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'tone', child: Text('${_tone.emoji} 개굴이 바꾸기')),
                      const PopupMenuItem(value: 'history', child: Text('이전 대화 보기')),
                    ]),
              ]),
          // 세션을 읽기 전: 준비 중 또는 다시 불러오기
          body: _doc == null
              ? Center(child: _error == null ? Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/images/frog_reading.png', width: 100, height: 100,
                errorBuilder: (_, _, _) => const Icon(Icons.menu_book, size: 60, color: AppColors.sage)),
            const SizedBox(height: 16),
            const Text('책과 대화를 준비하고 있어…', style: TextStyle(color: AppColors.inkBrown)),
            const SizedBox(height: 16), const CircularProgressIndicator(color: AppColors.sage),
          ]) : Column(mainAxisSize: MainAxisSize.min, children: [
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
            // → 로직 이동: ConversationEntry() / ConversationChat()
            Expanded(child: entry ? _conversationEntry(blocked) : _chat(blocked)),
          ]))),
        ));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _conversationEntry
  /// 목적: 책 이야기 입구를 그린다. 서재 책 정보로 표지와 읽음 상태를 채운다.
  /// 인자: blocked — 요청 처리 중이면 true
  Widget _conversationEntry(bool blocked) => FutureBuilder<Map<String, dynamic>>(
      future: _bookInfoFuture ??= _bookInfo(),
      builder: (context, snapshot) {
        final book = snapshot.data ?? const <String, dynamic>{};
        final messages = (_doc!['messages'] as List).cast<Map>();
        // 세션 미리보기의 마지막 감상 시각. 감상이 없으면 넘겨받은 시각
        final preview = _doc!['preview'];
        final last = messages.any(isConversationMaterial) && preview is Map
            ? _bookDate(preview['lastTalkAt']) : widget.previousConversationAt;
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
  /// 수정: 2026-12-01 14:30 · 박건준
  /// 함수: _chat
  /// 목적: 성격 띠와 대화 화면을 그리고 대화 화면의 버튼을 요청으로 잇는다.
  ///       "어제 이야기 이어서"로 연 세션(`carryOver`)이면 대화 위에 이전
  ///       대화 영역(접힘, 날짜 구분선)을 둔다.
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
                onSend: () => _send({'message': _answer.text.trim()}),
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
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _continueConversation
  /// 목적: 이야기 제안 뒤 "조금 더 이야기하고 싶어"를 보낸다.
  Future<void> _continueConversation() async {
    if (_answer.text.trim().isNotEmpty) {
      setState(() => _error = '입력 중인 답변을 먼저 보내 줘.');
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
  /// 수정: 2026-12-01 02:24 · 박건준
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
