import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/data/session_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
import '../../core/design/app_shapes.dart';
import '../../core/widgets/book_cover.dart';
import '../story/story_book_header.dart';
import 'home_dashboard.dart';
import '../../core/widgets/app_back_button.dart';

/// 작성: 2026-12-15 01:42 · 박건준
/// 변수: _divider
/// 목적: 시작 시트의 책 정보와 선택지 칸 사이 선 색(`#CECECE`).
/// 근거: 기획 — 피그마 배치값 표 "이야기 1"(15g)
const _divider = Color(0xFFCECECE);

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: StoryStartChoice
/// 목적: "오늘은 어떤 이야기를 할까?" 시트의 선택지.
///       - previous: 어제 이야기 이어서(이 책의 지난 대화, 가장 최근 날짜)
///       - fresh: 새 이야기
///       - today: 오늘 기록 이어서 하기(오늘 이미 대화했을 때)
///       - finished: 다 읽었어(완독 화면으로)
/// 근거: 기획 — 최종기획서 4-4 "오늘의 이야기" 흐름 2, 10단계 결정 "시트"
enum StoryStartChoice { previous, fresh, today, finished }

/// 작성: 2026-12-01 14:30 · 박건준
/// 함수: kstToday
/// 목적: 한국 날짜(YYYY-MM-DD)를 만든다. 서버 세션의 `date`와 같은 기준이다.
/// 인자: now — 기준 시각. 없으면 지금
String kstToday([DateTime? now]) {
  final k = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9));
  String two(int v) => v.toString().padLeft(2, '0');
  return '${k.year}-${two(k.month)}-${two(k.day)}';
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 함수: storyDayLabel
/// 목적: 날짜(YYYY-MM-DD)를 "11월 28일"로 바꾼다.
/// 인자: date — 날짜
/// 반환: 문구. 형식이 다르면 빈 글
String storyDayLabel(String date) {
  final parts = date.split('-');
  if (parts.length != 3) return '';
  return '${int.tryParse(parts[1]) ?? parts[1]}월 ${int.tryParse(parts[2]) ?? parts[2]}일';
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 수정: 2026-12-09 11:41 · 박건준
/// 클래스: StoryStartOptions
/// 목적: 시트에 보일 선택지 조건. 이 책의 대화 세션으로 정한다.
///       - previousId·previousDate·previousWords: 어제 이야기 이어서에 쓸
///         지난 대화(오늘보다 앞 날짜 중 가장 최근, 감상이 있는 것)
///       - hasToday: 오늘 이 책으로 나눈 대화가 있다
///       - stories: 이야기 수(daily 세션의 서로 다른 날짜 수, D8)
///       마무리 대화(completion)와 위기로 잠긴 대화는 고르지 않는다.
class StoryStartOptions {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: StoryStartOptions
  /// 목적: 조건 값을 만든다.
  /// 인자: previousId — 지난 대화 세션 id. 없으면 null
  ///       previousDate — 그 대화 날짜
  ///       previousWords — 그 대화의 마지막 감상
  ///       hasToday — 오늘 대화가 있으면 true
  ///       stories — 이야기 수. 모르면 null
  const StoryStartOptions({this.previousId, this.previousDate = '', this.previousWords = '', this.hasToday = false,
    this.stories});
  final String? previousId;
  final String previousDate, previousWords;
  final bool hasToday;
  final int? stories;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-09 11:41 · 박건준
  /// 함수: StoryStartOptions.fromSessions
  /// 목적: 세션 목록에서 조건을 고르고 이야기 수를 센다(이야기 수는 위기
  ///       대화도 센다. `SessionRepository.storyCount`와 같은 기준).
  /// 인자: sessions — 세션 id → 세션 문서 필드
  ///       today — 오늘 한국 날짜(YYYY-MM-DD)
  factory StoryStartOptions.fromSessions(Map<String, Map<String, dynamic>> sessions, String today) {
    int time(Map<String, dynamic> d) {
      final t = d['updatedAt'];
      return t is Timestamp ? t.millisecondsSinceEpoch : 0;
    }
    final usable = sessions.entries.where((e) => e.value['mode'] != 'completion' && e.value['crisisFlagged'] != true
        && ((e.value['crisisNotifiedLevel'] as num?) ?? 0) < 2).toList();
    final hasToday = usable.any((e) => e.value['date'] == today);
    final stories = {
      for (final e in sessions.values) if (e['mode'] == 'daily' && e['date'] is String) e['date'] as String,
    }.length;
    final earlier = usable.where((e) {
      final date = e.value['date'];
      final preview = e.value['preview'];
      final materials = preview is Map ? preview['materialCount'] : null;
      return date is String && date.isNotEmpty && date.compareTo(today) < 0 && materials is num && materials > 0;
    }).toList()
      ..sort((a, b) => '${b.value['date']}'.compareTo('${a.value['date']}') != 0
          ? '${b.value['date']}'.compareTo('${a.value['date']}') : time(b.value).compareTo(time(a.value)));
    if (earlier.isEmpty) return StoryStartOptions(hasToday: hasToday, stories: stories);
    final best = earlier.first;
    final preview = best.value['preview'];
    final words = preview is Map ? preview['lastUserWords'] : null;
    return StoryStartOptions(previousId: best.key, previousDate: '${best.value['date']}',
        previousWords: words is String ? words.trim() : '', hasToday: hasToday, stories: stories);
  }
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 함수: loadStoryStartOptions
/// 목적: 서버에서 이 책의 대화 세션을 읽어 시트 조건을 만든다.
/// 인자: uid — 사용자 id
///       bookId — 서재 책 문서 id
///       repository — 세션 저장소(테스트에서 바꿔 넣을 때만)
Future<StoryStartOptions> loadStoryStartOptions(String uid, String bookId, {SessionRepository? repository}) async {
  // → 외부 API: Firestore(이 책의 대화 세션)
  final rows = await (repository ?? SessionRepository()).forBook(uid, bookId).get(const GetOptions(source: Source.server));
  return StoryStartOptions.fromSessions({for (final d in rows.docs) d.id: d.data()}, kstToday());
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 수정: 2026-12-09 11:42 · 박건준
/// 클래스: StoryStartPick
/// 목적: 시트가 돌려주는 결과(고른 선택지, 어제 이야기 이어서면 이전 세션 id,
///       책 화면에 보일 이야기 수).
class StoryStartPick {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: StoryStartPick
  /// 목적: 결과를 만든다.
  /// 인자: choice — 고른 선택지
  ///       previousId — 이어 갈 이전 세션 id(previous일 때만)
  ///       stories — 이야기 수. 모르면 null
  const StoryStartPick(this.choice, {this.previousId, this.stories});
  final StoryStartChoice choice;
  final String? previousId;
  final int? stories;
}


/// 작성: 2026-12-01 14:30 · 박건준
/// 수정: 2026-12-09 11:41 · 박건준
/// 클래스: StoryStartSheet
/// 목적: "오늘은 어떤 이야기를 할까요?" 아래 창(피그마 이야기 1, D7·D8).
///       책 정보와 선택지를 보여 주고, 고른 것을 `StoryStartPick`으로 돌려준다.
///       - 기본 두 칸: 새 이야기, 완독(아직 읽는 중인 책일 때만)
///       - 어제 이야기 이어서: 지난 대화가 있을 때만(날짜·마지막 감상)
///       - 오늘 기록 이어서 하기: 오늘 대화가 있을 때만
///       칸은 두 칸씩 줄바꿈한다. 처음 고른 칸은 오늘 기록 → 지난 대화 → 새
///       이야기 순이다. 닫기 버튼 없이 아래로 끌어 닫는다.
class StoryStartSheet extends StatefulWidget {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: StoryStartSheet
  /// 목적: 시트를 만든다.
  /// 인자: book — 서재 책 문서 필드(제목·저자·표지·상태)
  ///       load — 선택지 조건을 읽는 함수
  const StoryStartSheet({super.key, required this.book, required this.load});
  final Map<String, dynamic> book;
  final Future<StoryStartOptions> Function() load;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: createState
  /// 목적: 조건 읽기·선택 상태를 가진 `_StoryStartSheetState`를 만든다.
  @override
  State<StoryStartSheet> createState() => _StoryStartSheetState();
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: _StoryStartSheetState
/// 목적: 선택지 조건 읽기, 고른 칸을 관리한다.
class _StoryStartSheetState extends State<StoryStartSheet> {
  /// 읽은 선택지 조건. 읽기 전이면 null
  StoryStartOptions? _options;

  /// 조건 읽기 오류 문구. 없으면 null
  String? _error;

  /// 고른 칸
  StoryStartChoice _choice = StoryStartChoice.fresh;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: initState
  /// 목적: 창을 열면 선택지 조건을 읽는다.
  @override
  void initState() { super.initState(); _read(); }

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-15 08:18 · 박건준
  /// 함수: _read
  /// 목적: 선택지 조건을 읽는다. 처음 고른 칸은 늘 "새 이야기"다(15h S5,
  ///       시작 버튼이 바로 켜져 있다). 실패하면 새 이야기만 고를 수 있게 하고
  ///       안내를 띄운다.
  Future<void> _read() async {
    setState(() { _options = null; _error = null; });
    try {
      final options = await widget.load();
      if (!mounted) return;
      setState(() {
        _options = options;
        _choice = StoryStartChoice.fresh;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _options = const StoryStartOptions();
          _error = '지난 대화를 불러오지 못했어요. 새 이야기로 시작할 수 있어요.';
        });
      }
    }
  }

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: _completed
  /// 목적: 다 읽은 책인지 알려 준다.
  bool get _completed => widget.book['status'] == 'completed';

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: _text
  /// 목적: 책 문서의 글 값을 읽는다.
  /// 인자: key — 필드 이름
  String _text(String key) => widget.book[key] is String ? (widget.book[key] as String).trim() : '';

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-09 11:42 · 박건준
  /// 함수: _start
  /// 목적: 고른 칸을 결과로 돌려주며 창을 닫는다.
  void _start() => Navigator.pop(context, StoryStartPick(_choice,
      previousId: _choice == StoryStartChoice.previous ? _options?.previousId : null, stories: _options?.stories));

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-15 08:19 · 박건준
  /// 함수: build
  /// 목적: 손잡이, 제목, 책 정보(표지·제목·저자·이야기 수 칩), 선, 선택지
  ///       칸, 시작 버튼을 그린다. 세로 간격은 피그마 배치값 표 "이야기 1"
  ///       (손잡이 아래 제목 25, 표지 위 끝에서 책 제목 13.5, 칩 x 126, 15h).
  @override
  Widget build(BuildContext context) {
    final options = _options;
    return Container(
      decoration: const BoxDecoration(color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: SafeArea(top: false, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(27, 12, 27, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          // 손잡이 70×4 `#AFAFAF`(바텀시트 테마와 같은 값)
          Center(child: Container(width: 70, height: 4, decoration: BoxDecoration(color: AppColors.sheetHandle,
              borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 21),
          const Text('오늘은 어떤 이야기를 할까요?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 20.5),
          // 책 정보(사각형 없이 표지·제목·저자·이야기 수 칩)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(left: 7),
                child: BookCover(title: _text('title'), url: _text('cover'), width: 76)),
            const SizedBox(width: 22),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 8),
              Text(_text('title'), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.black)),
              const SizedBox(height: 8),
              Text(_text('author'), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.grayAuthor)),
              const SizedBox(height: 27),
              // 칩은 글보다 6 왼쪽에서 시작한다(피그마 칩 x 126, 글 x 132)
              Transform.translate(offset: const Offset(-6, 0), child: StoryChip(
                  HomeCurrentBook.status(widget.book, options?.stories), icon: null,
                  shadow: AppShapes.chipShadow, minWidth: 120, key: const ValueKey('story-start-count'))),
            ])),
          ]),
          const SizedBox(height: 17),
          const Divider(height: 1, thickness: 1, color: _divider),
          const SizedBox(height: 20),
          if (options == null)
            const Padding(padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(color: AppColors.primary)))
          else ...[
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.dangerText))),
            // 선택지 칸(두 칸씩). 기본 두 칸 뒤에 조건부 칸을 더한다
            Padding(padding: const EdgeInsets.symmetric(horizontal: 3.5), child: LayoutBuilder(builder: (context, bounds) {
              final width = (bounds.maxWidth - 19) / 2;
              return Wrap(spacing: 19, runSpacing: 19, children: [
                SizedBox(width: width, child: _tile(StoryStartChoice.fresh, '새 이야기', '오늘 읽은 부분부터 시작')),
                if (!_completed) SizedBox(width: width, child: _tile(StoryStartChoice.finished,
                    '완독', '완독 화면으로 가기')),
                if (options.previousId != null) SizedBox(width: width, child: _tile(StoryStartChoice.previous,
                    '어제 이야기 이어서', [storyDayLabel(options.previousDate),
                      if (options.previousWords.isNotEmpty) '"${options.previousWords}"'].where((t) => t.isNotEmpty).join(' · '))),
                if (options.hasToday) SizedBox(width: width, child: _tile(StoryStartChoice.today,
                    '오늘 기록 이어서 하기', '오늘 나눈 이야기에 더하기')),
              ]);
            })),
            const SizedBox(height: 32),
            SizedBox(width: double.infinity, child: FilledButton(
              key: const ValueKey('story-start-button'),
              onPressed: _start, style: AppShapes.softButton(),
              child: const Text('개굴이랑 이야기하기'),
            )),
          ],
        ]))),
    );
  }

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-15 01:41 · 박건준
  /// 함수: _tile
  /// 목적: 선택지 칸 하나(제목·부제)를 그린다. 고른 칸은 2장 선택 값
  ///       (#46AF52 7%, 주색 1px)이고 고르지 않은 칸은 흰 바탕에
  ///       `#C7C7C7` 테두리다. 칸은 161×79 r14.5(피그마 배치값 표 "이야기 1").
  /// 인자: choice — 이 칸의 선택지
  ///       title — 칸 제목
  ///       subtitle — 칸 부제
  Widget _tile(StoryStartChoice choice, String title, String subtitle) {
    final selected = _choice == choice;
    return Semantics(selected: selected, button: true, child: OutlinedButton(
      key: ValueKey('story-start-${choice.name}'),
      onPressed: () => setState(() => _choice = choice),
      style: OutlinedButton.styleFrom(backgroundColor: selected ? AppColors.selectedFill : Colors.white,
          side: BorderSide(color: selected ? AppColors.primary : AppColors.tileBorder),
          padding: const EdgeInsets.fromLTRB(15.5, 14, 12, 14), alignment: Alignment.centerLeft,
          minimumSize: const Size(0, 79),
          shape: const RoundedRectangleBorder(borderRadius: AppShapes.tileRadius)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.black)),
        const SizedBox(height: 6),
        Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: Color(0xFF535353))),
      ]),
    ));
  }
}

/// 작성: 2026-12-09 11:41 · 박건준
/// 클래스: StoryBookPage
/// 목적: 시작 시트 다음의 책 화면(피그마 이야기 2). 큰 표지, 제목·저자,
///       "읽는 중 · 이야기 N" 칩, [이야기 시작하기]. 예전 대기 화면
///       (`StoryStartLoading`, "새 이야기를 펼치는 중…")을 대신한다.
///       버튼을 누르면
///       1) 처음 대화면 개굴이 고르기(`pickTone`, 이야기 6). 닫으면 멈춘다
///       2) 시작 요청(`start`, 버튼 안 진행 표시)
///       3) 성공하면 `onReady`로 대화 화면을 연다. 실패하면 문구와 다시 시도
/// 근거: 기획 — 피그마 수정안 5장 "이야기 2", D5
class StoryBookPage extends StatefulWidget {
  /// 작성: 2026-12-09 11:41 · 박건준
  /// 함수: StoryBookPage
  /// 목적: 책 화면을 만든다.
  /// 인자: book — 서재 책 문서 필드(제목·저자·표지·상태)
  ///       stories — 이야기 수. 모르면 null
  ///       start — 시작 요청(열 세션 id를 돌려준다)
  ///       onReady — 세션 id를 받아 대화 화면으로 바꾼다
  ///       errorText — 오류를 화면 문구로 바꾼다
  ///       pickTone — 처음이면 개굴이를 고르게 한다. 고르지 않고 닫으면 false
  const StoryBookPage({super.key, required this.book, this.stories, required this.start,
    required this.onReady, required this.errorText, required this.pickTone});
  final Map<String, dynamic> book;
  final int? stories;
  final Future<String> Function() start;
  final void Function(BuildContext context, String sessionId) onReady;
  final String Function(Object error) errorText;
  final Future<bool> Function(BuildContext context) pickTone;

  /// 작성: 2026-12-09 11:41 · 박건준
  /// 함수: createState
  /// 목적: 요청 상태를 가진 `_StoryBookPageState`를 만든다.
  @override
  State<StoryBookPage> createState() => _StoryBookPageState();
}

/// 작성: 2026-12-09 11:41 · 박건준
/// 클래스: _StoryBookPageState
/// 목적: 시작 요청 중 여부와 오류 문구를 관리한다.
class _StoryBookPageState extends State<StoryBookPage> {
  /// 시작 요청 중이면 true
  bool _busy = false;

  /// 마지막 오류 문구. 없으면 null
  String? _error;

  /// 작성: 2026-12-09 11:41 · 박건준
  /// 함수: _text
  /// 목적: 책 문서의 글 값을 읽는다.
  /// 인자: key — 필드 이름
  String _text(String key) => widget.book[key] is String ? (widget.book[key] as String).trim() : '';

  /// 작성: 2026-12-09 11:41 · 박건준
  /// 함수: _run
  /// 목적: 개굴이 고르기(처음일 때) → 시작 요청 → 대화 화면 순서로 진행한다.
  Future<void> _run() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      // → 로직 이동: TonePickerPage()(처음일 때만)
      if (!await widget.pickTone(context)) return;
      final id = await widget.start();
      if (mounted) widget.onReady(context, id);
    } catch (e) {
      if (mounted) setState(() => _error = widget.errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 작성: 2026-12-09 11:41 · 박건준
  /// 수정: 2026-12-15 09:46 · 박건준
  /// 함수: build
  /// 목적: 앱 바("이야기"), 가운데 표지·제목·저자·칩, 아래 오류 문구와
  ///       버튼을 그린다. 바깥 스크롤 하나로 두고 버튼은 아래에 붙인다.
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
        elevation: 0, scrolledUnderElevation: 0, centerTitle: true, foregroundColor: AppColors.black,
        leading: appBackButton(context),
        title: const Text('이야기', style: AppText.appBarTitle)),
    body: SafeArea(top: false, child: CustomScrollView(slivers: [
      SliverFillRemaining(hasScrollBody: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(27, 12, 27, 14),
        // 위 묶음(표지·제목·저자·칩)과 아래 버튼. 버튼은 늘 아래에 붙는다
        child: Column(children: [Expanded(child: Column(children: [
          // 표지 위 끝은 피그마 y 241(앱 바 아래 131). 화면이 낮으면 이 간격만
          // 줄인다(고유 높이 0이라 낮은 화면에서 버튼을 밀어내지 않는다)
          Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 119),
              child: const SizedBox.expand())),
          // 표지 170×254, 그림자 3·6·8·20%(피그마 배치값 표 "이야기 2")
          BookCover(title: _text('title'), url: _text('cover'), width: 170,
              shadow: const [BoxShadow(color: Color(0x33000000), offset: Offset(3, 6), blurRadius: 8)]),
          const SizedBox(height: 37.5),
          Text(_text('title'), textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w600, color: AppColors.black)),
          const SizedBox(height: 12),
          Text(_text('author'), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, color: AppColors.grayAuthor)),
          const SizedBox(height: 28.5),
          // 칩은 그림자 없이 연두 #EBEFDE 바탕만(피그마 배치값 표 "이야기 2", 15i)
          StoryChip(HomeCurrentBook.status(widget.book, widget.stories), icon: null,
              fill: AppColors.resultCard, shadow: const [], minWidth: 120, key: const ValueKey('story-book-count')),
          ])),
          const SizedBox(height: 24),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(liveRegion: true, child: Text(_error!, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.dangerText)))),
          SizedBox(width: double.infinity, child: FilledButton(
            key: const ValueKey('story-book-start'), onPressed: _busy ? null : _run, style: AppShapes.softButton(),
            child: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2,
                    color: Colors.white, semanticsLabel: '이야기를 여는 중'))
                : Text(_error == null ? '이야기 시작하기' : '다시 시도'))),
        ]),
      )),
    ])),
  );
}
