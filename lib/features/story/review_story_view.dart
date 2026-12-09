import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'story_card.dart';
import 'story_book_header.dart';
import '../../core/design/story_card_style.dart';
import 'story_details.dart';
import 'story_highlight.dart';
import 'story_image_export.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
export 'story_card.dart' show storyLayoutScale;

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:49 · 박건준
/// 클래스: ReviewStoryView
/// 목적: 이야기 카드 보기 화면(피그마 이야기 8). 위에서부터 책 머리말(표지·
///       "N번째 이야기"·제목·저자), 카드, 형광펜·배경 도구, 섹션 켜고 끄기
///       스위치 두 줄, [이야기 수정하기] [이야기 저장하기], 저장 안내, 이미지
///       저장을 그린다.
class ReviewStoryView extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:49 · 박건준
  /// 함수: ReviewStoryView
  /// 목적: 카드 보기 화면을 만든다.
  /// 인자: `bookTitle`, `author`, `coverUrl` — 책 정보
  ///       body — 이야기 본문
  ///       completed — 이야기 저장하기를 마쳤으면 true
  ///       blocked — 요청 처리 중이면 true
  ///       onEdit — 수정하기를 누르면 부른다
  ///       onSave — 이야기 저장하기를 누르면 부른다
  ///       onRecords — 저장 안내의 "보러 가기"를 누르면 부른다
  ///       highlights — 형광펜
  ///       onHighlightsChanged — 형광펜이 바뀌면 부른다
  ///       style — 보기 설정
  ///       onStyleChanged — 보기 설정이 바뀌면 부른다
  ///       onExportingChanged — 이미지 저장 시작·끝에 부른다
  ///       hasUnsavedHighlights — 저장하지 않은 수정이 있으면 true
  ///       saveSequence — 저장 성공 번호. 늘면 저장 안내를 띄운다
  ///       `storyId`, `storyDetails`, `messages` — 카드 정보
  ///       storyLabel — 책 머리말 칩("두 번째 이야기"). 비면 칩 없음
  const ReviewStoryView({super.key, required this.bookTitle, required this.author,
    required this.body, required this.completed,
    required this.blocked, this.coverUrl = '', required this.onEdit,
    required this.onSave, required this.onRecords, required this.highlights,
    required this.onHighlightsChanged, this.style = const StoryCardStyle(),
    this.onStyleChanged, this.onExportingChanged, this.hasUnsavedHighlights = false,
    this.saveSequence = 0,
    this.storyId = '', this.storyDetails, this.messages = const [], this.storyLabel = ''});
  final String bookTitle, author, body, coverUrl, storyId, storyLabel;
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

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 도구·저장 안내 상태를 가진 `_ReviewStoryViewState`를 만든다.
  @override State<ReviewStoryView> createState() => _ReviewStoryViewState();
}

/// 작성: 기존 개발팀
/// 클래스: _ReviewStoryViewState
/// 목적: 형광펜 도구·선택·드래그, 이미지 저장 중 여부, 저장 안내를 관리한다.
class _ReviewStoryViewState extends State<ReviewStoryView> {
  /// `_exporting`: 이미지 저장·공유 중. `_showSavedToast`: 저장 안내를 띄우는 중
  bool _exporting = false, _showSavedToast = false;

  /// 이미지 공유 중이면 true(저장 중이면 false). 버튼 문구에 쓴다
  bool _sharing = false;

  /// 저장 안내를 2.4초 뒤 끄는 시계
  Timer? _toastTimer;

  /// 버튼 영역 위치(저장 뒤 그 영역이 보이게 스크롤한다)
  final _saveFooterKey = GlobalKey();

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 저장을 마친 상태로 열리면 저장 안내를 띄운다.
  @override void initState() {
    super.initState();
    if (widget.saveSequence > 0 && _saved) _showAcknowledgedSave();
  }

  /// 작성: 기존 개발팀
  /// 함수: _showAcknowledgedSave
  /// 목적: 저장 안내를 2.4초 띄우고, 다음 프레임에 버튼 영역이 보이게 스크롤한다.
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

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 안내 시계를 정리한다.
  @override void dispose() { _toastTimer?.cancel(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 함수: _blocked
  /// 목적: 요청 처리 중이거나 이미지 저장 중인지 알려 준다.
  bool get _blocked => widget.blocked || _exporting;

  /// 작성: 기존 개발팀
  /// 함수: _saved
  /// 목적: 저장을 마쳤고 저장하지 않은 수정이 없는지 알려 준다.
  bool get _saved => widget.completed && !widget.hasUnsavedHighlights;

  /// 작성: 기존 개발팀
  /// 변수: colors
  /// 목적: 형광펜 색(`storyHighlightColors`).
  static const colors = storyHighlightColors;

  /// 작성: 기존 개발팀
  /// 변수: names
  /// 목적: 형광펜 색 이름(도구 설명과 메뉴에 쓴다).
  static const names = ['연두', '파랑', '분홍', '노랑'];

  /// 본문에서 길게 눌러 고른 구간
  TextSelection? _selection;

  /// 본문 선택을 비울 때 늘리는 번호
  int _selectionKey = 0;
  int _tool = -2; // -2 읽기, -1 지우개, 0~3 형광펜

  /// 드래그 위치를 글 위치로 바꿀 때 쓰는 본문 열쇠
  final _paragraphKey = GlobalKey();

  /// 드래그를 시작한 글 위치
  int? _dragStart;

  /// 드래그 중인 구간(손을 떼면 칠한다)
  TextSelection? _dragRange;

  /// 작성: 기존 개발팀
  /// 함수: _chooseTool
  /// 목적: 도구를 고른다. 같은 도구를 다시 누르면 읽기로 돌아간다.
  /// 인자: tool — 도구 번호(-1 지우개, 0~3 형광펜)
  void _chooseTool(int tool) {
    setState(() {
      _tool = _tool == tool ? -2 : tool;
      _dragStart = null; _dragRange = null; _selection = null; _selectionKey++;
    });
  }

  /// 작성: 기존 개발팀
  /// 함수: _offset
  /// 목적: 화면 위치를 본문 글 위치로 바꾼다.
  /// 인자: global — 화면 위치
  /// 반환: 글 위치. 본문을 아직 그리지 않았으면 null
  int? _offset(Offset global) {
    final render = _paragraphKey.currentContext?.findRenderObject();
    if (render is! RenderParagraph || !render.hasSize) return null;
    return render.getPositionForOffset(render.globalToLocal(global)).offset
      .clamp(0, widget.body.length).toInt();
  }

  /// 작성: 기존 개발팀
  /// 함수: _dragTo
  /// 목적: 드래그 중인 구간을 갱신한다. 이모지 같은 서로게이트 쌍을 가르지
  ///       않게 경계를 넓힌다.
  /// 인자: global — 지금 손가락 화면 위치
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

  /// 작성: 기존 개발팀
  /// 함수: _finishDrag
  /// 목적: 손을 떼면 드래그 구간에 지금 도구(형광펜 색 또는 지우개)를 칠한다.
  void _finishDrag() {
    final range = _dragRange;
    setState(() { _dragStart = null; _dragRange = null; });
    if (range != null && !range.isCollapsed) _paint(_tool < 0 ? null : _tool, range);
  }

  /// 작성: 기존 개발팀
  /// 함수: _dragBody
  /// 목적: 형광펜·지우개 도구일 때의 본문. 드래그로 구간을 고르며, 드래그 중인
  ///       구간을 미리 칠해 보여 준다.
  /// 인자: bodyStyle — 본문 글자 모양
  Widget _dragBody(TextStyle bodyStyle) {
    var marks = widget.highlights;
    final range = _dragRange;
    if (range != null && !range.isCollapsed) {
      try { marks = StoryHighlight.paint(marks, widget.body,
        range.start, range.end, _tool < 0 ? null : _tool); } on StateError {
        // 제한을 넘으면 미리 칠하지 않는다. 손을 놓을 때 `_paint`가 안내를
        // 띄운다
      }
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

  /// 작성: 기존 개발팀
  /// 함수: didUpdateWidget
  /// 목적: 저장 상태가 바뀌면 저장 안내를 끄거나 띄우고, 본문이 바뀌면 선택을
  ///       비운다.
  /// 인자: oldWidget — 이전 위젯
  @override void didUpdateWidget(covariant ReviewStoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_saved) { _toastTimer?.cancel(); _showSavedToast = false; }
    else if (widget.saveSequence > oldWidget.saveSequence) { _showAcknowledgedSave(); }
    if (widget.body != oldWidget.body) { _selection = null; _dragStart = null; _dragRange = null; _selectionKey++; }
  }

  /// 작성: 기존 개발팀
  /// 함수: _paint
  /// 목적: 고른 구간에 색을 칠하거나 지우고 부르는 쪽에 알린다. 고른 구간이
  ///       없거나 제한을 넘으면 안내를 띄운다.
  /// 인자: color — 색 번호. null이면 지우기
  ///       selection — 칠할 구간. 없으면 길게 눌러 고른 구간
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

  /// 작성: 기존 개발팀
  /// 함수: _spans
  /// 목적: 본문을 형광펜 구간으로 나눈 글 조각을 만든다.
  /// 인자: marks — 형광펜. 없으면 저장된 형광펜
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


  /// 작성: 기존 개발팀
  /// 함수: _body
  /// 목적: 카드 본문. 읽기 모드에서는 길게 눌러 고르고 메뉴에서 색을 칠하며,
  ///       도구 모드에서는 드래그로 칠한다.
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

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:49 · 박건준
  /// 함수: _card
  /// 목적: 이 화면의 값으로 이야기 카드를 만든다. 화면에서는 책 정보를 카드
  ///       위 머리말로 따로 그리고, 이미지로 저장할 때는 카드 안에 넣는다.
  /// 인자: interactive — 형광펜 편집 본문을 쓰면 true(이미지 저장은 false)
  StoryCard _card({bool interactive = true}) => StoryCard(
    bookTitle: widget.bookTitle, author: widget.author,
    body: widget.body, storyId: widget.storyId, coverUrl: widget.coverUrl,
    details: widget.storyDetails, messages: widget.messages, style: widget.style,
    highlights: widget.highlights, bodyWidget: interactive ? _body() : null, showBook: !interactive);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 19:25 · 박건준
  /// 함수: _saveImage
  /// 목적: 카드를 이미지로 휴대폰 사진에 저장하거나(share false) 공유 시트로
  ///       넘기고(share true) 결과를 안내한다. 하는 중에는 다른 동작을 막는다.
  ///       두 동작은 같은 그림을 쓴다.
  /// 인자: share — 공유면 true
  Future<void> _saveImage({bool share = false}) async {
    if (_blocked) return;
    FocusScope.of(context).unfocus();
    setState(() { _exporting = true; _sharing = share; _selection = null; _selectionKey++; });
    widget.onExportingChanged?.call(true);
    final frog = widget.storyDetails?.frogAsset ?? storyFrogAssets[legacyStoryFrogIndex(widget.storyId)];
    try {
      if (share) {
        // → 로직 이동: StoryImageExport.share()
        await StoryImageExport.share(context, card: _card(interactive: false),
          coverUrl: widget.coverUrl, frogAsset: frog);
      } else {
        // → 로직 이동: StoryImageExport.save()
        await StoryImageExport.save(context, card: _card(interactive: false),
          coverUrl: widget.coverUrl, frogAsset: frog);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('이야기 이미지를 휴대폰 사진에 저장했어.')));
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error is StateError
          ? error.message.toString() : share ? '공유하지 못했어. 다시 해 줘.' : '이미지를 저장하지 못했어. 다시 해 줘.')));
      }
    } finally {
      if (mounted) { setState(() => _exporting = false); widget.onExportingChanged?.call(false); }
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _toolButton
  /// 목적: 도구 단추 하나를 그린다(설명·화면 읽기 이름 포함).
  /// 인자: scale — 카드 배율
  ///       label — 도구 이름
  ///       child — 단추 그림
  ///       onTap — 누르면 할 일
  ///       selected — 고른 도구면 true
  ///       key — 테스트용 열쇠
  Widget _toolButton({required double scale, required String label, required Widget child,
      required VoidCallback? onTap, bool selected = false, Key? key}) =>
    Semantics(label: label, button: true, selected: selected, child: Tooltip(message: label,
      child: InkWell(key: key, onTap: onTap, borderRadius: BorderRadius.circular(20 * scale),
        child: SizedBox(width: 32 * scale, height: 36 * scale, child: Center(child: child)))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _toolbar
  /// 목적: 도구 띠(지우개, 형광펜 네 색, 배경 세 색)를 그린다.
  /// 인자: scale — 카드 배율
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
              color: _tool == i ? const Color(0xFF89585E) : AppColors.lineGreen,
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
              ? const Color(0xFF777668) : AppColors.lineGreen,
              width: (widget.style.background == i ? 1.6 : .8) * scale)))),
    ])));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:49 · 박건준
  /// 함수: _toggle
  /// 목적: 카드 섹션 켜고 끄기 한 줄(왼쪽 이름, 오른쪽 작은 스위치)을 그린다.
  ///       줄 전체를 눌러도 바뀐다.
  /// 인자: scale — 카드 배율
  ///       label — 줄 이름
  ///       selected — 켜져 있으면 true
  ///       action — 누르면 할 일
  ///       keyName — 테스트용 열쇠 이름(스위치에 단다)
  /// 근거: 기획 — 피그마 수정안 5장 "이야기 8"(토글 2개)
  Widget _toggle(double scale, String label, bool selected, VoidCallback action, String keyName) {
    final enabled = !_blocked && widget.onStyleChanged != null;
    return InkWell(onTap: enabled ? action : null, child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 6 * scale),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 12 * scale, color: AppColors.black))),
        Transform.scale(scale: .72, child: Switch(key: ValueKey(keyName), value: selected,
          onChanged: enabled ? (_) => action() : null,
          activeThumbColor: Colors.white, activeTrackColor: AppColors.black,
          inactiveThumbColor: Colors.white, inactiveTrackColor: const Color(0xFFD9D6CA),
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)),
      ])));
  }

  /// 작성: 기존 개발팀
  /// 함수: _saveToast
  /// 목적: "📌 기록 보관소에 꽂았어" 저장 안내를 그린다.
  /// 인자: scale — 카드 배율
  Widget _saveToast(double scale) => Semantics(liveRegion: true,
    child: Container(key: const ValueKey('story-save-toast'),
      constraints: BoxConstraints(maxWidth: 280 * scale),
      padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 10 * scale),
      decoration: BoxDecoration(color: const Color(0xFF38362F), borderRadius: BorderRadius.circular(15 * scale)),
      child: Text('📌 기록 보관소에 꽂았어', textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11 * scale, height: 1.4, color: Colors.white, fontWeight: FontWeight.w600))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 19:25 · 박건준
  /// 함수: _footer
  /// 목적: [이야기 수정하기] [이야기 저장하기] 버튼, 저장 안내, 보관소 바로
  ///       가기, 이미지 저장·공유하기 버튼을 그린다. 글자가 크면 안내를 버튼 위 줄에
  ///       따로 둔다.
  /// 인자: scale — 카드 배율
  Widget _footer(double scale) {
    final buttons = StoryActionPair(key: const ValueKey('story-action-buttons'), scale: scale,
      leftLabel: '이야기 수정하기',
      rightLabel: _saved ? '✓ 이야기 저장됨' : '이야기 저장하기',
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
        // → 로직 이동: ReviewWorkspace._navigateTo()(기록 보관소 이야기 탭)
        if (_saved) Semantics(liveRegion: true, child: TextButton(
          key: const ValueKey('story-saved-banner'), onPressed: _blocked ? null : widget.onRecords,
          style: TextButton.styleFrom(minimumSize: Size(0, 28 * scale),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 5 * scale)),
          child: Text('✓ 기록 보관소 ‘이야기’에 저장되었어 · 보러 가기 ›',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 11 * scale, height: 1.5,
              color: const Color(0xFF788B52), fontWeight: FontWeight.w600, decoration: TextDecoration.underline)))),
        SizedBox(height: 6 * scale),
        // 이미지 저장·공유: 좁거나 글자가 크면 줄을 바꾼다
        Wrap(alignment: WrapAlignment.center, spacing: 8 * scale, children: [
          TextButton(key: const ValueKey('story-save-image'), onPressed: _blocked ? null : () => _saveImage(),
            style: TextButton.styleFrom(minimumSize: Size(0, 28 * scale),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 4 * scale)),
            child: Text(_exporting && !_sharing ? '이미지를 저장하고 있어…' : '📥 이미지로 내 폰에 저장',
              style: TextStyle(fontSize: 11 * scale, color: AppColors.mutedGreen, decoration: TextDecoration.underline))),
          TextButton(key: const ValueKey('story-share-image'), onPressed: _blocked ? null : () => _saveImage(share: true),
            style: TextButton.styleFrom(minimumSize: Size(0, 28 * scale),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 4 * scale)),
            child: Text(_exporting && _sharing ? '공유할 이미지를 만들고 있어…' : '공유하기',
              style: TextStyle(fontSize: 11 * scale, color: AppColors.mutedGreen, decoration: TextDecoration.underline))),
        ]),
      ]));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:49 · 박건준
  /// 함수: build
  /// 목적: 책 머리말, 카드, 도구 띠, 섹션 스위치, 도구 안내, 아래 버튼을
  ///       가운데(최대 너비 450)에 세로로 그린다.
  @override Widget build(BuildContext context) => ColoredBox(color: AppColors.background,
    child: LayoutBuilder(builder: (context, bounds) {
      final width = math.min(bounds.maxWidth, storyPageMaxWidth);
      final scale = storyLayoutScale(width);
      final hasThought = widget.storyDetails?.hasChangedThought == true;
      return Align(alignment: Alignment.topCenter, child: SizedBox(width: width,
        child: SingleChildScrollView(key: const PageStorageKey('story-card-scroll'),
          padding: EdgeInsets.fromLTRB(12 * scale, 6 * scale, 12 * scale, 20 * scale),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: EdgeInsets.fromLTRB(14 * scale, 8 * scale, 14 * scale, 6 * scale),
              child: StoryBookHeader(title: widget.bookTitle, author: widget.author, coverUrl: widget.coverUrl,
                chip: widget.storyLabel, chipOnTop: true, coverWidth: 62 * scale)),
            Center(child: SizedBox(width: storyCardDesignWidth * scale, child: _card())),
            _toolbar(scale), SizedBox(height: 10 * scale),
            // 섹션 켜고 끄기: 달라진 생각(대화에서 확인됐을 때만), 개굴이 한마디
            Padding(key: const ValueKey('story-option-toggles'),
              padding: EdgeInsets.symmetric(horizontal: 14 * scale),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
              _toggle(scale, '대화하면서 달라진 생각', widget.style.showChangedThought && hasThought, () {
                if (!hasThought) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:
                    Text('대화에서 확인된 생각의 변화가 아직 없어. 수정하기에서 내 생각을 더할 수 있어.')));
                  return;
                }
                widget.onStyleChanged!(widget.style.copyWith(showChangedThought: !widget.style.showChangedThought));
              }, 'toggle-changed-thought'),
              _toggle(scale, '개굴이의 한 마디 보기', widget.style.showFrogComment, () =>
                widget.onStyleChanged!(widget.style.copyWith(showFrogComment: !widget.style.showFrogComment)),
                'toggle-frog-comment'),
            ])),
            if (_tool != -2) Padding(padding: EdgeInsets.only(top: 4 * scale),
              child: Text(_tool == -1 ? '지울 부분을 드래그해 줘. 다시 누르면 읽기 모드야.'
                : '본문을 드래그해 줘. 같은 색을 다시 누르면 읽기 모드야.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 10 * scale, color: AppColors.mutedGreen))),
            _footer(scale),
          ]))));
    }));
}

/// 작성: 기존 개발팀
/// 클래스: ReviewStoryEditor
/// 목적: 이야기 편집 화면. 내 말·제목·본문·달라진 생각(처음·지금)을 고치고
///       취소·수정 완료를 누른다. 저장은 카드에서 따로 한다.
class ReviewStoryEditor extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: ReviewStoryEditor
  /// 목적: 편집 화면을 만든다.
  /// 인자: `bookTitle`, `author` — 책 정보
  ///       `titleController`, `bodyController`, `summaryController`,
  ///       `beforeController`, `afterController` — 각 입력칸 글
  ///       blocked — 요청 처리 중이면 true
  ///       onChanged — 글이 바뀌면 부른다
  ///       onBack — 취소를 누르면 부른다
  ///       onDone — 수정 완료를 누르면 부른다
  const ReviewStoryEditor({super.key, required this.bookTitle, required this.author,
    required this.titleController, required this.bodyController,
    required this.summaryController, required this.beforeController, required this.afterController,
    required this.blocked, required this.onChanged, required this.onBack, required this.onDone});
  final String bookTitle, author;
  final TextEditingController titleController, bodyController, summaryController, beforeController, afterController;
  final bool blocked;
  final VoidCallback onChanged, onBack, onDone;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _field
  /// 목적: 입력칸 하나를 그린다.
  /// 인자: label — 칸 이름
  ///       controller — 칸 글
  ///       limit — 최대 글자 수
  ///       lines — 처음 보일 줄 수
  ///       keyName — 테스트용 열쇠 이름
  Widget _field(String label, TextEditingController controller, int limit, int lines, String keyName) =>
    Padding(padding: const EdgeInsets.only(bottom: 16), child: TextField(
      key: ValueKey(keyName), controller: controller, enabled: !blocked,
      maxLength: limit, minLines: lines, maxLines: null,
      keyboardType: TextInputType.multiline, textInputAction: TextInputAction.newline,
      style: const TextStyle(fontSize: 14, height: 1.7, color: AppColors.inkGreen),
      decoration: InputDecoration(labelText: label, alignLabelWithHint: true,
        filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: AppShapes.radiusSmall)),
      onChanged: (_) => onChanged()));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:49 · 박건준
  /// 함수: build
  /// 목적: 책 정보와 입력칸들, 취소·수정 완료 버튼을 그린다.
  @override Widget build(BuildContext context) => ColoredBox(color: AppColors.background,
    child: ListView(padding: const EdgeInsets.all(20),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
      Text([bookTitle, author].where((text) => text.isNotEmpty).join(' · '),
        style: const TextStyle(fontSize: 12, height: 1.6, color: AppColors.mutedGreen)),
      const SizedBox(height: 20),
      _field('내 말 고치기', summaryController, 500, 3, 'story-summary-field'),
      _field('이야기 제목', titleController, 150, 1, 'story-title-field'),
      _field('개굴이가 정리한 이야기 다듬기', bodyController, 12000, 7, 'story-body-field'),
      const Text('달라진 생각 · 선택', style: TextStyle(fontSize: 13, color: AppColors.inkGreen)),
      const SizedBox(height: 8),
      _field('처음의 나', beforeController, 160, 2, 'story-before-field'),
      _field('지금의 나', afterController, 160, 2, 'story-after-field'),
      StoryActionPair(leftLabel: '취소', rightLabel: '수정 완료',
        left: blocked ? null : onBack, right: blocked ? null : onDone),
      const SizedBox(height: 10),
      const Text('수정 완료 후 카드에서 이야기 저장하기를 눌러 줘.', textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11, color: AppColors.mutedGreen)),
    ]));
}

/// 작성: 기존 개발팀
/// 클래스: StoryActionPair
/// 목적: 나란한 버튼 두 개(왼쪽 테두리, 오른쪽 채움). 좁으면 세로로 쌓는다.
class StoryActionPair extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: StoryActionPair
  /// 목적: 버튼 쌍을 만든다.
  /// 인자: leftLabel — 왼쪽 버튼 글
  ///       rightLabel — 오른쪽 버튼 글
  ///       left — 왼쪽을 누르면 할 일. null이면 막힌다
  ///       right — 오른쪽을 누르면 할 일. null이면 막힌다
  ///       scale — 카드 배율
  const StoryActionPair({super.key, required this.leftLabel, required this.rightLabel,
    required this.left, required this.right, this.scale = 1});
  final String leftLabel, rightLabel;
  final VoidCallback? left, right;
  final double scale;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 너비에 따라 버튼을 가로 또는 세로로 놓는다.
  @override Widget build(BuildContext context) {
    final outline = OutlinedButton(onPressed: left,
      style: OutlinedButton.styleFrom(foregroundColor: AppColors.inkGreen, backgroundColor: Colors.white,
        minimumSize: Size(0, 48 * scale), side: const BorderSide(color: Color(0xFFD7D1C5)),
        padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 12 * scale),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14 * scale))),
      child: Text(leftLabel, textAlign: TextAlign.center, style: TextStyle(fontSize: 13 * scale, fontWeight: FontWeight.w600)));
    final filled = FilledButton(onPressed: right,
      style: FilledButton.styleFrom(backgroundColor: AppColors.sage, foregroundColor: Colors.white,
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
