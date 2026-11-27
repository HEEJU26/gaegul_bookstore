import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/widgets/book_cover.dart';
import 'reply_reveal.dart';
import 'frog_pose_controller.dart';
import 'conversation_turn.dart';
export 'conversation_turn.dart' show conversationQuestionRequest;

const conversationPaper = Color(0xFFF8F6F0);
const _ink = Color(0xFF393B34);
const _green = Color(0xFF658751);
const _muted = Color(0xFF898A80);
const _line = Color(0xFFDFDDD4);

bool hasConversationReply(Iterable<Map> messages) => messages.any(isConversationMaterial);

class ConversationChat extends StatefulWidget {
  const ConversationChat({super.key, required this.messages, required this.controller,
    required this.reveal, required this.poses, required this.blocked, required this.thinking,
    required this.onSend, required this.onTopic, required this.onDraft,
    this.onChoice, this.onContinue, this.onRetryBook, this.onRetry,
    this.freeConversation = false, this.bookCompleted = false, this.bookTitle = '', this.author = '',
    this.publisher = '', this.coverUrl = '', this.registeredAt, this.completedAt,
    this.conversationStartedAt, this.pendingText, this.failed = false, this.bookNotice = '', this.failureText = ''});
  final List<Map> messages;
  final TextEditingController controller;
  final ReplyRevealController reveal;
  final FrogPoseController poses;
  final bool blocked, thinking, freeConversation, bookCompleted, failed;
  final String bookTitle, author, publisher, coverUrl, bookNotice, failureText;
  final String? pendingText;
  final DateTime? registeredAt, completedAt, conversationStartedAt;
  final VoidCallback onSend, onTopic, onDraft;
  final ValueChanged<int>? onChoice;
  final VoidCallback? onContinue, onRetryBook, onRetry;
  @override State<ConversationChat> createState() => _ConversationChatState();
}

class _ConversationChatState extends State<ConversationChat> {
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _greeting = ReplyRevealController();
  Timer? _openingTimer, _thinkingTimer;
  bool _follow = true, _scrollScheduled = false, _openingReady = true, _slow = false;
  bool get _canAppend => canAppendConversationTurn(widget.messages);
  bool get _opening => widget.messages.length == 1 && widget.messages.first['kind'] == 'opening';

  @override void initState() {
    super.initState();
    widget.reveal.addListener(_revealChanged);
    _greeting.addListener(_greetingChanged);
    _openingReady = !_opening;
    _assets();
    _syncThinking();
    if (_opening) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _startOpening(); });
    _bottom();
  }
  @override void didChangeDependencies() {
    super.didChangeDependencies();
    _greeting.setReducedMotion(MediaQuery.disableAnimationsOf(context));
  }
  void _startOpening() {
    if (!_opening) return;
    widget.reveal.finish();
    _greeting.show(id: 'greeting', text: widget.messages.first['greeting'] as String? ?? '', animate: true);
    _greetingChanged();
  }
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
  Future<void> _assets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      if (mounted) setState(() => widget.poses.useAvailableAssets(manifest.listAssets()));
    } catch (_) { /* Existing fallback keeps the conversation usable. */ }
  }
  void _syncThinking() {
    _thinkingTimer?.cancel();
    _slow = false;
    if (widget.thinking) {
      _thinkingTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && widget.thinking) setState(() => _slow = true);
    });
    }
  }
  void _revealChanged() {
    if (_follow) _bottom();
    if (mounted) setState(() {});
  }
  void _bottom() {
    if (_scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!mounted || !_follow || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }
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
  @override void dispose() {
    _openingTimer?.cancel(); _thinkingTimer?.cancel();
    widget.reveal.removeListener(_revealChanged);
    _greeting.removeListener(_greetingChanged); _greeting.dispose();
    _scroll.dispose(); _focus.dispose();
    super.dispose();
  }
  void _send() {
    if (widget.blocked || !_canAppend || !_openingReady || widget.controller.text.trim().isEmpty) return;
    _follow = true; widget.onSend(); _bottom();
  } // chat 대화
  void _choose(int index, ConversationChoice choice) {
    if (widget.blocked || !_canAppend) return;
    if (choice.kind == 'compose') { _focus.requestFocus(); return; }
    if (widget.controller.text.trim().isNotEmpty) {
      _focus.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('입력 중인 답변을 먼저 보내 줘.')));
      return;
    }
    _follow = true; _focus.unfocus(); widget.onChoice?.call(index); _bottom();
  }

  @override Widget build(BuildContext context) {
    final lastAi = widget.messages.lastIndexWhere((m) => m['role'] == 'assistant');
    final last = lastAi < 0 ? const <String, dynamic>{} : widget.messages[lastAi];
    final choices = conversationChoices(last);
    final materials = conversationMaterialCount(widget.messages);
    final canDraft = !widget.blocked && materials > 0;
    final recommend = materials > 0 &&
      (last['suggestStory'] == true || !_canAppend);
    final chipsReady = !widget.blocked && _canAppend && _openingReady && !widget.reveal.isRevealing;
    return ColoredBox(color: conversationPaper, child: LayoutBuilder(builder: (context, bounds) {
      final compact = bounds.maxHeight < 340;
      final content = Column(children: [
        _bookHeading(),
        if (widget.bookNotice.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
          child: Row(children: [
            Expanded(child: Text(widget.bookNotice, style: const TextStyle(fontSize: 11, height: 1.4, color: _muted))),
            if (widget.onRetryBook != null) TextButton(onPressed: widget.blocked ? null : widget.onRetryBook,
              child: const Text('다시 확인', style: TextStyle(fontSize: 11))),
          ])),
        Expanded(child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) { if (_follow) _bottom(); return false; },
          child: NotificationListener<ScrollNotification>(onNotification: (notification) {
            if (notification is UserScrollNotification) _follow = notification.metrics.extentAfter < 80;
            return false;
          }, child: LayoutBuilder(builder: (context, transcript) => SingleChildScrollView(
            key: const ValueKey('conversation-transcript-scroll'),
            controller: _scroll, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            // Only set a minimum. Wrapped chips and SelectableText must be laid
            // out at their real height, never a sliver's intrinsic-height guess.
            child: ConstrainedBox(constraints: BoxConstraints(
              minHeight: math.max(0.0, transcript.maxHeight - 22)),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i < widget.messages.length; i++) ...[
                  if (widget.messages[i]['greeting'] is String)
                    _assistant(i, transcript.maxWidth - 32,
                      !_openingReady && i == 0 ? ReplyRevealText(controller: _greeting, style: _messageStyle)
                        : Text(widget.messages[i]['greeting'] as String, style: _messageStyle)),
                  if (widget.messages[i]['kind'] == 'opening' && !_openingReady)
                    const Padding(padding: EdgeInsets.only(left: 44, bottom: 18),
                      child: Text('···', style: TextStyle(color: _green, fontSize: 24)))
                  else if (widget.messages[i]['role'] == 'assistant' || widget.messages[i]['role'] == 'user')
                    _bubble(i, lastAi, transcript.maxWidth - 32),
                ],
                if (widget.pendingText != null) ...[
                  _user(widget.pendingText!, pending: true),
                  if (widget.failed) _assistant(widget.messages.length, transcript.maxWidth - 32,
                    Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(widget.failureText.isNotEmpty ? widget.failureText
                        : '앗, 연결이 잠깐 끊겼어. 네 말은 이 화면에 그대로 있어.', style: _messageStyle),
                      TextButton(key: const ValueKey('conversation-retry'),
                        onPressed: widget.thinking ? null : widget.onRetry,
                        child: const Text('다시 보내기', style: TextStyle(color: _green))),
                    ])),
                ],
                if (widget.thinking) Padding(padding: const EdgeInsets.only(left: 44, bottom: 14),
                  child: Semantics(liveRegion: true, child: Text(_slow ? '조금만 기다려 줘. 네 말을 천천히 읽고 있어…' : '개굴이가 생각 중이야…',
                    style: const TextStyle(fontSize: 12, color: _green, height: 1.5)))),
                if (choices.isNotEmpty && widget.onChoice != null && !recommend && _openingReady &&
                    widget.pendingText == null)
                  Align(alignment: Alignment.centerRight, child: Wrap(alignment: WrapAlignment.end, spacing: 7, runSpacing: 7,
                    children: [for (var i = 0; i < choices.length; i++) OutlinedButton(
                      key: ValueKey('conversation-choice-$i'),
                      onPressed: chipsReady ? () => _choose(i, choices[i]) : null,
                      style: OutlinedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _ink,
                        side: const BorderSide(color: Color(0xFFB4C18F)),
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        minimumSize: const Size(0, 40), shape: const StadiumBorder()),
                      child: Text(choices[i].label, textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13, height: 1.35))),
                    ])),
              ]))))),
        )),
        if (!_canAppend && materials == 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 18),
          child: Text('아직 남길 감상이 없어. 홈에서 새 이야기를 시작해 줘.', style: TextStyle(fontSize: 12, color: _muted))),
        if (recommend && !widget.thinking && !widget.failed) const Align(alignment: Alignment.centerRight,
          child: Padding(padding: EdgeInsets.only(right: 26, top: 4),
            child: Text('🐸 개굴이 추천', key: ValueKey('conversation-story-recommendation'),
              style: TextStyle(fontSize: 11, color: _green, fontWeight: FontWeight.w600)))),
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 7), child: Row(children: [
          Expanded(flex: 2, child: OutlinedButton(
            onPressed: widget.blocked || !_canAppend || !_openingReady ? null : () {
              _follow = true;
              if (recommend && widget.onContinue != null) { widget.onContinue!(); } else { widget.onTopic(); }
            },
            style: OutlinedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _ink,
              side: const BorderSide(color: _line), minimumSize: const Size.fromHeight(42),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9), shape: const StadiumBorder()),
            child: Text(recommend ? '조금 더 이야기할래' : '↻ 다른 질문', textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.3)))),
          const SizedBox(width: 8),
          Expanded(flex: 3, child: AnimatedContainer(duration: const Duration(milliseconds: 250),
            padding: EdgeInsets.all(recommend ? 3 : 0),
            decoration: BoxDecoration(color: recommend ? const Color(0xFFDCE6C8) : Colors.transparent,
              borderRadius: BorderRadius.circular(28)),
            child: FilledButton(key: const ValueKey('conversation-make-story'),
              onPressed: canDraft ? widget.onDraft : null,
              style: FilledButton.styleFrom(backgroundColor: recommend ? _green : const Color(0xFFEDF1E2),
                foregroundColor: recommend ? Colors.white : const Color(0xFF556840),
                disabledBackgroundColor: const Color(0xFFEDEBE5), disabledForegroundColor: _muted,
                minimumSize: const Size.fromHeight(42), padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
                shape: const StadiumBorder()),
              child: Text(recommend ? '📝 한 장으로 남기기' : materials == 0 ? '📝 이야기 만들기'
                : '📝 이야기 만들기 · 재료 ${materials.clamp(0, conversationRecommendedTurns)}/$conversationRecommendedTurns', textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w600))))),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Container(
          padding: const EdgeInsets.fromLTRB(15, 3, 5, 3),
          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: _line), borderRadius: BorderRadius.circular(25)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: TextField(key: const ValueKey('conversation-input'), controller: widget.controller, focusNode: _focus,
              enabled: !widget.blocked && _canAppend, minLines: 1, maxLines: compact ? 2 : 4, maxLength: 1500,
              keyboardType: TextInputType.multiline, textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: 14, height: 1.5, color: _ink),
              decoration: InputDecoration(hintText: _canAppend ? '답변을 입력해 주세요' : '이야기 만들기로 남겨 줘',
                hintStyle: const TextStyle(fontSize: 13, color: _muted), counterText: '', isDense: true,
                filled: false, border: InputBorder.none, enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none, disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12)))),
            ValueListenableBuilder<TextEditingValue>(valueListenable: widget.controller, builder: (_, value, _) {
              final enabled = !widget.blocked && _canAppend && _openingReady && value.text.trim().isNotEmpty;
              return IconButton(tooltip: '답변 보내기', onPressed: enabled ? _send : null,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44), padding: const EdgeInsets.all(6),
                icon: Container(width: 32, height: 32,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: enabled ? _green : const Color(0xFFAAA99E)),
                  child: const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 21)));
            }),
          ]))),
      ]);
      // Keep controls reachable on a small screen with the keyboard or large text.
      final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.8);
      final minimum = 390.0 * scale;
      return bounds.maxHeight >= minimum ? content
        : SingleChildScrollView(child: SizedBox(height: minimum, child: content));
    }));
  }

  static const _messageStyle = TextStyle(fontSize: 14, height: 1.6, color: _ink);
  Widget _bookHeading() => Container(margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFEAE6DC)),
      borderRadius: BorderRadius.circular(17)),
    child: Row(children: [
      if (widget.freeConversation) const Icon(Icons.chat_bubble_outline, size: 32, color: _green)
      else BookCover(title: widget.bookTitle, url: widget.coverUrl, width: 34),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.freeConversation ? '개굴이와 자유 이야기' : widget.bookTitle, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, height: 1.4, color: _ink, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(widget.freeConversation ? '오늘 떠오른 생각을 편하게 들려줘'
          : [widget.author, widget.publisher].where((s) => s.trim().isNotEmpty).join(' · '),
          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: _muted)),
      ])),
    ]));

  Widget _avatar(int index) {
    final appearance = widget.poses.forReply('chat-$index');
    return Container(width: 32, height: 32, padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: const Color(0xFFE9E8D8), shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFC9C7AE))),
      child: Image.asset(appearance.asset, fit: BoxFit.contain, excludeFromSemantics: true,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => const Icon(Icons.pets, color: _green, size: 23)));
  }
  Widget _assistant(int index, double width, Widget child, {bool opposite = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _avatar(index), const SizedBox(width: 9),
      Flexible(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width * .86),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (opposite) Container(margin: const EdgeInsets.only(bottom: 5), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: const Color(0xFFF0E4CD), borderRadius: BorderRadius.circular(10)),
            child: const Text('🔄 반대편 개굴이', style: TextStyle(fontSize: 11, color: Color(0xFF8D7345)))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: opposite ? const Color(0xFFFBF7EE) : Colors.white,
              border: Border.all(color: opposite ? const Color(0xFFDFCAA5) : _line),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(3), topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18))), child: child),
        ]))),
    ]));
  Widget _user(String text, {bool pending = false}) => Padding(padding: const EdgeInsets.only(left: 50, bottom: 16),
    child: Align(alignment: Alignment.centerRight, child: Opacity(opacity: pending ? .7 : 1,
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: const Color(0xFFDEE7C8), border: Border.all(color: const Color(0xFFCEDAB2)),
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(3),
            bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18))),
        child: SelectableText(text, style: _messageStyle)))));
  Widget _bubble(int index, int lastAi, double width) {
    final message = widget.messages[index], text = message['content'] as String? ?? '';
    if (message['role'] == 'user') {
      if (text == conversationQuestionRequest) {
        return const Padding(padding: EdgeInsets.only(bottom: 16),
        child: Align(alignment: Alignment.centerRight, child: Text('다른 질문을 골랐어', style: TextStyle(fontSize: 11, color: _muted))));
      }
      return _user(text);
    }
    final quote = message['quote'] as String? ?? '';
    // The full reply is the conversation; a verified phrase is only an inline accent.
    // Old separate quote blocks are deliberately not repeated above the bubble.
    return _assistant(index, width, _InlineConversationReply(text: text, quote: quote,
      reveal: index == lastAi ? widget.reveal : null), opposite: message['perspective'] == 'opposite');
  }
}

class _InlineConversationReply extends StatelessWidget {
  const _InlineConversationReply({required this.text, required this.quote, this.reveal});
  final String text, quote;
  final ReplyRevealController? reveal;
  static const style = TextStyle(fontSize: 14, height: 1.6, color: _ink);
  TextSpan _span(String value) {
    final start = quote.isEmpty ? -1 : value.indexOf(quote);
    if (start < 0) return TextSpan(text: value);
    return TextSpan(children: [
      TextSpan(text: value.substring(0, start)),
      TextSpan(text: quote, style: const TextStyle(backgroundColor: Color(0xFFF5E0E0))),
      TextSpan(text: value.substring(start + quote.length)),
    ]);
  }

  @override Widget build(BuildContext context) {
    final controller = reveal;
    if (controller == null) return SelectableText.rich(_span(text), style: style);
    return AnimatedBuilder(animation: controller, builder: (context, _) {
      if (!controller.isRevealing) return SelectableText.rich(_span(text), style: style);
      return Semantics(label: text, hint: '누르면 답변 전체를 바로 볼 수 있어', onTap: controller.finish,
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: controller.finish,
          child: ExcludeSemantics(child: Stack(children: [
            Text(text, style: style.copyWith(color: Colors.transparent)),
            Text.rich(_span(controller.visibleText), style: style),
          ]))));
    });
  }
}
