import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/data/session_repository.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/widgets/book_cover.dart';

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
/// 클래스: StoryStartOptions
/// 목적: 시트에 보일 선택지 조건. 이 책의 대화 세션으로 정한다.
///       - previousId·previousDate·previousWords: 어제 이야기 이어서에 쓸
///         지난 대화(오늘보다 앞 날짜 중 가장 최근, 감상이 있는 것)
///       - hasToday: 오늘 이 책으로 나눈 대화가 있다
///       마무리 대화(completion)와 위기로 잠긴 대화는 고르지 않는다.
class StoryStartOptions {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: StoryStartOptions
  /// 목적: 조건 값을 만든다.
  /// 인자: previousId — 지난 대화 세션 id. 없으면 null
  ///       previousDate — 그 대화 날짜
  ///       previousWords — 그 대화의 마지막 감상
  ///       hasToday — 오늘 대화가 있으면 true
  const StoryStartOptions({this.previousId, this.previousDate = '', this.previousWords = '', this.hasToday = false});
  final String? previousId;
  final String previousDate, previousWords;
  final bool hasToday;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: StoryStartOptions.fromSessions
  /// 목적: 세션 목록에서 조건을 고른다.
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
    final earlier = usable.where((e) {
      final date = e.value['date'];
      final preview = e.value['preview'];
      final materials = preview is Map ? preview['materialCount'] : null;
      return date is String && date.isNotEmpty && date.compareTo(today) < 0 && materials is num && materials > 0;
    }).toList()
      ..sort((a, b) => '${b.value['date']}'.compareTo('${a.value['date']}') != 0
          ? '${b.value['date']}'.compareTo('${a.value['date']}') : time(b.value).compareTo(time(a.value)));
    if (earlier.isEmpty) return StoryStartOptions(hasToday: hasToday);
    final best = earlier.first;
    final preview = best.value['preview'];
    final words = preview is Map ? preview['lastUserWords'] : null;
    return StoryStartOptions(previousId: best.key, previousDate: '${best.value['date']}',
        previousWords: words is String ? words.trim() : '', hasToday: hasToday);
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
/// 클래스: StoryStartPick
/// 목적: 시트가 돌려주는 결과(고른 선택지, 어제 이야기 이어서면 이전 세션 id).
class StoryStartPick {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: StoryStartPick
  /// 목적: 결과를 만든다.
  /// 인자: choice — 고른 선택지
  ///       previousId — 이어 갈 이전 세션 id(previous일 때만)
  const StoryStartPick(this.choice, {this.previousId});
  final StoryStartChoice choice;
  final String? previousId;
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: StoryStartSheet
/// 목적: "오늘은 어떤 이야기를 할까?" 아래 창(피그마 06b, 책갈피 요소 제외).
///       책 정보와 선택지(어제 이야기 이어서·새 이야기·오늘 기록 이어서 하기·
///       다 읽었어)를 보여 주고, 고른 것을 `StoryStartPick`으로 돌려준다.
///       - 어제 이야기 이어서: 지난 대화가 있을 때만(날짜·마지막 감상)
///       - 오늘 기록 이어서 하기: 오늘 대화가 있을 때만
///       - 다 읽었어: 아직 읽는 중인 책일 때만
///       처음 고른 칸은 오늘 기록 → 지난 대화 → 새 이야기 순이다.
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
  /// 함수: _read
  /// 목적: 선택지 조건을 읽고 처음 고를 칸을 정한다. 실패하면 새 이야기만
  ///       고를 수 있게 하고 안내를 띄운다.
  Future<void> _read() async {
    setState(() { _options = null; _error = null; });
    try {
      final options = await widget.load();
      if (!mounted) return;
      setState(() {
        _options = options;
        _choice = options.hasToday ? StoryStartChoice.today
            : options.previousId != null ? StoryStartChoice.previous : StoryStartChoice.fresh;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _options = const StoryStartOptions();
          _error = '지난 대화를 불러오지 못했어. 새 이야기로 시작할 수 있어.';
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
  /// 함수: _start
  /// 목적: 고른 칸을 결과로 돌려주며 창을 닫는다.
  void _start() => Navigator.pop(context, StoryStartPick(_choice,
      previousId: _choice == StoryStartChoice.previous ? _options?.previousId : null));

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: build
  /// 목적: 제목, 책 정보, 선택지 칸, 시작 버튼을 그린다.
  @override
  Widget build(BuildContext context) {
    final options = _options;
    return Container(
      decoration: const BoxDecoration(color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: SafeArea(top: false, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.line,
              borderRadius: BorderRadius.circular(5)))),
          const SizedBox(height: 14),
          Row(children: [
            const Expanded(child: Text('오늘은 어떤 이야기를 할까?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.ink))),
            IconButton(onPressed: () => Navigator.pop(context), tooltip: '닫기', icon: const Icon(Icons.close, size: 20)),
          ]),
          const Text('다 골라도 괜찮고, 바로 시작해도 돼', style: TextStyle(fontSize: 12, color: AppColors.primary)),
          const SizedBox(height: 16),
          // 책 정보(표지·제목·저자)
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppColors.surface,
              borderRadius: AppShapes.radiusCard, border: Border.all(color: AppColors.line)),
            child: Row(children: [
              BookCover(title: _text('title'), url: _text('cover'), width: 40),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_text('title'), maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.ink)),
                const SizedBox(height: 4),
                Text(_text('author'), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.primary)),
              ])),
            ])),
          const SizedBox(height: 14),
          if (options == null)
            const Padding(padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(color: AppColors.primary)))
          else ...[
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.dangerText))),
            // 선택지 칸(두 칸씩)
            LayoutBuilder(builder: (context, bounds) {
              final width = (bounds.maxWidth - 10) / 2;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                if (options.previousId != null) SizedBox(width: width, child: _tile(StoryStartChoice.previous,
                    '어제 이야기 이어서', [storyDayLabel(options.previousDate),
                      if (options.previousWords.isNotEmpty) '"${options.previousWords}"'].where((t) => t.isNotEmpty).join(' · '))),
                SizedBox(width: width, child: _tile(StoryStartChoice.fresh, '새 이야기', '오늘 읽은 부분부터 시작')),
                if (options.hasToday) SizedBox(width: width, child: _tile(StoryStartChoice.today,
                    '오늘 기록 이어서 하기', '오늘 나눈 이야기에 더하기')),
                if (!_completed) SizedBox(width: width, child: _tile(StoryStartChoice.finished,
                    '다 읽었어', '완독 화면으로 가기')),
              ]);
            }),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, height: AppShapes.buttonHeight, child: FilledButton(
              key: const ValueKey('story-start-button'),
              onPressed: _start, style: AppShapes.primaryButton(),
              child: Text(_choice == StoryStartChoice.finished ? '다 읽었어!' : '개굴이랑 이야기 시작'),
            )),
          ],
        ]))),
    );
  }

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: _tile
  /// 목적: 선택지 칸 하나(제목·부제)를 그린다. 고른 칸은 초록 테두리다.
  /// 인자: choice — 이 칸의 선택지
  ///       title — 칸 제목
  ///       subtitle — 칸 부제
  Widget _tile(StoryStartChoice choice, String title, String subtitle) {
    final selected = _choice == choice;
    return Semantics(selected: selected, button: true, child: OutlinedButton(
      key: ValueKey('story-start-${choice.name}'),
      onPressed: () => setState(() => _choice = choice),
      style: OutlinedButton.styleFrom(backgroundColor: selected ? AppColors.primarySoft : AppColors.surface,
          side: BorderSide(color: selected ? AppColors.primary : AppColors.line, width: selected ? 1.5 : 1),
          padding: const EdgeInsets.all(12), alignment: Alignment.centerLeft,
          shape: const RoundedRectangleBorder(borderRadius: AppShapes.radiusMedium)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink)),
        const SizedBox(height: 5),
        Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ]),
    ));
  }
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: StoryStartLoading
/// 목적: 대화를 여는 동안 보이는 화면(피그마 06b 가운데: 책 읽는 개굴이,
///       "어제 이야기를 다시 펼치는 중…", 점 세 개). 시작 요청이 끝나면
///       `onReady`로 대화 화면을 연다. 실패하면 다시 시도·닫기를 보여 준다.
class StoryStartLoading extends StatefulWidget {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: StoryStartLoading
  /// 목적: 대기 화면을 만든다.
  /// 인자: message — 가운데 문구
  ///       start — 시작 요청(열 세션 id를 돌려준다)
  ///       onReady — 세션 id를 받아 대화 화면으로 바꾼다
  ///       errorText — 오류를 화면 문구로 바꾼다
  const StoryStartLoading({super.key, required this.message, required this.start, required this.onReady,
    required this.errorText});
  final String message;
  final Future<String> Function() start;
  final void Function(BuildContext context, String sessionId) onReady;
  final String Function(Object error) errorText;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: messageFor
  /// 목적: 고른 선택지에 맞는 대기 문구를 만든다.
  /// 인자: choice — 고른 선택지
  static String messageFor(StoryStartChoice choice) => switch (choice) {
    StoryStartChoice.previous => '어제 이야기를 다시 펼치는 중…',
    StoryStartChoice.today => '오늘 이야기를 다시 펼치는 중…',
    _ => '새 이야기를 펼치는 중…',
  };

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: createState
  /// 목적: 요청 상태를 가진 `_StoryStartLoadingState`를 만든다.
  @override
  State<StoryStartLoading> createState() => _StoryStartLoadingState();
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: _StoryStartLoadingState
/// 목적: 시작 요청과 오류 상태를 관리한다.
class _StoryStartLoadingState extends State<StoryStartLoading> {
  /// 마지막 오류 문구. 요청 중이거나 성공이면 null
  String? _error;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: initState
  /// 목적: 화면을 열면 바로 시작을 요청한다.
  @override
  void initState() { super.initState(); _run(); }

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: _run
  /// 목적: 시작을 요청하고 성공하면 대화 화면으로 바꾼다.
  Future<void> _run() async {
    setState(() => _error = null);
    try {
      final id = await widget.start();
      if (mounted) widget.onReady(context, id);
    } catch (e) {
      if (mounted) setState(() => _error = widget.errorText(e));
    }
  }

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: build
  /// 목적: 개굴이 그림·문구·점, 또는 오류와 버튼을 그린다.
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(child: Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        Image.asset('assets/images/frog_reading.png', width: 170, height: 170, fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.menu_book, size: 80, color: AppColors.sage)),
        const SizedBox(height: 20),
        Semantics(liveRegion: true, child: Text(_error ?? widget.message, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, height: 1.5, color: _error == null ? AppColors.ink : AppColors.dangerText))),
        const SizedBox(height: 16),
        if (_error == null)
          // 진행 표시 점 세 개(가운데가 진한 점)
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 3; i++) Container(width: 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(shape: BoxShape.circle, color: i == 1 ? AppColors.primary : AppColors.line)),
          ])
        else Wrap(spacing: 10, children: [
          FilledButton(onPressed: _run, style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              child: const Text('다시 시도')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('닫기')),
        ]),
      ])))),
  );
}
