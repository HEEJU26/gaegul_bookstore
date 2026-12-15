import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/app_navigation.dart';
import '../../core/widgets/app_artwork.dart';
import '../story/story_book_header.dart';
import 'reply_reveal.dart';
import 'frog_pose_controller.dart';
import 'conversation_turn.dart';
import 'previous_conversation.dart' show ConversationDateDivider;
import 'reply_report_sheet.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
export 'conversation_turn.dart' show conversationQuestionRequest;

/// 작성: 기존 개발팀
/// 함수: hasConversationReply
/// 목적: 대화에 실제 감상이 하나라도 있는지 알려 준다.
/// 인자: messages — 대화 메시지
bool hasConversationReply(Iterable<Map> messages) => messages.any(isConversationMaterial);

/// 작성: 2026-12-15 00:10 · 박건준
/// 변수: _historyInk, _materialInk, _bubbleLine
/// 목적: 대화 화면에서만 쓰는 색(피그마 글자값 표 "이야기 3", 15g).
///       - _historyInk: "이전 대화 처음부터 보기" 글씨 `#766B5A`
///       - _materialInk: "이야기 만들기 · 재료 N/5" 글씨 `#747474`
///       - _bubbleLine: 개굴이 말풍선·선택지 칩 테두리 `#B9AC99`(부록 도형 색)
const _historyInk = Color(0xFF766B5A); // 이전 대화 버튼
const _materialInk = Color(0xFF747474); // 이야기 만들기 버튼
const _bubbleLine = Color(0xFFB9AC99); // 말풍선·칩 테두리

/// 작성: 2026-12-15 01:44 · 박건준
/// 변수: _makeFill, _inputLine
/// 목적: 대화 아래 도형 색(피그마 배치값 표 "이야기 3", 15g).
///       - _makeFill: 권하기 전 "이야기 만들기" 버튼 바탕 `#ECEBE6`
///       - _inputLine: 입력칸 테두리·꺼진 보내기 동그라미 `#A6A6A6`
const _makeFill = Color(0xFFECEBE6); // 이야기 만들기 버튼 바탕
const _inputLine = Color(0xFFA6A6A6); // 입력칸 테두리

/// 작성: 기존 개발팀
/// 수정: 2026-12-10 15:00 · 박건준
/// 클래스: ConversationChat
/// 목적: 개굴이 대화 화면. 책 머리말("N번째 이야기", 이전 대화 처음부터
///       보기), 대화 기록(개굴이 첫 인사 연출, 말풍선, 반대편 표시, 인용
///       강조, 위기 안내, 개굴이 말을 길게 누르면 신고·복사), 선택지 칩,
///       "다른 질문 받기" 칩, "이야기 만들기" 알약, 입력창을 그린다. 위기
///       안내로 잠기면 입력 대신 "대화 마치기"만 보인다. 이어서 연 대화라도 "이전 대화 처음부터 보기"가
///       있으면 이전 대화 영역(`earlier`)은 그리지 않고 날짜 구분선만 둔다
///       (이전 대화 버튼은 하나, 15b). 데이터 저장은 부르는 쪽
///       (`ConversationWorkspace`)이 맡는다.
class ConversationChat extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-10 15:00 · 박건준
  /// 함수: ConversationChat
  /// 목적: 대화 화면을 만든다.
  /// 인자: messages — 저장된 대화 메시지
  ///       controller — 입력창 글
  ///       reveal — 마지막 개굴이 답을 글자씩 보여 주는 제어기
  ///       poses — 답마다 개굴이 그림을 고르는 고르개
  ///       blocked — 요청 처리 중이면 true(입력·버튼을 막는다)
  ///       thinking — 개굴이 답을 기다리는 중이면 true
  ///       onSend — 보내기를 누르면 부른다
  ///       onTopic — "다른 질문 받기"를 누르면 부른다
  ///       onDraft — "이야기 만들기"를 누르면 부른다
  ///       onChoice — 선택지 칩을 누르면 그 순번으로 부른다
  ///       onContinue — 이야기 제안 뒤 "조금 더 이야기할래"를 누르면 부른다
  ///       onRetry — 실패한 답을 다시 보낼 때 부른다
  ///       `bookTitle`, `author`, `publisher`, `coverUrl` — 책 머리말 정보
  ///       pendingText — 보냈지만 아직 저장되지 않은 사용자 말
  ///       failed — 마지막 요청이 실패했으면 true
  ///       failureText — 실패 안내 문구
  ///       locked — 위기 안내로 대화를 멈췄으면 true(입력·칩·버튼 대신 "대화
  ///       마치기")
  ///       onFinish — "대화 마치기"를 누르면 부른다
  ///       draftLabel — 이야기 만들기 버튼 이름(마무리 대화는 "다 읽은 이야기
  ///       만들기")
  ///       earlier — 대화 기록 맨 위에 둘 이전 대화 영역. 없으면 null.
  ///       onHistory가 있으면 그리지 않는다(같은 대화를 처음부터 보기로 본다)
  ///       storyLabel — 머리말 칩("두 번째 이야기"). 비면 칩 없음
  ///       onHistory — "이전 대화 처음부터 보기"를 누르면 부른다. null이면
  ///       버튼 없음
  ///       todayLabel — 이전 대화 영역을 그리지 않을 때 대화 위 날짜 구분선 문구.
  ///       비면 구분선 없음
  ///       onReport — 개굴이 말을 신고한다(메시지 순서·사유·메모). null이면
  ///       길게 누른 메뉴에 신고하기가 없다(복사하기만)
  const ConversationChat({super.key, required this.messages, required this.controller,
    required this.reveal, required this.poses, required this.blocked, required this.thinking,
    required this.onSend, required this.onTopic, required this.onDraft,
    this.onChoice, this.onContinue, this.onRetry,
    this.bookTitle = '', this.author = '', this.publisher = '', this.coverUrl = '',
    this.pendingText, this.failed = false, this.failureText = '', this.locked = false, this.onFinish,
    this.draftLabel = '이야기 만들기', this.earlier, this.storyLabel = '', this.onHistory, this.todayLabel = '',
    this.onReport});
  final List<Map> messages;
  final TextEditingController controller;
  final ReplyRevealController reveal;
  final FrogPoseController poses;
  final bool blocked, thinking, failed, locked;
  final String bookTitle, author, publisher, coverUrl, failureText, draftLabel, storyLabel, todayLabel;
  final String? pendingText;
  final VoidCallback onSend, onTopic, onDraft;
  final ValueChanged<int>? onChoice;
  final VoidCallback? onContinue, onRetry, onFinish, onHistory;
  final Widget? earlier;
  final Future<void> Function(int order, String reason, String note)? onReport;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 스크롤·연출 상태를 가진 `_ConversationChatState`를 만든다.
  @override State<ConversationChat> createState() => _ConversationChatState();
}

/// 작성: 기존 개발팀
/// 클래스: _ConversationChatState
/// 목적: 대화 기록 스크롤(맨 아래 따라가기), 첫 인사 연출, 생각 중 표시,
///       선택지·보내기 가능 여부를 관리한다.
class _ConversationChatState extends State<ConversationChat> {
  /// 대화 기록 스크롤
  final _scroll = ScrollController();

  /// 입력창 초점
  final _focus = FocusNode();

  /// 첫 인사를 글자씩 보여 주는 제어기
  final _greeting = ReplyRevealController();

  /// `_openingTimer`: 첫 인사 뒤 첫 질문을 띄우는 시계(0.5초).
  /// `_thinkingTimer`: 8초 넘게 기다리면 "조금만 기다려 줘"로 바꾸는 시계.
  /// `_slowerTimer`: 25초 넘게 기다리면 "자세히 생각하느라"로 바꾸는 시계
  Timer? _openingTimer, _thinkingTimer, _slowerTimer;

  /// `_follow`: 맨 아래를 따라가면 true. `_scrollScheduled`: 맨 아래 이동을
  /// 예약했다. `_openingReady`: 첫 질문까지 보였다. `_slow`: 답이 늦다(8초).
  /// `_slower`: 답이 아주 늦다(25초, 생각 모델의 긴 설명 답)
  bool _follow = true, _scrollScheduled = false, _openingReady = true, _slow = false, _slower = false;

  /// 지난번에 읽은 키보드 높이(앱 셸이 내려 준다, 15j). 0에서 커지면 키보드가
  /// 올라온 것이다
  double _keyboard = 0;

  /// 작성: 기존 개발팀
  /// 함수: _opening
  /// 목적: 아직 개굴이 첫 메시지만 있는 처음 상태인지 알려 준다.
  bool get _opening => widget.messages.length == 1 && widget.messages.first['kind'] == 'opening';

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:29 · 박건준
  /// 함수: initState
  /// 목적: 제어기를 듣기 시작하고, 개굴이 그림 목록을 읽고, 처음 상태면 첫
  ///       프레임 뒤 첫 인사 연출을 시작한다. 입력칸을 누르면(포커스) 최근
  ///       대화로 내린다(따라가기 중일 때만, 15j).
  @override void initState() {
    super.initState();
    widget.reveal.addListener(_revealChanged);
    _greeting.addListener(_greetingChanged);
    _focus.addListener(_focusChanged);
    _openingReady = !_opening;
    _assets();
    _syncThinking();
    if (_opening) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _startOpening(); });
    _bottom();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:29 · 박건준
  /// 함수: didChangeDependencies
  /// 목적: 움직임 줄이기 설정을 첫 인사 연출에 반영한다. 키보드가 올라오면
  ///       최근 대화와 선택지가 보이게 맨 아래로 내린다(따라가기 중일 때만).
  ///       키보드 높이는 앱 셸이 바깥 값으로 내려 준다. 안쪽 Navigator의
  ///       본문은 키보드 높이가 늘 0이라서다(15j).
  @override void didChangeDependencies() {
    super.didChangeDependencies();
    _greeting.setReducedMotion(MediaQuery.disableAnimationsOf(context));
    final keyboard = AppNavigationScope.keyboardInsetOf(context);
    if (keyboard > _keyboard && _follow) _bottom();
    _keyboard = keyboard;
  }

  /// 작성: 2026-12-15 10:29 · 박건준
  /// 함수: _focusChanged
  /// 목적: 입력칸을 누르면 최근 대화로 내린다(따라가기 중일 때만, 15j).
  void _focusChanged() {
    if (_focus.hasFocus && _follow) _bottom();
  }

  /// 작성: 기존 개발팀
  /// 함수: _startOpening
  /// 목적: 첫 인사를 글자씩 보여 주기 시작한다.
  void _startOpening() {
    if (!_opening) return;
    widget.reveal.finish();
    _greeting.show(id: 'greeting', text: widget.messages.first['greeting'] as String? ?? '', animate: true);
    _greetingChanged();
  }

  /// 작성: 기존 개발팀
  /// 함수: _greetingChanged
  /// 목적: 첫 인사가 다 보이면 0.5초 뒤 첫 질문을 글자씩 보여 준다.
  void _greetingChanged() {
    if (_follow) _bottom();
    if (_greeting.isRevealing || _openingReady || _openingTimer != null) return;
    _openingTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() => _openingReady = true);
      if (_opening) {
        widget.reveal.show(id: 'opening-question',
        text: widget.messages.first['content'] as String, animate: true);
      }
      _bottom();
    });
  }

  /// 작성: 기존 개발팀
  /// 함수: _assets
  /// 목적: 앱에 든 그림 목록을 읽어 개굴이 그림 후보를 정한다. 실패하면 기본
  ///       그림으로 대화를 이어 간다.
  Future<void> _assets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      if (mounted) setState(() => widget.poses.useAvailableAssets(manifest.listAssets()));
    } catch (_) { /* 기본 그림으로 대화를 이어 간다 */ }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 08:46 · 박건준
  /// 함수: _syncThinking
  /// 목적: 생각 중이면 8초·25초 시계를 걸어 늦을 때 안내를 바꾼다.
  void _syncThinking() {
    _thinkingTimer?.cancel();
    _slowerTimer?.cancel();
    _slow = _slower = false;
    if (widget.thinking) {
      _thinkingTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && widget.thinking) setState(() => _slow = true);
    });
      _slowerTimer = Timer(const Duration(seconds: 25), () {
        if (mounted && widget.thinking) setState(() => _slower = true);
      });
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _revealChanged
  /// 목적: 답이 글자씩 늘 때마다 맨 아래를 따라가고 다시 그린다.
  void _revealChanged() {
    if (_follow) _bottom();
    if (mounted) setState(() {});
  }

  /// 작성: 기존 개발팀
  /// 함수: _bottom
  /// 목적: 다음 프레임에 대화 기록을 맨 아래로 내린다(따라가기 중일 때만, 한
  ///       프레임에 한 번).
  void _bottom() {
    if (_scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!mounted || !_follow || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// 작성: 기존 개발팀
  /// 함수: didUpdateWidget
  /// 목적: 제어기·생각 중 상태가 바뀌면 다시 연결하고, 메시지가 늘면 맨
  ///       아래로 내린다.
  /// 인자: old — 이전 위젯
  @override void didUpdateWidget(covariant ConversationChat old) {
    super.didUpdateWidget(old);
    if (old.reveal != widget.reveal) {
      old.reveal.removeListener(_revealChanged);
      widget.reveal.addListener(_revealChanged);
    }
    if (old.thinking != widget.thinking) _syncThinking();
    if (!_opening) { _openingReady = true; _openingTimer?.cancel(); }
    if (_follow && (old.messages.length != widget.messages.length || old.thinking != widget.thinking ||
        old.pendingText != widget.pendingText)) {
      _bottom();
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:29 · 박건준
  /// 함수: dispose
  /// 목적: 시계·제어기·스크롤·초점을 정리한다.
  @override void dispose() {
    _focus.removeListener(_focusChanged);
    _openingTimer?.cancel(); _thinkingTimer?.cancel(); _slowerTimer?.cancel();
    widget.reveal.removeListener(_revealChanged);
    _greeting.removeListener(_greetingChanged); _greeting.dispose();
    _scroll.dispose(); _focus.dispose();
    super.dispose();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-30 20:29 · 박건준
  /// 함수: _send
  /// 목적: 입력한 답을 보낸다. 막혀 있거나 첫 질문 전이거나 글이 비면 무시한다.
  void _send() {
    if (widget.blocked || widget.locked || !_openingReady || widget.controller.text.trim().isEmpty) return;
    _follow = true; widget.onSend(); _bottom();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-30 20:29 · 박건준
  /// 함수: _choose
  /// 목적: 선택지 칩을 누른 것을 처리한다. "직접 이야기할게"는 입력창으로
  ///       옮기고, 입력 중인 글이 있으면 먼저 보내라고 안내한다.
  /// 인자: index — 칩 순번
  ///       choice — 누른 칩
  void _choose(int index, ConversationChoice choice) {
    if (widget.blocked || widget.locked) return;
    if (choice.kind == 'compose') { _focus.requestFocus(); return; }
    if (widget.controller.text.trim().isNotEmpty) {
      _focus.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('입력 중인 답변을 먼저 보내 주세요.')));
      return;
    }
    _follow = true; _focus.unfocus(); widget.onChoice?.call(index); _bottom();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:15 · 박건준
  /// 함수: build
  /// 목적: 대화 화면 전체를 그린다. 위젯 트리 모양은 높이와 상관없이 늘 같다
  ///       (높이에 따라 스크롤로 감싸면 입력칸이 새로 만들어져 키보드가 닫힌다).
  ///       - 책 머리말은 대화 기록 스크롤의 맨 위 항목이라 대화와 함께
  ///         밀려 올라간다(15j). 위로 스크롤하면 다시 보인다
  ///       - 스크롤 안은 위 묶음(머리말·날짜·대화)과 아래 묶음("이야기
  ///         만들기" 알약·선택지 칩)이다. 대화가 짧으면 아래 묶음이 입력칸
  ///         바로 위에 붙고, 머리말과 첫 대화 사이는 비지 않는다
  ///       - 입력칸은 스크롤 밖 아래에 있어 늘 키보드 바로 위다. 답을 기다리는
  ///         동안에도 쓸 수 있고 보내기만 막는다
  ///       아래쪽은 피그마 이야기 3·10: 오른쪽 "이야기 만들기" 알약, 선택지 칩과
  ///       "다른 질문 받기" 한 줄, 348×50 입력칸(15h S3).
  /// 근거: 기획 — 12c 대표 기기 테스트 "입력칸을 누르면 키보드가 바로 닫힌다",
  ///       15j 대표 기기 확인 "키보드를 올리면 머리말이 대화를 가린다"
  @override Widget build(BuildContext context) {
    final lastAi = widget.messages.lastIndexWhere((m) => m['role'] == 'assistant');
    final last = lastAi < 0 ? const <String, dynamic>{} : widget.messages[lastAi];
    final choices = conversationChoices(last);
    final materials = conversationMaterialCount(widget.messages);
    final canDraft = !widget.blocked && materials > 0;
    final recommend = materials > 0 && last['suggestStory'] == true;
    final chipsReady = !widget.blocked && !widget.locked && _openingReady && !widget.reveal.isRevealing;
    return ColoredBox(color: AppColors.background, child: LayoutBuilder(builder: (context, bounds) {
      final compact = bounds.maxHeight < 340;
      // 자식마다 열쇠를 둬 화면 높이가 바뀌어도 입력칸 위치가 바뀌지 않게 한다
      return Column(children: [
        // 책 머리말과 대화 기록: 사용자가 위로 스크롤하면 맨 아래 따라가기를 멈춘다
        Expanded(key: const ValueKey('conversation-transcript-slot'), child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) { if (_follow) _bottom(); return false; },
          child: NotificationListener<ScrollNotification>(onNotification: (notification) {
            if (notification is UserScrollNotification) _follow = notification.metrics.extentAfter < 80;
            return false;
          }, child: LayoutBuilder(builder: (context, transcript) => SingleChildScrollView(
            key: const ValueKey('conversation-transcript-scroll'),
            controller: _scroll, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.only(bottom: 23),
            // 최소 높이만 정한다. 줄바꿈된 칩과 SelectableText는 실제 높이로 그려야
            // 하며 sliver의 높이 추정에 맡기지 않는다. 남는 높이는 위 묶음과 아래
            // 묶음 사이에 둔다(spaceBetween)
            child: ConstrainedBox(constraints: BoxConstraints(
              minHeight: math.max(0.0, transcript.maxHeight - 23)),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // 위 묶음: 책 머리말 → 날짜 구분선 → 대화
                Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                KeyedSubtree(key: const ValueKey('conversation-heading'), child: _bookHeading()),
                // "이전 대화 처음부터 보기"가 있으면 버튼 아래 끝에서 날짜 선까지
                // 34(피그마 356.6 → 390.5): 누르는 자리 아래 9.25 + 머리말 4 +
                // 0.75 + 구분선 위 12 + 선 가운데 8(15k)
                Padding(padding: EdgeInsets.fromLTRB(23, widget.onHistory != null ? .75 : 14, 27, 0),
                  child: Column(mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // 이전 대화 버튼은 하나만: 처음부터 보기가 있으면 이어보기는 없다
                if (widget.onHistory == null) ?widget.earlier,
                // 날짜 선에서 첫 말풍선 위까지 24(피그마 390.5 → 414.7, 15k)
                if ((widget.earlier == null || widget.onHistory != null) && widget.todayLabel.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(bottom: 4),
                    child: ConversationDateDivider(label: widget.todayLabel)),
                for (var i = 0; i < widget.messages.length; i++) ...[
                  if (widget.messages[i]['greeting'] is String)
                    _assistant(i, transcript.maxWidth - 32,
                      !_openingReady && i == 0 ? ReplyRevealText(controller: _greeting, style: _messageStyle)
                        : Text(widget.messages[i]['greeting'] as String, style: _messageStyle)),
                  if (widget.messages[i]['kind'] == 'opening' && !_openingReady)
                    const Padding(padding: EdgeInsets.only(left: 44, bottom: 18),
                      child: Text('···', style: TextStyle(color: AppColors.accentGreen, fontSize: 24)))
                  else if (widget.messages[i]['role'] == 'assistant' || widget.messages[i]['role'] == 'user')
                    _bubble(i, lastAi, transcript.maxWidth - 32),
                ],
                // 보냈지만 아직 저장되지 않은 말과 실패 안내
                if (widget.pendingText != null) ...[
                  _user(widget.pendingText!, pending: true),
                  if (widget.failed) _assistant(widget.messages.length, transcript.maxWidth - 32,
                    Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(widget.failureText.isNotEmpty ? widget.failureText
                        : '연결이 잠깐 끊겼어요. 잠시 뒤에 다시 보내 주세요.', style: _messageStyle),
                      TextButton(key: const ValueKey('conversation-retry'),
                        onPressed: widget.thinking ? null : widget.onRetry,
                        child: const Text('다시 보내기', style: TextStyle(color: AppColors.accentGreen))),
                    ])),
                ],
                if (widget.thinking) Padding(padding: const EdgeInsets.only(left: 44, bottom: 14),
                  child: Semantics(liveRegion: true, child: Text(_slower ? '자세히 생각하느라 조금 오래 걸려. 곧 답할게…'
                    : _slow ? '조금만 기다려 줘. 네 말을 천천히 읽고 있어…' : '개굴이가 생각 중이야…',
                    style: const TextStyle(fontSize: 12, color: AppColors.accentGreen, height: 1.5)))),
                ])),
                ]),
                // 아래 묶음: 이야기 만들기 알약과 선택지(짧은 대화면 입력칸 바로 위)
                Padding(padding: const EdgeInsets.fromLTRB(23, 0, 27, 0), child: Column(mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // 이야기를 권할 때의 표시
                if (recommend && !widget.thinking && !widget.failed && !widget.locked)
                  const Align(key: ValueKey('conversation-recommend-slot'), alignment: Alignment.centerRight,
                    child: Padding(padding: EdgeInsets.only(bottom: 4),
                      child: Text('🐸 개굴이 추천', key: ValueKey('conversation-story-recommendation'),
                        style: TextStyle(fontSize: 11, color: AppColors.accentGreen, fontWeight: FontWeight.w600)))),
                // 이야기 만들기 작은 알약: 선택지 줄 위 오른쪽(오른쪽 여백 27)
                if (!widget.locked) Align(alignment: Alignment.centerRight,
                  child: _makeStory(recommend: recommend, enabled: canDraft, materials: materials)),
                // 선택지 칩과 "다른 질문 받기"를 한 줄에(x 27.5부터, 마지막 칩)
                if (!widget.locked && _openingReady && widget.pendingText == null && !widget.thinking)
                  Padding(key: const ValueKey('conversation-chips-slot'),
                    padding: const EdgeInsets.only(left: 4.5, top: 9.5),
                    child: Wrap(spacing: 5, runSpacing: 7, children: [
                      if (choices.isNotEmpty && widget.onChoice != null && !recommend)
                        for (var i = 0; i < choices.length; i++) _chip(ValueKey('conversation-choice-$i'),
                          choices[i].label, chipsReady ? () => _choose(i, choices[i]) : null),
                      _chip(const ValueKey('conversation-other-question'),
                        recommend && widget.onContinue != null ? '조금 더 이야기할래' : '다른 질문 받기',
                        icon: recommend && widget.onContinue != null ? null : Icons.sync,
                        widget.blocked ? null : () {
                          _follow = true;
                          if (recommend && widget.onContinue != null) { widget.onContinue!(); } else { widget.onTopic(); }
                        }),
                    ])),
                ])),
              ]))))),
        )),
        // 위기 안내로 멈춘 대화: 입력 대신 마치기만 남긴다
        if (widget.locked) Padding(key: const ValueKey('conversation-finish-slot'), padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(key: const ValueKey('conversation-finish'), onPressed: widget.onFinish,
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(46), shape: const StadiumBorder()),
            child: const Text('대화 마치기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)))),
        // 입력창과 보내기 버튼
        if (!widget.locked) Padding(key: const ValueKey('conversation-input-slot'),
          padding: const EdgeInsets.fromLTRB(27.5, 0, 26.5, 16), child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          // 높이 50 = 테두리 1 + 2 + 보내기 44 + 2 + 1(보내기 가운데 x 350)
          padding: const EdgeInsets.fromLTRB(26.5, 2, 2, 2),
          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: _inputLine),
            borderRadius: AppShapes.panelRadius),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            // 답을 기다리는 동안에도 다음 글은 쓸 수 있다(보내기만 막는다, 15j)
            Expanded(child: TextField(key: const ValueKey('conversation-input'), controller: widget.controller, focusNode: _focus,
              minLines: 1, maxLines: compact ? 2 : 4, maxLength: 1500,
              keyboardType: TextInputType.multiline, textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: 11, height: 1.5, color: AppColors.black),
              decoration: InputDecoration(hintText: '답변을 입력해 주세요.',
                hintStyle: const TextStyle(fontSize: 11, color: AppColors.grayLight), counterText: '', isDense: true,
                filled: false, border: InputBorder.none, enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none, disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12)))),
            ValueListenableBuilder<TextEditingValue>(valueListenable: widget.controller, builder: (_, value, _) {
              final enabled = !widget.blocked && _openingReady && value.text.trim().isNotEmpty;
              return IconButton(tooltip: '답변 보내기', onPressed: enabled ? _send : null,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44), padding: const EdgeInsets.all(11),
                style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                icon: Container(width: 22, height: 22,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: enabled ? AppColors.primary : _inputLine),
                  child: const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 15)));
            }),
          ]))),
      ]);
    }));
  }

  /// 작성: 2026-12-15 08:11 · 박건준
  /// 함수: _makeStory
  /// 목적: "이야기 만들기 · 재료 n/5" 작은 알약(137×40, r20, `#ECEBE6`, 글
  ///       11/400 `#747474`). 이야기를 권하면 초록으로 바꾸고 테두리를 두른다.
  /// 인자: recommend — 개굴이가 이야기 만들기를 권했으면 true
  ///       enabled — 실제 감상이 있고 막히지 않았으면 true
  ///       materials — 지금까지 모인 실제 감상 수
  /// 근거: 기획 — 15h S3(피그마 이야기 3·10)
  Widget _makeStory({required bool recommend, required bool enabled, required int materials}) {
    const goal = conversationRecommendedTurns;
    final label = recommend ? '📝 한 장으로 남기기' : materials == 0 ? widget.draftLabel
      : '${widget.draftLabel} · 재료 ${materials.clamp(0, goal)}/$goal';
    return AnimatedContainer(duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.all(recommend ? 3 : 0),
      decoration: BoxDecoration(color: recommend ? const Color(0xFFDCE6C8) : Colors.transparent,
        borderRadius: BorderRadius.circular(23)),
      child: FilledButton(key: const ValueKey('conversation-make-story'),
        onPressed: enabled ? widget.onDraft : null,
        style: FilledButton.styleFrom(backgroundColor: recommend ? AppColors.primary : _makeFill,
          foregroundColor: recommend ? Colors.white : _materialInk,
          disabledBackgroundColor: _makeFill, disabledForegroundColor: _materialInk,
          minimumSize: const Size(137, 40), padding: const EdgeInsets.symmetric(horizontal: 14),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap, shape: const StadiumBorder()),
        child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.3,
          fontWeight: recommend ? FontWeight.w500 : FontWeight.w400))));
  }

  /// 작성: 2026-12-15 08:11 · 박건준
  /// 함수: _chip
  /// 목적: 대화 아래 칩 하나(높이 39, r19.5, 흰 바탕, 테두리 `#B9AC99`, 글
  ///       11/400 검정). 선택지와 "다른 질문 받기"가 같이 쓴다.
  /// 인자: key — 칩 열쇠
  ///       label — 칩 글
  ///       onPressed — 누르면 부른다(null이면 꺼짐)
  ///       icon — 글 뒤 작은 그림("다른 질문 받기"의 ⟳. 글꼴에 ⟳가 없어 그림으로)
  /// 근거: 기획 — 15h S3(피그마 이야기 3)
  Widget _chip(Key key, String label, VoidCallback? onPressed, {IconData? icon}) => OutlinedButton(key: key,
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.black,
      side: const BorderSide(color: _bubbleLine),
      // 그림이 붙은 칩은 피그마 폭 123에 맞춰 옆 여백을 줄인다
      padding: EdgeInsets.symmetric(horizontal: icon == null ? 26 : 17, vertical: 8),
      minimumSize: const Size(0, 39), tapTargetSize: MaterialTapTargetSize.shrinkWrap, shape: const StadiumBorder()),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: Text(label, textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11, height: 1.35, fontWeight: FontWeight.w400))),
      if (icon != null) ...[const SizedBox(width: 6), Icon(icon, size: 13)],
    ]));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 00:10 · 박건준
  /// 변수: _messageStyle
  /// 목적: 말풍선 글자 모양(11 regular 검정, 피그마 글자값 표 "이야기 3·7", 15g).
  static const _messageStyle = TextStyle(fontSize: 11, height: 1.6, color: AppColors.black);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 08:38 · 박건준
  /// 함수: _bookHeading
  /// 목적: 대화 기록 맨 위 책 머리말. 카드 칸 없이 큰 표지 + 제목·저자 + "N번째
  ///       이야기" 칩, 그 아래 "이전 대화 처음부터 보기" 버튼(피그마 이야기 3).
  ///       대화와 함께 스크롤된다(15j).
  /// 근거: 기획 — 피그마 수정안 D8·D9
  Widget _bookHeading() => Padding(padding: const EdgeInsets.fromLTRB(29, 30, 20, 4),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      StoryBookHeader(title: widget.bookTitle, coverUrl: widget.coverUrl, chip: widget.storyLabel, coverWidth: 85,
        author: [widget.author, widget.publisher].where((s) => s.trim().isNotEmpty).join(' · ')),
      if (widget.onHistory != null) ...[
        // 버튼 위 끝 피그마 y 327.25(누르는 자리 48이라 보이는 간격은 더 크다)
        const SizedBox(height: 19),
        // 164.5×29.5 흰 알약, 테두리 `#B9AC99` 0.5(피그마 배치값 표 "이야기 3")
        OutlinedButton.icon(key: const ValueKey('conversation-history'), onPressed: widget.onHistory,
          style: OutlinedButton.styleFrom(foregroundColor: _historyInk, backgroundColor: Colors.white,
            side: const BorderSide(color: _bubbleLine, width: .5), shape: const StadiumBorder(),
            minimumSize: const Size(164.5, 29.5), padding: const EdgeInsets.symmetric(horizontal: 14),
            tapTargetSize: MaterialTapTargetSize.padded),
          icon: const Icon(Icons.keyboard_arrow_up, size: 16),
          label: const Text('이전 대화 처음부터 보기', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400))),
      ],
    ]));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:45 · 박건준
  /// 함수: _avatar
  /// 목적: 개굴이 답 옆 동그란 그림. 대표 캐릭터 그림(`AppArtwork.chatFrog`)을
  ///       쓰고, 읽지 못하면 포즈 그림(`FrogPoseController`)으로 대신한다.
  /// 인자: index — 메시지 순번(대신할 그림 고르기에 쓴다)
  /// 근거: 기획 — 피그마 수정안 2장 "말풍선 옆 개굴이: 대표 캐릭터 그림"
  Widget _avatar(int index) {
    final appearance = widget.poses.forReply('chat-$index');
    // 지름 40 `#E8DFCC` 동그라미, 테두리 `#7E6B64`, 그림 27×30(피그마 배치값 표
    // "이야기 3", 15g)
    return Container(width: 40, height: 40, padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 5),
      decoration: BoxDecoration(color: AppColors.avatarFill, shape: BoxShape.circle,
        border: Border.all(color: AppColors.avatarLine)),
      child: Image.asset(AppArtwork.chatFrog, fit: BoxFit.contain, excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Image.asset(appearance.asset, fit: BoxFit.contain, excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const Icon(Icons.pets, color: AppColors.accentGreen, size: 23))));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 08:38 · 박건준
  /// 함수: _assistant
  /// 목적: 개굴이 말풍선(왼쪽)을 그린다. 반대편이면 "🔄 반대편 개굴이" 표시와
  ///       다른 색을 쓴다.
  /// 인자: index — 메시지 순번
  ///       width — 대화 기록 너비
  ///       child — 말풍선 안 내용
  ///       opposite — 반대편 개굴이 답이면 true
  Widget _assistant(int index, double width, Widget child, {bool opposite = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // 동그라미 가운데 x 43, 말풍선 글 시작 x 103(피그마 이야기 3)
      _avatar(index), const SizedBox(width: 19),
      // 긴 설명 답이 넓은 화면(펼친 폴더블)에서 한 줄이 너무 길지 않게 560으로 막는다
      Flexible(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: math.min(width * .86, 560)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (opposite) Container(margin: const EdgeInsets.only(bottom: 5), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: const Color(0xFFF0E4CD), borderRadius: BorderRadius.circular(10)),
            child: const Text('🔄 반대편 개굴이', style: TextStyle(fontSize: 11, color: Color(0xFF8D7345)))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(color: opposite ? AppColors.background : Colors.white,
              border: Border.all(color: opposite ? const Color(0xFFDFCAA5) : _bubbleLine),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(3), topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18))), child: child),
        ]))),
    ]));

  /// 작성: 2026-11-30 19:24 · 박건준
  /// 함수: _crisis
  /// 목적: 위기 안내 메시지를 그린다. 캐릭터 연출(개굴이 그림·성격·이모지)
  ///       없이 차분한 말풍선에 안내 글과 연락처를 둔다. 전화번호가 있는
  ///       연락처는 누르면 전화 앱이 열린다.
  /// 인자: message — 위기 안내 메시지(`content`, `contacts`)
  /// 근거: 기획 — 최종기획서 4-1 위기 대응 "캐릭터 연출 off"
  Widget _crisis(Map message) {
    final contacts = message['contacts'] is List ? (message['contacts'] as List).whereType<Map>() : const <Map>[];
    return Padding(padding: const EdgeInsets.only(bottom: 16), child: Container(
      key: const ValueKey('conversation-crisis'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: AppColors.lineGreen),
        borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(message['content'] as String? ?? '', style: _messageStyle),
        const SizedBox(height: 8),
        for (final contact in contacts)
          if (contact['dial'] is String)
            TextButton.icon(
              // → 외부 API: 전화 앱
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: contact['dial'] as String)),
              style: TextButton.styleFrom(foregroundColor: AppColors.primary, alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(vertical: 6), minimumSize: const Size(0, 44)),
              icon: const Icon(Icons.call_outlined, size: 18),
              label: Text('${contact['label']} · ${contact['note']}', style: const TextStyle(fontSize: 13)))
          else Padding(padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('${contact['label']} · ${contact['note']}',
              style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.inkGreen))),
      ])));
  }

  /// 작성: 기존 개발팀
  /// 함수: _user
  /// 목적: 사용자 말풍선(오른쪽)을 그린다.
  /// 인자: text — 사용자 말
  ///       pending — 아직 저장되지 않았으면 true(흐리게)
  Widget _user(String text, {bool pending = false}) => Padding(padding: const EdgeInsets.only(left: 50, bottom: 16),
    child: Align(alignment: Alignment.centerRight, child: Opacity(opacity: pending ? .7 : 1,
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: const Color(0xFFDEE7C8), border: Border.all(color: const Color(0xFFCEDAB2)),
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(3),
            bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18))),
        child: SelectableText(text, style: _messageStyle)))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 19:28 · 박건준
  /// 함수: _bubble
  /// 목적: 메시지 하나를 말풍선으로 그린다. "다른 질문" 요청은 작은 안내로,
  ///       위기 안내는 `_crisis`로, 마지막 개굴이 답은 글자씩 보여 준다.
  ///       개굴이 답을 길게 누르면 [신고하기] [복사하기] 메뉴가 뜬다(13단계).
  /// 인자: index — 메시지 순번
  ///       lastAi — 마지막 개굴이 메시지 순번
  ///       width — 대화 기록 너비
  Widget _bubble(int index, int lastAi, double width) {
    final message = widget.messages[index], text = message['content'] as String? ?? '';
    if (message['role'] == 'user') {
      if (text == conversationQuestionRequest) {
        return const Padding(padding: EdgeInsets.only(bottom: 16),
        child: Align(alignment: Alignment.centerRight, child: Text('다른 질문을 골랐어', style: TextStyle(fontSize: 11, color: AppColors.mutedGreen))));
      }
      return _user(text);
    }
    if (message['kind'] == 'crisis') return _crisis(message);
    final quote = message['quote'] as String? ?? '';
    // 답 전체가 대화다. 확인된 인용 구절은 문장 안 강조로만 보인다.
    // 예전의 따로 떨어진 인용 블록은 말풍선 위에 다시 보이지 않게 한다.
    final order = message['order'];
    final report = widget.onReport;
    return Semantics(onLongPressHint: '신고하거나 복사하기',
      child: GestureDetector(key: ValueKey('assistant-bubble-$index'), behavior: HitTestBehavior.opaque,
        // → 로직 이동: showReplyActions()
        onLongPress: text.isEmpty ? null : () => showReplyActions(context, text: text,
          submit: report == null || order is! int ? null : (reason, note) => report(order, reason, note)),
        child: _assistant(index, width, _InlineConversationReply(text: text, quote: quote,
          reveal: index == lastAi ? widget.reveal : null), opposite: message['perspective'] == 'opposite')));
  }
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-02 08:46 · 박건준
/// 클래스: _InlineConversationReply
/// 목적: 개굴이 답 글. 인용 구절은 연분홍으로 강조하고, 마지막 답은 글자씩
///       보여 준다. 줄바꿈이 있는 긴 설명 답(12d)은 문단 사이를 조금 띄우고
///       "• " 목록은 내어쓰기로 그린다.
class _InlineConversationReply extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: _InlineConversationReply
  /// 목적: 답 글 위젯을 만든다.
  /// 인자: text — 답 전체
  ///       quote — 강조할 인용 구절. 없으면 빈 문자열
  ///       reveal — 글자씩 보여 줄 제어기. 마지막 답이 아니면 null
  const _InlineConversationReply({required this.text, required this.quote, this.reveal});
  final String text, quote;
  final ReplyRevealController? reveal;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 00:10 · 박건준
  /// 변수: style
  /// 목적: 답 글자 모양(11 regular 검정, 피그마 글자값 표 "이야기 3·7", 15g).
  static const style = TextStyle(fontSize: 11, height: 1.6, color: AppColors.black);

  /// 작성: 2026-12-02 08:46 · 박건준
  /// 변수: _bulletPattern
  /// 목적: 목록 줄의 앞머리("• ", "· ", "- ", "* "). 서버 프롬프트는 "• "를 쓰라고
  ///       하지만 모델이 다른 표시를 쓸 때도 같은 모양으로 그린다.
  static final _bulletPattern = RegExp(r'^\s*[•·\-*]\s+');

  /// 작성: 기존 개발팀
  /// 함수: _span
  /// 목적: 글에서 인용 구절의 첫 위치를 찾아 강조 조각으로 나눈다.
  /// 인자: value — 지금 보이는 글
  /// 반환: 글 조각. 인용이 없으면 글 하나
  TextSpan _span(String value) {
    final start = quote.isEmpty ? -1 : value.indexOf(quote);
    if (start < 0) return TextSpan(text: value);
    return TextSpan(children: [
      TextSpan(text: value.substring(0, start)),
      TextSpan(text: quote, style: const TextStyle(backgroundColor: Color(0xFFF5E0E0))),
      TextSpan(text: value.substring(start + quote.length)),
    ]);
  }

  /// 작성: 2026-12-02 08:46 · 박건준
  /// 함수: _blocks
  /// 목적: 줄바꿈이 있는 답을 줄마다 위젯으로 나눈다. 빈 줄은 8 간격(문단
  ///       사이), 목록 줄은 "•"와 내어쓴 글, 나머지는 글 한 줄(문단)이다.
  ///       보여 주는 중이면 줄마다 투명한 전체 글 위에 보이는 부분을 겹쳐서
  ///       다 보인 뒤와 말풍선 크기·줄바꿈이 같다.
  /// 인자: shown — 지금 보이는 글 길이(UTF-16). null이면 전체
  /// 반환: 위에서 아래로 놓을 위젯 목록
  List<Widget> _blocks(int? shown) {
    final out = <Widget>[];
    var start = 0;
    for (final line in text.split('\n')) {
      final end = start + line.length;
      if (line.trim().isEmpty) {
        // 빈 줄이 겹쳐도 간격은 한 번만 둔다
        if (out.isNotEmpty && out.last is! SizedBox) out.add(const SizedBox(height: 8));
      } else {
        final bullet = _bulletPattern.firstMatch(line);
        final from = start + (bullet?.end ?? 0);
        final full = text.substring(from, end);
        final visible = shown == null || shown >= end ? full : shown <= from ? '' : text.substring(from, shown);
        final body = shown == null ? Text.rich(_span(full), style: style) : Stack(children: [
          Text(full, style: style.copyWith(color: Colors.transparent)),
          Text.rich(_span(visible), style: style),
        ]);
        out.add(bullet == null ? body : Padding(padding: const EdgeInsets.only(top: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 16, child: Text('•', style: shown == null || shown > start
              ? style : style.copyWith(color: Colors.transparent))),
            Expanded(child: body),
          ])));
      }
      start = end + 1;
    }
    if (out.isNotEmpty && out.last is SizedBox) out.removeLast();
    return out;
  }

  /// 작성: 2026-12-02 08:46 · 박건준
  /// 수정: 2026-12-09 19:28 · 박건준
  /// 함수: _formatted
  /// 목적: 줄바꿈 있는 답을 줄 위젯으로 세로로 놓는다. 길게 누르면 신고·복사
  ///       메뉴가 떠야 해서 글 선택(`SelectionArea`)은 쓰지 않는다.
  /// 인자: shown — 지금 보이는 글 길이. null이면 전체
  Widget _formatted(int? shown) {
    final column = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
      children: _blocks(shown));
    return column;
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 09:50 · 박건준
  /// 함수: build
  /// 목적: 보여 주는 중이면 누르면 전체를 보이는 겹친 글, 아니면 보통 글로
  ///       그린다. 줄바꿈이 있는 답은 문단·목록 모양(`_formatted`)으로 그린다.
  ///       길게 누르면 신고·복사 메뉴가 떠야 해서 글 선택은 쓰지 않는다(복사는
  ///       메뉴로).
  @override Widget build(BuildContext context) {
    final controller = reveal;
    final lines = text.contains('\n');
    Widget done() => lines ? _formatted(null) : Text.rich(_span(text), style: style);
    if (controller == null) return done();
    return AnimatedBuilder(animation: controller, builder: (context, _) {
      if (!controller.isRevealing) return done();
      return Semantics(label: text, hint: '누르면 답변 전체를 바로 볼 수 있어요', onTap: controller.finish,
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: controller.finish,
          child: ExcludeSemantics(child: lines ? _formatted(controller.visibleText.length) : Stack(children: [
            Text(text, style: style.copyWith(color: Colors.transparent)),
            Text.rich(_span(controller.visibleText), style: style),
          ]))));
    });
  }
}
