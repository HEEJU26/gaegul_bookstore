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
import '../../core/widgets/app_artwork.dart';
export 'story_card.dart' show storyLayoutScale, storyFigmaSize;

/// 작성: 2026-12-15 01:46 · 박건준
/// 수정: 2026-12-15 08:05 · 박건준
/// 변수: _buttonLine
/// 목적: 아래 두 버튼 테두리 색(`#A8A8A8`, 피그마 배치값 표 "이야기 8", 15g).
const _buttonLine = Color(0xFFA8A8A8);

/// 작성: 2026-12-15 08:05 · 박건준
/// 변수: _saveFill, _linkGray
/// 목적: [이야기 저장하기] 바탕 `#98AB78`과 공유하기 글 버튼 색
///       `#787878`(피그마 "이야기 8", 15h 프롬프트 S2).
const _saveFill = Color(0xFF98AB78); // 저장하기 바탕
const _linkGray = Color(0xFF787878); // 공유하기 글

/// 작성: 기존 개발팀
/// 수정: 2026-12-14 03:45 · 박건준
/// 클래스: ReviewStoryView
/// 목적: 이야기 카드 보기 화면(피그마 이야기 8). 위에서부터 책 머리말(표지·
///       "N번째 이야기"·제목·저자), 카드, 형광펜·배경 도구, 섹션 켜고 끄기
///       스위치 두 줄, [이야기 수정하기] [이야기 저장하기], 공유하기를
///       그린다. 15d부터 "저장됨" 표시와 보관소 안내 줄이 없다
///       ([이야기 저장하기]를 누르면 화면이 저장한 뒤 기록 보관소로 간다).
///       15j부터 이미지로 폰에 저장하기는 없고 공유하기만 있다.
class ReviewStoryView extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:45 · 박건준
  /// 함수: ReviewStoryView
  /// 목적: 카드 보기 화면을 만든다.
  /// 인자: `bookTitle`, `author`, `coverUrl` — 책 정보
  ///       body — 이야기 본문
  ///       blocked — 요청 처리 중이면 true
  ///       onEdit — 수정하기를 누르면 부른다
  ///       onSave — 이야기 저장하기를 누르면 부른다(바뀐 것이 없어도 누를
  ///       수 있다)
  ///       highlights — 형광펜
  ///       onHighlightsChanged — 형광펜이 바뀌면 부른다
  ///       style — 보기 설정
  ///       onStyleChanged — 보기 설정이 바뀌면 부른다
  ///       onExportingChanged — 공유할 이미지 만들기 시작·끝에 부른다
  ///       `storyId`, `storyDetails`, `messages` — 카드 정보
  ///       storyLabel — 책 머리말 칩("두 번째 이야기"). 비면 칩 없음
  const ReviewStoryView({super.key, required this.bookTitle, required this.author,
    required this.body, required this.blocked, this.coverUrl = '', required this.onEdit,
    required this.onSave, required this.highlights,
    required this.onHighlightsChanged, this.style = const StoryCardStyle(),
    this.onStyleChanged, this.onExportingChanged,
    this.storyId = '', this.storyDetails, this.messages = const [], this.storyLabel = ''});
  final String bookTitle, author, body, coverUrl, storyId, storyLabel;
  final StoryDetails? storyDetails;
  final List<Map> messages;
  final StoryCardStyle style;
  final bool blocked;
  final List<StoryHighlight> highlights;
  final ValueChanged<List<StoryHighlight>> onHighlightsChanged;
  final ValueChanged<StoryCardStyle>? onStyleChanged;
  final ValueChanged<bool>? onExportingChanged;
  final VoidCallback onEdit, onSave;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 도구·저장 안내 상태를 가진 `_ReviewStoryViewState`를 만든다.
  @override State<ReviewStoryView> createState() => _ReviewStoryViewState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-14 03:45 · 박건준
/// 클래스: _ReviewStoryViewState
/// 목적: 형광펜 도구·선택·드래그, 공유할 이미지를 만드는 중인지를 관리한다.
class _ReviewStoryViewState extends State<ReviewStoryView> {
  /// 공유할 이미지를 만드는 중이면 true
  bool _exporting = false;

  /// 작성: 기존 개발팀
  /// 함수: _blocked
  /// 목적: 요청 처리 중이거나 공유할 이미지를 만드는 중인지 알려 준다.
  bool get _blocked => widget.blocked || _exporting;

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
  /// 수정: 2026-12-14 03:45 · 박건준
  /// 함수: didUpdateWidget
  /// 목적: 본문이 바뀌면 선택을 비운다.
  /// 인자: oldWidget — 이전 위젯
  @override void didUpdateWidget(covariant ReviewStoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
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
  /// 수정: 2026-12-14 03:45 · 박건준
  /// 함수: _card
  /// 목적: 이 화면의 값으로 이야기 카드를 만든다. 화면에서는 책 정보를 카드
  ///       위 머리말로 따로 그리고, 이미지로 저장할 때는 카드 안에 넣는다.
  ///       "개굴책방에서 나눈 이야기" 출처는 이미지에만 넣는다(15d).
  /// 인자: interactive — 형광펜 편집 본문을 쓰면 true(이미지 저장은 false)
  StoryCard _card({bool interactive = true}) => StoryCard(
    bookTitle: widget.bookTitle, author: widget.author,
    body: widget.body, storyId: widget.storyId, coverUrl: widget.coverUrl,
    details: widget.storyDetails, messages: widget.messages, style: widget.style,
    highlights: widget.highlights, bodyWidget: interactive ? _body() : null, showBook: !interactive,
    showSource: !interactive);

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:32 · 박건준
  /// 함수: _share
  /// 목적: 카드를 이미지로 그려 공유 시트로 넘기고, 실패하면 안내한다. 하는
  ///       중에는 다른 동작을 막는다. 폰에 바로 저장하는 기능은 15j에서 뺐다.
  Future<void> _share() async {
    if (_blocked) return;
    FocusScope.of(context).unfocus();
    setState(() { _exporting = true; _selection = null; _selectionKey++; });
    widget.onExportingChanged?.call(true);
    const frog = AppArtwork.dailyCardFrog; // 카드 아래 개굴이(15h)
    try {
      // → 로직 이동: StoryImageExport.share()
      await StoryImageExport.share(context, card: _card(interactive: false),
        coverUrl: widget.coverUrl, frogAsset: frog);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error is StateError
          ? error.message.toString() : '공유하지 못했어요. 다시 해 주세요.')));
      }
    } finally {
      if (mounted) { setState(() => _exporting = false); widget.onExportingChanged?.call(false); }
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 08:05 · 박건준
  /// 함수: _toolButton
  /// 목적: 도구 단추 하나를 그린다(설명·화면 읽기 이름 포함). 칸 폭은 30
  ///       (지우개 22), 높이 30이다(피그마 동그라미·네모 가운데 간격 30, 15h).
  /// 인자: scale — 카드 배율
  ///       label — 도구 이름
  ///       child — 단추 그림
  ///       onTap — 누르면 할 일
  ///       selected — 고른 도구면 true
  ///       key — 테스트용 열쇠
  ///       width — 칸 폭(피그마 402 단위)
  Widget _toolButton({required double scale, required String label, required Widget child,
      required VoidCallback? onTap, bool selected = false, Key? key, double width = 30}) =>
    Semantics(label: label, button: true, selected: selected, child: Tooltip(message: label,
      child: InkWell(key: key, onTap: onTap, borderRadius: BorderRadius.circular(storyFigmaSize(15, scale)),
        child: SizedBox(width: storyFigmaSize(width, scale), height: storyFigmaSize(30, scale),
          child: Center(child: child)))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 08:05 · 박건준
  /// 함수: _toolbar
  /// 목적: 도구 띠(지우개, 형광펜 네 색, 배경 세 색)를 그린다. 띠는 260×33
  ///       r16.5 흰 바탕, 그림자 0·2·4·20%이고 동그라미는 지름 20(가운데 x
  ///       116·146·176·206), 세로 선 `#E4E4E4`(x 227.5), 배경 네모는 20 r3
  ///       (고른 것만 테두리 `#656565`)이다(피그마 "이야기 8", 15h).
  /// 인자: scale — 카드 배율
  Widget _toolbar(double scale) => Center(child: Container(
    key: const ValueKey('story-card-toolbar'),
    padding: EdgeInsets.fromLTRB(storyFigmaSize(6, scale), storyFigmaSize(1.5, scale),
      storyFigmaSize(8, scale), storyFigmaSize(1.5, scale)),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(storyFigmaSize(16.5, scale)),
      boxShadow: AppShapes.chipShadow),
    child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      _toolButton(scale: scale, label: _tool == -1 ? '지우개 끄기' : '지우개 · 강조 지우기', width: 22,
        selected: _tool == -1, onTap: _blocked ? null : () => _chooseTool(-1),
        child: Icon(_tool == -1 ? Icons.auto_fix_normal : Icons.edit,
          size: 16 * scale, color: const Color(0xFFD18672))),
      for (var i = 0; i < colors.length; i++)
        _toolButton(scale: scale, key: ValueKey('story-highlight-$i'), label: '${names[i]} 형광펜',
          selected: _tool == i, onTap: _blocked ? null : () {
            if (_selection != null && !_selection!.isCollapsed) _paint(i);
            _chooseTool(i);
          }, child: Container(width: storyFigmaSize(20, scale), height: storyFigmaSize(20, scale),
            decoration: BoxDecoration(color: colors[i], shape: BoxShape.circle,
              border: _tool == i ? Border.all(color: const Color(0xFF89585E), width: 1.8 * scale) : null))),
      Container(width: storyFigmaSize(1, scale), height: storyFigmaSize(19, scale),
        margin: EdgeInsets.fromLTRB(storyFigmaSize(6, scale), 0, storyFigmaSize(7, scale), 0),
        color: const Color(0xFFE4E4E4)),
      for (var i = 0; i < storyFrameColors.length; i++)
        _toolButton(scale: scale, key: ValueKey('story-background-$i'), label: '${['크림', '연두', '분홍'][i]} 배경',
          selected: widget.style.background == i,
          onTap: _blocked || widget.onStyleChanged == null ? null : () =>
            widget.onStyleChanged!(widget.style.copyWith(background: i)),
          child: Container(width: storyFigmaSize(20, scale), height: storyFigmaSize(20, scale),
            decoration: BoxDecoration(color: storyFrameColors[i],
              borderRadius: BorderRadius.circular(storyFigmaSize(3, scale)),
              border: widget.style.background == i ? Border.all(color: const Color(0xFF656565)) : null))),
    ])));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 16:38 · 박건준
  /// 함수: _toggle
  /// 목적: 카드 섹션 켜고 끄기 한 줄(이름 12 regular, 줄 높이 35)과 작은
  ///       스위치(`StoryToggle` 23×14)를 그린다. 스위치는 두 줄 모두 x 159에
  ///       세로로 맞춘다(피그마 "이야기 8" 캡처, 15k). 줄 전체를 눌러도 바뀐다.
  /// 인자: scale — 카드 배율
  ///       label — 줄 이름
  ///       selected — 켜져 있으면 true
  ///       action — 누르면 할 일
  ///       keyName — 테스트용 열쇠 이름(스위치에 단다)
  /// 근거: 기획 — 피그마 수정안 5장 "이야기 8"(토글 2개)
  Widget _toggle(double scale, String label, bool selected, VoidCallback action, String keyName) {
    final enabled = !_blocked && widget.onStyleChanged != null;
    return MergeSemantics(child: Semantics(toggled: selected, enabled: enabled,
      child: InkWell(onTap: enabled ? action : null, child: SizedBox(height: storyFigmaSize(35, scale),
        child: Row(children: [
          // 글 칸 폭 134: 글은 x 25, 스위치는 피그마 x 159에서 시작한다
          Flexible(child: ConstrainedBox(constraints: BoxConstraints(minWidth: storyFigmaSize(134, scale)),
            child: Text(label, style: TextStyle(fontSize: storyFigmaSize(12, scale), color: AppColors.black)))),
          StoryToggle(key: ValueKey(keyName), value: selected, scale: scale),
        ])))));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 10:32 · 박건준
  /// 함수: _footer
  /// 목적: [이야기 수정하기] [이야기 저장하기] 버튼(각 158×51, 사이 18)과
  ///       그 아래 가운데 작은 회색 글 버튼 "공유하기"(11 medium `#787878`)를
  ///       그린다. 저장하기는 늘 같은 글이고 처리 중에만 막는다. 이미지로 폰에
  ///       저장하기는 15j에서 뺐다(대표 요청: 공유하기만).
  /// 인자: scale — 카드 배율
  /// 근거: 기획 — 피그마 수정안 D14(하루 카드 저장 → 기록 보관소), 카톡
  ///       2026-12-10 17:56
  Widget _footer(double scale) {
    // 버튼 x 34.5·210.5(오른쪽 여백 33.5, 피그마 "이야기 8")
    return Padding(padding: EdgeInsets.fromLTRB(storyFigmaSize(21.1, scale), storyFigmaSize(32, scale),
        storyFigmaSize(20.1, scale), 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        StoryActionPair(key: const ValueKey('story-action-buttons'), scale: scale,
          leftLabel: '이야기 수정하기', rightLabel: '이야기 저장하기',
          left: _blocked ? null : widget.onEdit, right: _blocked ? null : widget.onSave),
        SizedBox(height: 10 * scale),
        // 공유하기(가운데)
        Center(child: TextButton(key: const ValueKey('story-share-image'), onPressed: _blocked ? null : _share,
          style: TextButton.styleFrom(minimumSize: Size(0, 28 * scale),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.symmetric(horizontal: 4 * scale, vertical: 4 * scale)),
          child: Text(_exporting ? '공유할 이미지를 만들고 있어요…' : '공유하기',
            style: TextStyle(fontSize: storyFigmaSize(11, scale), fontWeight: FontWeight.w500, color: _linkGray)))),
      ]));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 08:05 · 박건준
  /// 함수: build
  /// 목적: 책 머리말, 카드, 도구 띠, 섹션 스위치, 도구 안내, 아래 버튼을
  ///       가운데(최대 너비 450)에 세로로 그린다. 간격은 피그마 "이야기 8"
  ///       (표지 x 33·y 135, 표지 → 종이 30.5, 개굴이 → 도구 띠 10, 도구 띠 →
  ///       스위치 줄 11.5, 스위치 → 버튼 32)이다(15h).
  @override Widget build(BuildContext context) => ColoredBox(color: AppColors.background,
    child: LayoutBuilder(builder: (context, bounds) {
      final width = math.min(bounds.maxWidth, storyPageMaxWidth);
      final scale = storyLayoutScale(width);
      final hasThought = widget.storyDetails?.hasChangedThought == true;
      return Align(alignment: Alignment.topCenter, child: SizedBox(width: width,
        child: SingleChildScrollView(key: const PageStorageKey('story-card-scroll'),
          padding: EdgeInsets.fromLTRB(12 * scale, storyFigmaSize(25, scale), 12 * scale, 20 * scale),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: EdgeInsets.fromLTRB(storyFigmaSize(19.6, scale), 0, 14 * scale, storyFigmaSize(19.3, scale)),
              child: StoryBookHeader(title: widget.bookTitle, author: widget.author, coverUrl: widget.coverUrl,
                chip: widget.storyLabel, chipOnTop: true, coverWidth: storyFigmaSize(107, scale))),
            Center(child: SizedBox(width: storyCardDesignWidth * scale, child: _card())),
            SizedBox(height: storyFigmaSize(6, scale)),
            _toolbar(scale), SizedBox(height: storyFigmaSize(11.5, scale)),
            // 섹션 켜고 끄기: 달라진 생각(대화에서 확인됐을 때만), 개굴이 한마디
            Padding(key: const ValueKey('story-option-toggles'),
              padding: EdgeInsets.only(left: storyFigmaSize(11.6, scale), right: 14 * scale),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
              _toggle(scale, '대화하면서 달라진 생각', widget.style.showChangedThought && hasThought, () {
                if (!hasThought) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:
                    Text('대화에서 확인된 생각의 변화가 아직 없어요. 수정하기에서 내 생각을 더할 수 있어요.')));
                  return;
                }
                widget.onStyleChanged!(widget.style.copyWith(showChangedThought: !widget.style.showChangedThought));
              }, 'toggle-changed-thought'),
              _toggle(scale, '개굴이의 한 마디 보기', widget.style.showFrogComment, () =>
                widget.onStyleChanged!(widget.style.copyWith(showFrogComment: !widget.style.showFrogComment)),
                'toggle-frog-comment'),
            ])),
            if (_tool != -2) Padding(padding: EdgeInsets.only(top: 4 * scale),
              child: Text(_tool == -1 ? '지울 부분을 드래그해 주세요. 다시 누르면 읽기 모드예요.'
                : '본문을 드래그해 주세요. 같은 색을 다시 누르면 읽기 모드예요.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 10 * scale, color: AppColors.mutedGreen))),
            _footer(scale),
          ]))));
    }));
}

/// 작성: 2026-12-15 16:35 · 박건준
/// 클래스: StoryToggle
/// 목적: 이야기 카드 섹션 켜고 끄기의 작은 스위치(피그마 "이야기 8" 캡처
///       23×14). 꺼지면 검정 테두리 2와 왼쪽 검정 점, 켜지면 검정 채움과
///       오른쪽 흰 점(지름 7). 누르기는 감싼 줄(`InkWell`)이 맡는다(15k).
class StoryToggle extends StatelessWidget {
  /// 작성: 2026-12-15 16:35 · 박건준
  /// 함수: StoryToggle
  /// 목적: 스위치를 만든다.
  /// 인자: value — 켜져 있으면 true
  ///       scale — 카드 배율(피그마 폭 402 값에 곱한다)
  const StoryToggle({super.key, required this.value, this.scale = 1});

  final bool value;
  final double scale;

  /// 작성: 2026-12-15 16:35 · 박건준
  /// 함수: build
  /// 목적: 알약 모양 틀과 점을 그린다. 켜고 끌 때 점이 미끄러진다.
  @override
  Widget build(BuildContext context) {
    final width = storyFigmaSize(23, scale);
    final height = storyFigmaSize(14, scale);
    final dot = storyFigmaSize(7, scale);
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(duration: still ? Duration.zero : const Duration(milliseconds: 150),
      width: width, height: height, padding: EdgeInsets.symmetric(horizontal: storyFigmaSize(1.6, scale)),
      decoration: BoxDecoration(color: value ? AppColors.black : Colors.transparent,
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(color: AppColors.black, width: storyFigmaSize(2, scale))),
      child: AnimatedAlign(duration: still ? Duration.zero : const Duration(milliseconds: 150),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(width: dot, height: dot, decoration: BoxDecoration(shape: BoxShape.circle,
          color: value ? Colors.white : AppColors.black))));
  }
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
  /// 수정: 2026-12-14 20:20 · 박건준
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
      const Text('수정 완료 후 카드에서 이야기 저장하기를 눌러 주세요.', textAlign: TextAlign.center,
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
  /// 수정: 2026-12-15 08:05 · 박건준
  /// 함수: build
  /// 목적: 너비에 따라 버튼을 가로 또는 세로로 놓는다.
  @override Widget build(BuildContext context) {
    double f(double v) => storyFigmaSize(v, scale); // 피그마 402 단위 값
    // 158×51 r14.5, 테두리 `#A8A8A8`(피그마 "이야기 8", 15h)
    final outline = OutlinedButton(onPressed: left,
      style: OutlinedButton.styleFrom(foregroundColor: AppColors.chipInk, backgroundColor: Colors.white,
        minimumSize: Size(0, f(51)), side: const BorderSide(color: _buttonLine),
        padding: EdgeInsets.symmetric(horizontal: f(10), vertical: f(8)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(f(14.5)))),
      child: Text(leftLabel, textAlign: TextAlign.center, style: TextStyle(fontSize: storyFigmaSize(13, scale),
        fontWeight: FontWeight.w500)));
    final filled = FilledButton(onPressed: right,
      style: FilledButton.styleFrom(backgroundColor: _saveFill, foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFF8F9970), disabledForegroundColor: Colors.white,
        minimumSize: Size(0, f(51)), padding: EdgeInsets.symmetric(horizontal: f(10), vertical: f(8)),
        side: const BorderSide(color: _buttonLine),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(f(14.5)))),
      child: Text(rightLabel, textAlign: TextAlign.center, style: TextStyle(fontSize: storyFigmaSize(13, scale),
        fontWeight: FontWeight.w600)));
    return LayoutBuilder(builder: (context, bounds) {
      if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(scale) < 260) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [outline, SizedBox(height: f(10)), filled]);
      }
      return Row(children: [Expanded(child: outline), SizedBox(width: f(18)), Expanded(child: filled)]);
    });
  }
}
