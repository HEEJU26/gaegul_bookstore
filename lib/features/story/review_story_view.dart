import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'story_card.dart';
import '../../core/design/story_card_style.dart';
import 'story_details.dart';
import 'story_highlight.dart';
import 'story_image_export.dart';
export 'story_card.dart' show storyBackground, storyLayoutScale;

class ReviewStoryView extends StatefulWidget {
  const ReviewStoryView({super.key, required this.bookTitle, required this.author,
    required this.title, required this.body, required this.completed,
    required this.blocked, this.coverUrl = '', required this.onEdit,
    required this.onSave, required this.onRecords, required this.highlights,
    required this.onHighlightsChanged, this.style = const StoryCardStyle(),
    this.onStyleChanged, this.onExportingChanged, this.hasUnsavedHighlights = false,
    this.saveSequence = 0,
    this.storyId = '', this.storyDetails, this.messages = const [],
    this.onChat, this.onSaveAndHome, this.onHome, this.onDelete});
  final String bookTitle, author, title, body, coverUrl, storyId;
  final StoryDetails? storyDetails;
  final List<Map> messages;
  final StoryCardStyle style;
  final bool completed, blocked, hasUnsavedHighlights;
  final int saveSequence;
  final List<StoryHighlight> highlights;
  final ValueChanged<List<StoryHighlight>> onHighlightsChanged;
  final ValueChanged<StoryCardStyle>? onStyleChanged;
  final ValueChanged<bool>? onExportingChanged;
  final VoidCallback onEdit, onSave, onRecords;
  // Retained so existing callers can update this file without signature errors.
  final VoidCallback? onChat, onSaveAndHome, onHome, onDelete;
  @override State<ReviewStoryView> createState() => _ReviewStoryViewState();
}

class _ReviewStoryViewState extends State<ReviewStoryView> {
  bool _exporting = false, _showSavedToast = false;
  Timer? _toastTimer;
  final _saveFooterKey = GlobalKey();
  @override void initState() {
    super.initState();
    if (widget.saveSequence > 0 && _saved) _showAcknowledgedSave();
  }
  void _showAcknowledgedSave() {
    _toastTimer?.cancel();
    _showSavedToast = true;
    _toastTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _showSavedToast = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final footer = _saveFooterKey.currentContext;
      if (!mounted || footer == null || !_saved) return;
      Scrollable.ensureVisible(footer, alignment: 1,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic);
    });
  }
  @override void dispose() { _toastTimer?.cancel(); super.dispose(); }
  bool get _blocked => widget.blocked || _exporting;
  bool get _saved => widget.completed && !widget.hasUnsavedHighlights;
  static const colors = storyHighlightColors;
  static const names = ['연두', '파랑', '분홍', '노랑'];
  TextSelection? _selection;
  int _selectionKey = 0;
  int _tool = -2; // -2 읽기, -1 지우개, 0~3 형광펜
  final _paragraphKey = GlobalKey();
  int? _dragStart;
  TextSelection? _dragRange;
  void _chooseTool(int tool) {
    setState(() {
      _tool = _tool == tool ? -2 : tool;
      _dragStart = null; _dragRange = null; _selection = null; _selectionKey++;
    });
  }
  int? _offset(Offset global) {
    final render = _paragraphKey.currentContext?.findRenderObject();
    if (render is! RenderParagraph || !render.hasSize) return null;
    return render.getPositionForOffset(render.globalToLocal(global)).offset
      .clamp(0, widget.body.length).toInt();
  }
  void _dragTo(Offset global) {
    final end = _offset(global), start = _dragStart;
    if (start == null || end == null || _blocked) return;
    var lo = math.min(start, end), hi = math.max(start, end);
    bool insidePair(int i) => i > 0 && i < widget.body.length &&
      widget.body.codeUnitAt(i) >= 0xDC00 && widget.body.codeUnitAt(i) <= 0xDFFF &&
      widget.body.codeUnitAt(i - 1) >= 0xD800 && widget.body.codeUnitAt(i - 1) <= 0xDBFF;
    if (insidePair(lo)) lo--;
    if (insidePair(hi)) hi++;
    setState(() => _dragRange = TextSelection(baseOffset: lo, extentOffset: hi));
  }
  void _finishDrag() {
    final range = _dragRange;
    setState(() { _dragStart = null; _dragRange = null; });
    if (range != null && !range.isCollapsed) _paint(_tool < 0 ? null : _tool, range);
  }
  Widget _dragBody(TextStyle bodyStyle) {
    var marks = widget.highlights;
    final range = _dragRange;
    if (range != null && !range.isCollapsed) {
      try { marks = StoryHighlight.paint(marks, widget.body,
        range.start, range.end, _tool < 0 ? null : _tool); } on StateError { /* 손을 놓으면 제한 안내 표시 */ }
    }
    return GestureDetector(behavior: HitTestBehavior.opaque,
      onPanDown: _blocked ? null : (d) { _dragStart = _offset(d.globalPosition); },
      onPanStart: _blocked ? null : (d) => _dragTo(d.globalPosition),
      onPanUpdate: _blocked ? null : (d) => _dragTo(d.globalPosition),
      onPanEnd: _blocked ? null : (_) => _finishDrag(),
      onPanCancel: () { setState(() { _dragStart = null; _dragRange = null; }); },
      child: RichText(key: _paragraphKey,
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        text: TextSpan(style: bodyStyle,
          children: _spans(marks))));
  }
  @override void didUpdateWidget(covariant ReviewStoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_saved) { _toastTimer?.cancel(); _showSavedToast = false; }
    else if (widget.saveSequence > oldWidget.saveSequence) { _showAcknowledgedSave(); }
    if (widget.body != oldWidget.body) { _selection = null; _dragStart = null; _dragRange = null; _selectionKey++; }
  }
  void _paint(int? color, [TextSelection? selection]) {
    if (_blocked) return;
    final range = selection ?? _selection;
    if (range == null || !range.isValid || range.isCollapsed || range.end > widget.body.length) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('본문을 길게 눌러 강조할 부분을 선택한 다음 색상을 눌러 주세요.')));
      return;
    }
    try {
      final next = StoryHighlight.paint(widget.highlights, widget.body, range.start, range.end, color);
      widget.onHighlightsChanged(next);
      setState(() { _selection = null; _selectionKey++; });
    } on StateError catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message.toString())));
    }
  }
  List<TextSpan> _spans([List<StoryHighlight>? marks]) {
    final spans = <TextSpan>[];
    var at = 0;
    for (final h in marks ?? widget.highlights) {
      if (h.start > at) spans.add(TextSpan(text: widget.body.substring(at, h.start)));
      spans.add(TextSpan(text: widget.body.substring(h.start, h.end),
        style: TextStyle(backgroundColor: colors[h.color])));
      at = h.end;
    }
    if (at < widget.body.length) spans.add(TextSpan(text: widget.body.substring(at)));
    return spans;
  }


  Widget _body() => Builder(builder: (context) => _tool != -2
    ? _dragBody(DefaultTextStyle.of(context).style) : SelectableText.rich(
    TextSpan(children: _spans()), key: ValueKey('highlight-body-$_selectionKey'),
    style: DefaultTextStyle.of(context).style,
    onSelectionChanged: (selection, _) {
      if (selection.isValid && !selection.isCollapsed) _selection = selection;
    },
    contextMenuBuilder: (context, editable) => AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editable.contextMenuAnchors, buttonItems: [
        for (var i = 0; i < colors.length; i++)
          ContextMenuButtonItem(label: '${names[i]} 강조', onPressed: () {
            final selection = editable.textEditingValue.selection;
            editable.hideToolbar(); _paint(i, selection);
          }),
        ContextMenuButtonItem(label: '강조 지우기', onPressed: () {
          final selection = editable.textEditingValue.selection;
          editable.hideToolbar(); _paint(null, selection);
        }),
        ...editable.contextMenuButtonItems,
      ])));

  StoryCard _card({bool interactive = true}) => StoryCard(
    bookTitle: widget.bookTitle, author: widget.author, title: widget.title,
    body: widget.body, storyId: widget.storyId, coverUrl: widget.coverUrl,
    details: widget.storyDetails, messages: widget.messages, style: widget.style,
    highlights: widget.highlights, bodyWidget: interactive ? _body() : null);

  Future<void> _saveImage() async {
    if (_blocked) return;
    FocusScope.of(context).unfocus();
    setState(() { _exporting = true; _selection = null; _selectionKey++; });
    widget.onExportingChanged?.call(true);
    try {
      await StoryImageExport.save(context, card: _card(interactive: false),
        coverUrl: widget.coverUrl, frogAsset: widget.storyDetails?.frogAsset ??
          storyFrogAssets[legacyStoryFrogIndex(widget.storyId)]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('이야기 이미지를 휴대폰 사진에 저장했어.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        error is StateError ? error.message.toString() : '이미지를 저장하지 못했어요. 다시 시도해 주세요.')));
      }
    } finally {
      if (mounted) { setState(() => _exporting = false); widget.onExportingChanged?.call(false); }
    }
  }

  Widget _toolButton({required double scale, required String label, required Widget child,
      required VoidCallback? onTap, bool selected = false, Key? key}) =>
    Semantics(label: label, button: true, selected: selected, child: Tooltip(message: label,
      child: InkWell(key: key, onTap: onTap, borderRadius: BorderRadius.circular(20 * scale),
        child: SizedBox(width: 32 * scale, height: 36 * scale, child: Center(child: child)))));

  Widget _toolbar(double scale) => Center(child: Container(
    key: const ValueKey('story-card-toolbar'),
    padding: EdgeInsets.symmetric(horizontal: 5 * scale),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24 * scale),
      boxShadow: const [BoxShadow(color: Color(0x09000000), blurRadius: 3, offset: Offset(0, 2))]),
    child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      _toolButton(scale: scale, label: _tool == -1 ? '지우개 끄기' : '지우개 · 강조 지우기',
        selected: _tool == -1, onTap: _blocked ? null : () => _chooseTool(-1),
        child: Icon(_tool == -1 ? Icons.auto_fix_normal : Icons.edit,
          size: 16 * scale, color: const Color(0xFFD18672))),
      for (var i = 0; i < colors.length; i++)
        _toolButton(scale: scale, key: ValueKey('story-highlight-$i'), label: '${names[i]} 형광펜',
          selected: _tool == i, onTap: _blocked ? null : () {
            if (_selection != null && !_selection!.isCollapsed) _paint(i);
            _chooseTool(i);
          }, child: Container(width: 23 * scale, height: 23 * scale, decoration: BoxDecoration(
            color: colors[i], shape: BoxShape.circle, border: Border.all(
              color: _tool == i ? const Color(0xFF89585E) : const Color(0xFFE0DED5),
              width: (_tool == i ? 1.8 : .8) * scale)))),
      Container(width: scale, height: 22 * scale, margin: EdgeInsets.symmetric(horizontal: 4 * scale),
        color: const Color(0xFFE6E3DB)),
      for (var i = 0; i < storyFrameColors.length; i++)
        _toolButton(scale: scale, key: ValueKey('story-background-$i'), label: '${['크림', '연두', '분홍'][i]} 배경',
          selected: widget.style.background == i,
          onTap: _blocked || widget.onStyleChanged == null ? null : () =>
            widget.onStyleChanged!(widget.style.copyWith(background: i)),
          child: Container(width: 23 * scale, height: 23 * scale, decoration: BoxDecoration(
            color: storyFrameColors[i], borderRadius: BorderRadius.circular(5 * scale),
            border: Border.all(color: widget.style.background == i
              ? const Color(0xFF777668) : const Color(0xFFE0DED5),
              width: (widget.style.background == i ? 1.6 : .8) * scale)))),
    ])));

  Widget _toggle(double scale, String label, bool selected, VoidCallback action, String keyName) =>
    FilterChip(key: ValueKey(keyName), selected: selected, showCheckmark: false,
      avatar: selected ? Icon(Icons.check, size: 14 * scale, color: const Color(0xFF667849)) : null,
      onSelected: _blocked || widget.onStyleChanged == null ? null : (_) => action(),
      label: Text(label, style: TextStyle(fontSize: 11 * scale, color: storyInk)),
      selectedColor: const Color(0xFFE0E8CA), backgroundColor: Colors.transparent,
      checkmarkColor: const Color(0xFF667849), visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(horizontal: 6 * scale),
      side: BorderSide(color: selected ? const Color(0xFF96A771) : const Color(0xFFD9D6CA)),
      shape: const StadiumBorder());

  Widget _saveToast(double scale) => Semantics(liveRegion: true,
    child: Container(key: const ValueKey('story-save-toast'),
      constraints: BoxConstraints(maxWidth: 280 * scale),
      padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 10 * scale),
      decoration: BoxDecoration(color: const Color(0xFF38362F), borderRadius: BorderRadius.circular(15 * scale)),
      child: Text('📌 기록 보관소에 꽂았어', textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11 * scale, height: 1.4, color: Colors.white, fontWeight: FontWeight.w600))));

  Widget _footer(double scale) {
    final buttons = StoryActionPair(key: const ValueKey('story-action-buttons'), scale: scale,
      leftLabel: '✏️ 이야기 수정하기',
      rightLabel: _saved ? '✓ 책갈피로 저장됨' : '📌 책갈피로 저장',
      left: _blocked ? null : widget.onEdit,
      right: _blocked || _saved ? null : widget.onSave);
    final largeText = MediaQuery.textScalerOf(context).scale(11) > 14;
    return Padding(key: _saveFooterKey, padding: EdgeInsets.only(top: 44 * scale),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (largeText && _showSavedToast) Padding(padding: const EdgeInsets.only(bottom: 8),
          child: Center(child: _saveToast(scale))),
        Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          buttons,
          if (!largeText && _showSavedToast) Positioned(top: -28 * scale, left: 0, right: 0,
            child: IgnorePointer(child: Center(child: _saveToast(scale)))),
        ]),
        if (_saved) Semantics(liveRegion: true, child: TextButton(
          key: const ValueKey('story-saved-banner'), onPressed: _blocked ? null : widget.onRecords,
          style: TextButton.styleFrom(minimumSize: Size(0, 28 * scale),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 5 * scale)),
          child: Text('✓ 기록 보관소 ‘이야기’에 저장되었어 · 보러 가기 ›',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 11 * scale, height: 1.5,
              color: const Color(0xFF788B52), fontWeight: FontWeight.w600, decoration: TextDecoration.underline)))),
        SizedBox(height: 6 * scale),
        TextButton(key: const ValueKey('story-save-image'), onPressed: _blocked ? null : _saveImage,
          style: TextButton.styleFrom(minimumSize: Size(0, 28 * scale),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 4 * scale)),
          child: Text(_exporting ? '이미지를 저장하고 있어…' : '📥 이미지로 내 폰에 저장',
            style: TextStyle(fontSize: 11 * scale, color: storyMuted, decoration: TextDecoration.underline))),
      ]));
  }

  @override Widget build(BuildContext context) => ColoredBox(color: storyBackground,
    child: LayoutBuilder(builder: (context, bounds) {
      final width = math.min(bounds.maxWidth, storyPageMaxWidth);
      final scale = storyLayoutScale(width);
      final hasThought = widget.storyDetails?.hasChangedThought == true;
      return Align(alignment: Alignment.topCenter, child: SizedBox(width: width,
        child: SingleChildScrollView(key: const PageStorageKey('story-card-scroll'),
          padding: EdgeInsets.fromLTRB(12 * scale, 6 * scale, 12 * scale, 20 * scale),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: SizedBox(width: storyCardDesignWidth * scale, child: _card())),
            _toolbar(scale), SizedBox(height: 10 * scale),
            Wrap(key: const ValueKey('story-option-toggles'),
              alignment: WrapAlignment.center, spacing: 6 * scale, runSpacing: 6 * scale, children: [
              _toggle(scale, '달라진 생각', widget.style.showChangedThought && hasThought, () {
                if (!hasThought) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:
                    Text('대화에서 확인된 생각의 변화가 아직 없어. 수정하기에서 내 생각을 더할 수 있어.')));
                  return;
                }
                widget.onStyleChanged!(widget.style.copyWith(showChangedThought: !widget.style.showChangedThought));
              }, 'toggle-changed-thought'),
              _toggle(scale, '개굴이 한마디', widget.style.showFrogComment, () =>
                widget.onStyleChanged!(widget.style.copyWith(showFrogComment: !widget.style.showFrogComment)),
                'toggle-frog-comment'),
            ]),
            if (_tool != -2) Padding(padding: EdgeInsets.only(top: 4 * scale),
              child: Text(_tool == -1 ? '지울 부분을 드래그해 줘. 다시 누르면 읽기 모드야.'
                : '본문을 드래그해 줘. 같은 색을 다시 누르면 읽기 모드야.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 10 * scale, color: storyMuted))),
            _footer(scale),
          ]))));
    }));
}

class ReviewStoryEditor extends StatelessWidget {
  const ReviewStoryEditor({super.key, required this.bookTitle, required this.author,
    required this.titleController, required this.bodyController,
    required this.summaryController, required this.beforeController, required this.afterController,
    required this.blocked, required this.onChanged, required this.onBack, required this.onDone});
  final String bookTitle, author;
  final TextEditingController titleController, bodyController, summaryController, beforeController, afterController;
  final bool blocked;
  final VoidCallback onChanged, onBack, onDone;
  Widget _field(String label, TextEditingController controller, int limit, int lines, String keyName) =>
    Padding(padding: const EdgeInsets.only(bottom: 16), child: TextField(
      key: ValueKey(keyName), controller: controller, enabled: !blocked,
      maxLength: limit, minLines: lines, maxLines: null,
      keyboardType: TextInputType.multiline, textInputAction: TextInputAction.newline,
      style: const TextStyle(fontSize: 14, height: 1.7, color: storyInk),
      decoration: InputDecoration(labelText: label, alignLabelWithHint: true,
        filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      onChanged: (_) => onChanged()));
  @override Widget build(BuildContext context) => ColoredBox(color: storyBackground,
    child: ListView(padding: const EdgeInsets.all(20),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
      Text([bookTitle, author].where((text) => text.isNotEmpty).join(' · '),
        style: const TextStyle(fontSize: 12, height: 1.6, color: storyMuted)),
      const SizedBox(height: 20),
      _field('내 말 고치기', summaryController, 500, 3, 'story-summary-field'),
      _field('이야기 제목', titleController, 150, 1, 'story-title-field'),
      _field('개굴이가 정리한 이야기 다듬기', bodyController, 12000, 7, 'story-body-field'),
      const Text('달라진 생각 · 선택', style: TextStyle(fontSize: 13, color: storyInk)),
      const SizedBox(height: 8),
      _field('처음의 나', beforeController, 160, 2, 'story-before-field'),
      _field('지금의 나', afterController, 160, 2, 'story-after-field'),
      StoryActionPair(leftLabel: '취소', rightLabel: '수정 완료',
        left: blocked ? null : onBack, right: blocked ? null : onDone),
      const SizedBox(height: 10),
      const Text('수정 완료 후 카드에서 책갈피로 저장해 줘.', textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11, color: storyMuted)),
    ]));
}

class StoryActionPair extends StatelessWidget {
  const StoryActionPair({super.key, required this.leftLabel, required this.rightLabel,
    required this.left, required this.right, this.scale = 1});
  final String leftLabel, rightLabel;
  final VoidCallback? left, right;
  final double scale;
  @override Widget build(BuildContext context) {
    final outline = OutlinedButton(onPressed: left,
      style: OutlinedButton.styleFrom(foregroundColor: storyInk, backgroundColor: Colors.white,
        minimumSize: Size(0, 48 * scale), side: const BorderSide(color: Color(0xFFD7D1C5)),
        padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 12 * scale),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14 * scale))),
      child: Text(leftLabel, textAlign: TextAlign.center, style: TextStyle(fontSize: 13 * scale, fontWeight: FontWeight.w600)));
    final filled = FilledButton(onPressed: right,
      style: FilledButton.styleFrom(backgroundColor: storyGreen, foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFF8F9970), disabledForegroundColor: Colors.white,
        minimumSize: Size(0, 48 * scale), padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 12 * scale),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14 * scale))),
      child: Text(rightLabel, textAlign: TextAlign.center, style: TextStyle(fontSize: 13 * scale, fontWeight: FontWeight.w600)));
    return LayoutBuilder(builder: (context, bounds) {
      if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(scale) < 260) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [outline, SizedBox(height: 8 * scale), filled]);
      }
      return Row(children: [Expanded(child: outline), SizedBox(width: 8 * scale), Expanded(child: filled)]);
    });
  }
}
