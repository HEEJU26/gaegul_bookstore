import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';
import '../../core/data/session_repository.dart';
import '../../core/design/app_text.dart';
import '../../core/design/story_card_style.dart';
import '../../core/widgets/book_cover.dart';
import '../library/library_flow.dart';
import '../library/shelf_repository.dart';
import '../story/daily_card_page.dart';
import '../story/daily_entry_repository.dart';
import '../story/story_book_header.dart';
import '../story/story_card.dart';
import '../story/story_details.dart';
import '../story/story_highlight.dart';
import '../../core/widgets/app_back_button.dart';
import '../../core/widgets/app_bar_title.dart';

/// 작성: 2026-12-01 14:35 · 박건준
/// 수정: 2026-12-09 11:54 · 박건준
/// 클래스: CalendarEntry
/// 목적: 달력에 놓을 하루 카드 하나(id, 책 id·제목·저자·표지, 날짜, 오늘의
///       한 줄, 본문, 카드 문서 값).
class CalendarEntry {
  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-09 11:54 · 박건준
  /// 함수: CalendarEntry
  /// 목적: 값을 만든다.
  /// 인자: id — 하루 카드 id
  ///       bookTitle — 책 제목
  ///       cover — 표지 주소(없으면 빈 글)
  ///       oneLine — 오늘의 한 줄
  ///       body — 본문
  ///       bookId — 서재 책 문서 id(몇 번째 이야기를 셀 때)
  ///       author — 저자
  ///       date — 날짜(YYYY-MM-DD)
  ///       data — 하루 카드 문서(형광펜·꾸미기·한마디·개굴이 그림)
  const CalendarEntry({required this.id, required this.bookTitle, this.cover = '', this.oneLine = '',
    this.body = '', this.bookId = '', this.author = '', this.date = '', this.data = const {}});
  final String id, bookTitle, cover, oneLine, body, bookId, author, date;
  final Map<String, dynamic> data;
}

/// 작성: 2026-12-01 14:35 · 박건준
/// 클래스: CalendarDay
/// 목적: 달력 하루 칸의 값(그날 하루 카드들, 그날 다 읽은 책 제목들).
class CalendarDay {
  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: CalendarDay
  /// 목적: 값을 만든다.
  /// 인자: entries — 그날 하루 카드(만든 순서)
  ///       completed — 그날 다 읽은 책 제목
  const CalendarDay({this.entries = const [], this.completed = const []});
  final List<CalendarEntry> entries;
  final List<String> completed;
}

/// 작성: 2026-12-01 14:35 · 박건준
/// 수정: 2026-12-09 11:54 · 박건준
/// 함수: calendarMonth
/// 목적: 한 달의 하루 카드와 서재 책으로 날짜별 칸 값을 만든다.
///       - 하루 카드는 `date`(한국 날짜)로 묶고, 표지는 서재 책의 `cover`를 쓴다
///       - 완독일은 서재 책 `completedAt`의 한국 날짜다
/// 인자: month — 그 달의 아무 날
///       entries — 하루 카드 문서(id → 필드)
///       books — 서재 책 문서(id → 필드)
/// 반환: 날짜(YYYY-MM-DD) → 칸 값. 기록이 없는 날은 없다
Map<String, CalendarDay> calendarMonth(DateTime month, Map<String, Map<String, dynamic>> entries,
    Map<String, Map<String, dynamic>> books) {
  String text(Object? v) => v is String ? v.trim() : '';
  final prefix = '${month.year}-${month.month.toString().padLeft(2, '0')}-';
  final rows = <String, List<CalendarEntry>>{};
  final sorted = entries.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  for (final e in sorted) {
    final date = text(e.value['date']);
    if (!date.startsWith(prefix) || e.value['status'] != 'ready') continue;
    final book = books[text(e.value['bookId'])] ?? const {};
    rows.putIfAbsent(date, () => []).add(CalendarEntry(id: e.key,
        bookTitle: text(e.value['bookTitle']).isNotEmpty ? text(e.value['bookTitle']) : text(book['title']),
        cover: text(book['cover']), oneLine: text(e.value['oneLine']), body: text(e.value['body']),
        bookId: text(e.value['bookId']), date: date, data: e.value,
        author: text(e.value['author']).isNotEmpty ? text(e.value['author']) : text(book['author'])));
  }
  final done = <String, List<String>>{};
  for (final b in books.values) {
    final at = b['completedAt'];
    if (at is! Timestamp) continue;
    final k = at.toDate().toUtc().add(const Duration(hours: 9));
    final date = '${k.year}-${k.month.toString().padLeft(2, '0')}-${k.day.toString().padLeft(2, '0')}';
    if (date.startsWith(prefix)) done.putIfAbsent(date, () => []).add(text(b['title']));
  }
  return {for (final date in {...rows.keys, ...done.keys})
    date: CalendarDay(entries: rows[date] ?? const [], completed: done[date] ?? const [])};
}

/// 작성: 2026-11-29 15:05 · 박건준
/// 수정: 2026-12-14 04:20 · 박건준
/// 클래스: CalendarPage
/// 목적: 달력 탭. 월 보기에 기록한 날의 책 표지(여러 권이면 "+N")와 완독일을
///       표시하고, 날짜를 누르면 그날 하루 카드 화면으로 간다. 그날 카드가
///       2장 이상이면 먼저 읽은 책 시트(`CalendarDaySheet`)를 연다(15d D12).
///       - 그 달 하루 카드(날짜 범위 쿼리)와 서재 책(표지·완독일)을 구독한다
///       - 로그인 전이거나 그 달 기록이 없으면 빈 상태 안내를 함께 보여 준다
///       피그마에 디자인이 없어 디자인 기초(`core/design`) 값으로 만든다.
/// 근거: 기획 — 최종기획서 4-4 "달력 탭", 10단계 결정 "달력 탭(피그마 없음)"
class CalendarPage extends StatefulWidget {
  /// 작성: 2026-11-29 15:05 · 박건준
  /// 수정: 2026-12-14 04:20 · 박건준
  /// 함수: CalendarPage
  /// 목적: 달력 탭 화면을 만든다.
  /// 인자: uid — 로그인 사용자 id. null이면 빈 상태만
  ///       entries — 하루 카드 저장소(테스트에서 바꿔 넣을 때만)
  ///       shelf — 서재 저장소(테스트에서 바꿔 넣을 때만)
  ///       today — 오늘(테스트에서 정할 때만)
  ///       storyCount — 책 id·날짜로 그날까지의 이야기 수를 센다(테스트에서
  ///       바꿔 넣을 때만. 기본은 `SessionRepository.storyCount`)
  ///       onAddBook — 시트의 [+ 책 추가하기](테스트에서 바꿔 넣을 때만. 기본은
  ///       책 검색·등록 화면 `ShelfSearchPage`)
  const CalendarPage({super.key, this.uid, this.entries, this.shelf, this.today, this.storyCount,
    this.onAddBook});
  final String? uid;
  final DailyEntryRepository? entries;
  final ShelfRepository? shelf;
  final DateTime? today;
  final Future<int> Function(String bookId, String date)? storyCount;
  final VoidCallback? onAddBook;

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: createState
  /// 목적: 보고 있는 달과 구독을 가진 `_CalendarPageState`를 만든다.
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

/// 작성: 2026-12-01 14:35 · 박건준
/// 클래스: _CalendarPageState
/// 목적: 보고 있는 달, 그 달 하루 카드 구독, 서재 구독을 관리한다.
class _CalendarPageState extends State<CalendarPage> {
  /// 오늘(한국 날짜 기준이 아니라 기기 날짜)
  late final DateTime _today = widget.today ?? DateTime.now();

  /// 보고 있는 달(1일)
  late DateTime _month = DateTime(_today.year, _today.month);

  /// 그 달 하루 카드 구독. 로그인 전이면 null
  Stream<QuerySnapshot<Map<String, dynamic>>>? _entries;

  /// 서재 책 구독(표지·완독일). 로그인 전이면 null
  Stream<QuerySnapshot<Map<String, dynamic>>>? _books;

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: initState
  /// 목적: 이번 달 구독을 시작한다.
  @override
  void initState() {
    super.initState();
    final uid = widget.uid;
    if (uid != null) _books = (widget.shelf ?? ShelfRepository()).books(uid).snapshots();
    _subscribeMonth();
  }

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: _subscribeMonth
  /// 목적: 보고 있는 달의 하루 카드 구독을 만든다.
  void _subscribeMonth() {
    final uid = widget.uid;
    _entries = uid == null ? null : (widget.entries ?? DailyEntryRepository()).forMonth(uid, _month).snapshots();
  }

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: _move
  /// 목적: 이전·다음 달로 옮긴다.
  /// 인자: delta — -1(이전 달) 또는 1(다음 달)
  void _move(int delta) => setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _subscribeMonth();
  });

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-14 04:20 · 박건준
  /// 함수: _open
  /// 목적: 기록이 있는 날을 누른다.
  ///       - 하루 카드가 1장 이하: 그날 화면(`CalendarDayPage`)을 바로 연다(D11)
  ///       - 2장 이상: 읽은 책 시트를 열고, 고른 책의 그날 화면을 연다(D12)
  /// 인자: date — 날짜(YYYY-MM-DD)
  ///       day — 그날 칸 값
  Future<void> _open(String date, CalendarDay day) async {
    final uid = widget.uid;
    if (uid == null) return;
    var shown = day;
    if (day.entries.length > 1) {
      // → 로직 이동: showCalendarDaySheet()
      final pick = await showCalendarDaySheet(context, uid: uid, date: date, day: day,
          storyCount: widget.storyCount);
      if (!mounted || pick == null) return;
      if (pick == calendarAddBook) {
        _addBook(uid);
        return;
      }
      shown = CalendarDay(entries: [pick], completed: day.completed);
    }
    // → 로직 이동: CalendarDayPage()
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CalendarDayPage(uid: uid, date: date,
        day: shown, storyCount: widget.storyCount)));
  }

  /// 작성: 2026-12-14 04:20 · 박건준
  /// 함수: _addBook
  /// 목적: 시트의 [+ 책 추가하기]로 홈과 같은 책 검색·등록 화면을 연다.
  /// 인자: uid — 사용자 id
  void _addBook(String uid) {
    final add = widget.onAddBook;
    if (add != null) return add();
    // → 로직 이동: ShelfSearchPage()
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ShelfSearchPage(uid: uid)));
  }

  /// 작성: 2026-11-29 15:05 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: build
  /// 목적: 제목, 달 이동, 월 보기를 그린다. 로그인 전이면 빈 달력과 안내를
  ///       그린다.
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: SafeArea(child: _entries == null || _books == null
        ? _body(const {})
        : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(stream: _books, builder: (context, books) =>
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(stream: _entries, builder: (context, entries) {
              if (books.hasError || entries.hasError) {
                return _body(const {}, error: '기록을 불러오지 못했어요. 잠시 뒤에 다시 열어 주세요.');
              }
              if (!books.hasData || !entries.hasData) {
                return const Center(child: CircularProgressIndicator(color: AppColors.primary));
              }
              return _body(calendarMonth(_month, {for (final d in entries.data!.docs) d.id: d.data()},
                  {for (final d in books.data!.docs) d.id: d.data()}));
            }))),
  );

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-15 16:11 · 박건준
  /// 함수: _body
  /// 목적: 제목·달 이동·월 보기와, 기록이 없으면 빈 상태 안내를 그린다.
  ///       제목 "독서 일지"는 가운데 작은 글씨다(캡처 13).
  /// 인자: days — 날짜별 칸 값
  ///       error — 읽기 오류 문구. 없으면 null
  Widget _body(Map<String, CalendarDay> days, {String? error}) => ListView(
    // 달력 칸은 좌우 10 안쪽 일곱 칸(피그마 배치값 표 "독서일지", 15g)
    padding: const EdgeInsets.fromLTRB(10, 16, 10, 24),
    children: [
      // 목록 안 머리말은 피그마보다 3 아래라 글자만 3 올린다(15k)
      const CalendarHeading(lift: 3),
      const SizedBox(height: 14),
      // 달 이동: 화살표 가운데 x 43·359(피그마 독서일지)
      Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: Row(children: [
        IconButton(key: const ValueKey('calendar-prev'), tooltip: '이전 달', onPressed: () => _move(-1),
            icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text('${_month.year}년 ${_month.month}월', textAlign: TextAlign.center,
            style: AppText.subtitle.copyWith(color: AppColors.black, fontWeight: FontWeight.w600))),
        IconButton(key: const ValueKey('calendar-next'), tooltip: '다음 달', onPressed: () => _move(1),
            icon: const Icon(Icons.chevron_right)),
      ])),
      // 달 제목과 요일 글 기준선 차이 48(피그마 글자값 표 "독서일지", 15h)
      const SizedBox(height: 14),
      CalendarMonthView(month: _month, today: _today, days: days, onDay: _open),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
          child: Text(error, style: AppText.small.copyWith(color: AppColors.dangerText))),
      if (days.isEmpty && error == null) ...[
        const SizedBox(height: 24),
        Image.asset('assets/images/frog_reading.png', width: 110, height: 110, fit: BoxFit.contain,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const Icon(Icons.pets_outlined, size: 64, color: AppColors.sage)),
        const SizedBox(height: 14),
        Text('아직 쌓인 기록이 없어요', textAlign: TextAlign.center,
            style: AppText.subtitle.copyWith(color: AppColors.ink)),
        const SizedBox(height: 8),
        Text('오늘 읽은 책을 개굴이와 이야기하면 여기에 기록이 쌓여.', textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: AppColors.muted)),
      ],
    ],
  );
}

/// 작성: 2026-12-09 11:54 · 박건준
/// 수정: 2026-12-15 16:11 · 박건준
/// 클래스: CalendarHeading
/// 목적: 독서일지 탭과 날짜 화면의 머리말 "독서 일지"(가운데, 15 medium 주색.
///       피그마 글자값 표 "독서일지", 15g). 글자는 피그마 높이(y 71.0)로
///       올린다(`AppBarTitle`, 15k).
/// 근거: 기획 — 피그마 수정안 캡처 13 "상단 '독서 일지' 글씨 위치와 디자인"
class CalendarHeading extends StatelessWidget {
  /// 작성: 2026-12-09 11:54 · 박건준
  /// 수정: 2026-12-15 16:11 · 박건준
  /// 함수: CalendarHeading
  /// 목적: 머리말을 만든다.
  /// 인자: lift — 올릴 거리. 앱 바가 아닌 탭 첫 화면 목록에서 준다(3).
  ///       null이면 앱 바 높이(56)로 계산한다
  const CalendarHeading({super.key, this.lift});

  final double? lift;

  /// 작성: 2026-12-09 11:54 · 박건준
  /// 수정: 2026-12-15 16:11 · 박건준
  /// 함수: build
  /// 목적: 가운데 제목 글을 그린다.
  @override
  Widget build(BuildContext context) => Center(child: Semantics(header: true,
      child: AppBarTitle('독서 일지', lift: lift)));
}

/// 작성: 2026-12-01 14:35 · 박건준
/// 클래스: CalendarMonthView
/// 목적: 월 보기(일요일 시작). 날마다 날짜 숫자, 기록한 날의 첫 표지와
///       "+N"(두 권 이상), 완독 표시, 오늘 표시를 그린다. 기록이나 완독이 있는
///       날만 누를 수 있다.
class CalendarMonthView extends StatelessWidget {
  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: CalendarMonthView
  /// 목적: 월 보기를 만든다.
  /// 인자: month — 보여 줄 달
  ///       today — 오늘
  ///       days — 날짜별 칸 값(`calendarMonth`)
  ///       onDay — 기록이 있는 날을 누르면 날짜와 칸 값으로 부른다
  const CalendarMonthView({super.key, required this.month, required this.today, required this.days, required this.onDay});
  final DateTime month, today;
  final Map<String, CalendarDay> days;
  final void Function(String date, CalendarDay day) onDay;

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-15 08:39 · 박건준
  /// 함수: build
  /// 목적: 요일 줄과 날짜 칸(주 단위 줄)을 그린다.
  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday % 7; // 일요일이 0
    final cells = [for (var i = 0; i < lead; i++) null, for (var d = 1; d <= count; d++) d];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    const weekdays = ['일', '월', '화', '수', '목', '금', '토'];
    return Column(children: [
      // 요일 줄
      Row(children: [for (final w in weekdays) Expanded(child: Center(child: Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Text(w, style: AppText.caption.copyWith(color: AppColors.tabText)))))]),
      for (var row = 0; row < cells.length ~/ 7; row++)
        Row(children: [for (var col = 0; col < 7; col++) Expanded(child: _cell(cells[row * 7 + col]))]),
    ]);
  }

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-15 01:50 · 박건준
  /// 함수: _cell
  /// 목적: 날짜 칸 하나를 그린다. 칸 높이 78, 표지 30×45 r1·그림자
  ///       1·2·4·20%(피그마 배치값 표 "독서일지", 15g).
  /// 인자: day — 날짜 숫자. 달 밖 칸이면 null
  Widget _cell(int? day) {
    if (day == null) return const SizedBox(height: 78);
    final date = '${month.year}-${month.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    final value = days[date];
    final isToday = today.year == month.year && today.month == month.month && today.day == day;
    final entries = value?.entries ?? const <CalendarEntry>[];
    final completed = value?.completed.isNotEmpty ?? false;
    final label = [
      '${month.month}월 $day일', if (isToday) '오늘',
      if (entries.isNotEmpty) '이야기 ${entries.length}개', if (completed) '다 읽은 날',
    ].join(', ');
    return Semantics(label: label, button: value != null, excludeSemantics: true, child: InkWell(
      key: ValueKey('calendar-day-$date'),
      onTap: value == null ? null : () => onDay(date, value),
      borderRadius: AppShapes.radiusSmall,
      child: SizedBox(height: 78, child: Column(children: [
        const SizedBox(height: 2),
        // 날짜 숫자(오늘은 초록 동그라미)
        Container(width: 24, height: 24, alignment: Alignment.center,
            decoration: isToday ? const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle) : null,
            child: Text('$day', style: AppText.caption.copyWith(
                color: isToday ? Colors.white : AppColors.black, fontWeight: isToday ? FontWeight.w700 : null))),
        // 첫 표지와 "+N", 완독 표시
        // TODO(박건준, 2026-12-01): 달력 디자인·에셋 교체(완독 깃발·칸 모양, 피그마가 나오면)
        Expanded(child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          if (entries.isNotEmpty) BookCover(key: ValueKey('calendar-cover-$date'), title: entries.first.bookTitle,
              url: entries.first.cover, width: 30, radius: 1, shadow: _dayCoverShadow),
          if (entries.length > 1) Positioned(right: 2, top: 0, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(color: AppColors.primary, borderRadius: AppShapes.radiusPill),
              child: Text('+${entries.length - 1}', style: const TextStyle(fontSize: 9, color: Colors.white)))),
          if (completed) Positioned(bottom: 0, left: 4, child: Container(
              key: ValueKey('calendar-done-$date'), width: 16, height: 16, alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppColors.sage, shape: BoxShape.circle),
              child: const Icon(Icons.flag, size: 10, color: Colors.white))),
        ])),
      ])),
    ));
  }
}

/// 작성: 2026-12-15 01:50 · 박건준
/// 변수: _dayCoverShadow, _sheetLine
/// 목적: 독서일지 도형 값(피그마 배치값 표 "독서일지"·"독서일지-1", 15g).
///       - _dayCoverShadow: 달력 칸 표지 그림자 1·2·4·20%
///       - _sheetLine: 읽은 책 시트 줄 사이 선 `#E2E2E2`
// 칸 표지
const _dayCoverShadow = [BoxShadow(color: Color(0x33000000), offset: Offset(1, 2), blurRadius: 4)];
const _sheetLine = Color(0xFFE2E2E2); // 시트 줄 선

/// 작성: 2026-12-14 04:20 · 박건준
/// 변수: calendarAddBook
/// 목적: 읽은 책 시트에서 [+ 책 추가하기]를 눌렀다는 표시 값.
const calendarAddBook = CalendarEntry(id: '', bookTitle: '');

/// 작성: 2026-12-14 04:20 · 박건준
/// 함수: calendarDayLabel
/// 목적: 시트 제목의 날짜("12월 2일 (수)")를 만든다.
/// 인자: date — 날짜(YYYY-MM-DD)
String calendarDayLabel(String date) {
  final day = DateTime.tryParse(date);
  if (day == null) return date;
  return '${day.month}월 ${day.day}일 (${'월화수목금토일'[day.weekday - 1]})';
}

/// 작성: 2026-12-14 04:20 · 박건준
/// 함수: countCalendarStories
/// 목적: 그 책 그날까지의 이야기 수를 읽는다. 책 id가 없거나 실패하면 0.
/// 인자: uid — 사용자 id
///       entry — 하루 카드
///       storyCount — 바꿔 넣은 셈(테스트). 없으면 `SessionRepository.storyCount`
Future<int> countCalendarStories(String uid, CalendarEntry entry,
    Future<int> Function(String bookId, String date)? storyCount) async {
  if (entry.bookId.isEmpty) return 0;
  try {
    // → 로직 이동: SessionRepository.storyCount()
    return storyCount != null
        ? await storyCount(entry.bookId, entry.date)
        : await SessionRepository().storyCount(uid, entry.bookId, upTo: entry.date);
  } catch (_) {
    return 0;
  }
}

/// 작성: 2026-12-14 04:20 · 박건준
/// 수정: 2026-12-15 08:40 · 박건준
/// 함수: showCalendarDaySheet
/// 목적: 여러 권 읽은 날의 시트를 아래에서 올린다. 높이는 내용만큼, 최대
///       화면의 80%다.
/// 인자: context — 시트를 띄울 위치
///       uid — 사용자 id
///       date — 날짜(YYYY-MM-DD)
///       day — 그날 칸 값
///       storyCount — 이야기 수 셈(테스트에서 바꿔 넣을 때만)
/// 반환: 고른 하루 카드, [+ 책 추가하기]면 `calendarAddBook`, 닫으면 null
/// 근거: 기획 — 피그마 "독서일지" 프레임(캡처 22), 댓글 #33, 15d D12
Future<CalendarEntry?> showCalendarDaySheet(BuildContext context, {required String uid,
    required String date, required CalendarDay day,
    Future<int> Function(String bookId, String date)? storyCount}) => showModalBottomSheet<CalendarEntry>(
  // 손잡이는 시트가 직접 그린다(기본 손잡이 칸 48이 제목을 너무 내린다)
  context: context, isScrollControlled: true, useSafeArea: true,
  backgroundColor: AppColors.background,
  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
  builder: (_) => CalendarDaySheet(uid: uid, date: date, day: day, storyCount: storyCount));

/// 작성: 2026-12-14 04:20 · 박건준
/// 클래스: CalendarDaySheet
/// 목적: 여러 권 읽은 날의 시트 내용.
///       - 제목 "12월 2일 (수) · 읽은 책 N권"(권 수 = 그날 카드 수)
///       - 줄마다 표지·제목·저자·칩 "이야기 N"·그날 한 줄·›, 줄 사이 옅은 선
///       - 줄을 누르면 그 카드를, 맨 아래 [+ 책 추가하기]는 `calendarAddBook`을
///         돌려주며 닫는다
///       줄이 많으면 시트 안에서 스크롤하고, 버튼은 늘 아래에 둔다.
class CalendarDaySheet extends StatefulWidget {
  /// 작성: 2026-12-14 04:20 · 박건준
  /// 함수: CalendarDaySheet
  /// 목적: 시트 내용을 만든다.
  /// 인자: uid — 사용자 id
  ///       date — 날짜(YYYY-MM-DD)
  ///       day — 그날 칸 값
  ///       storyCount — 이야기 수 셈(테스트에서 바꿔 넣을 때만)
  const CalendarDaySheet({super.key, required this.uid, required this.date, required this.day, this.storyCount});
  final String uid, date;
  final CalendarDay day;
  final Future<int> Function(String bookId, String date)? storyCount;

  /// 작성: 2026-12-14 04:20 · 박건준
  /// 함수: createState
  /// 목적: 줄별 이야기 수 읽기를 가진 `_CalendarDaySheetState`를 만든다.
  @override
  State<CalendarDaySheet> createState() => _CalendarDaySheetState();
}

/// 작성: 2026-12-14 04:20 · 박건준
/// 클래스: _CalendarDaySheetState
/// 목적: 줄별 이야기 수를 한 번만 읽어 둔다.
class _CalendarDaySheetState extends State<CalendarDaySheet> {
  /// 하루 카드 id → 그날까지의 이야기 수
  late final _counts = {for (final e in widget.day.entries)
    e.id: countCalendarStories(widget.uid, e, widget.storyCount)};

  /// 작성: 2026-12-14 04:20 · 박건준
  /// 수정: 2026-12-15 08:40 · 박건준
  /// 함수: build
  /// 목적: 제목, 줄 목록(스크롤), [+ 책 추가하기]를 그린다.
  @override
  Widget build(BuildContext context) {
    final entries = widget.day.entries;
    // 선 좌우 18, 제목 26·표지 23·버튼 27(피그마 배치값 표 "독서일지-1", 15g)
    // 버튼 아래 끝은 탭 위 13(피그마 버튼 y 705~761, 탭 y 773)
    return Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 12), child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 손잡이 70×4 r2 `#AFAFAF`, 아래 제목까지 피그마 "독서일지-1" 간격(15h)
        Center(child: Container(key: const ValueKey('calendar-sheet-handle'), width: 70, height: 4,
            decoration: BoxDecoration(color: AppColors.sheetHandle, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 18),
        Padding(padding: const EdgeInsets.only(left: 8), child: Text(
            '${calendarDayLabel(widget.date)} · 읽은 책 ${entries.length}권', key: const ValueKey('calendar-sheet-title'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: AppColors.black))),
        const SizedBox(height: 10),
        Flexible(child: ListView.separated(
          key: const ValueKey('calendar-sheet-list'),
          shrinkWrap: true,
          itemCount: entries.length,
          separatorBuilder: (_, _) => const Divider(height: 1, thickness: 1, color: _sheetLine),
          itemBuilder: (context, i) => _row(entries[i]),
        )),
        const SizedBox(height: 17),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: FilledButton(
            key: const ValueKey('calendar-sheet-add'), style: AppShapes.softButton(),
            onPressed: () => Navigator.pop(context, calendarAddBook), child: const Text('+ 책 추가하기'))),
      ]));
  }

  /// 작성: 2026-12-14 04:20 · 박건준
  /// 수정: 2026-12-15 08:40 · 박건준
  /// 함수: _row
  /// 목적: 책 한 줄: 표지(60×90 r5, 그림자 0·3·5·20%), 제목(굵게)·저자
  ///       (회색)·칩 "이야기 N"(71×19)·그날 한 줄(한 줄 말줄임), 오른쪽 ›.
  /// 인자: entry — 하루 카드
  Widget _row(CalendarEntry entry) => InkWell(
    key: ValueKey('calendar-sheet-row-${entry.id}'),
    onTap: () => Navigator.pop(context, entry),
    child: Padding(padding: const EdgeInsets.fromLTRB(5, 12.5, 0, 13.5), child: Row(
      crossAxisAlignment: CrossAxisAlignment.center, children: [
        BookCover(title: entry.bookTitle, url: entry.cover, width: 60, radius: 5, shadow: AppShapes.liftShadow),
        const SizedBox(width: 18),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // ›는 제목 줄 높이에 맞춘다(15h)
          Row(children: [
            Expanded(child: Text(entry.bookTitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.black))),
            const Padding(padding: EdgeInsets.only(left: 6),
                child: Icon(Icons.chevron_right, size: 22, color: AppColors.black)),
          ]),
          if (entry.author.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(entry.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.grayLight)),
          ],
          FutureBuilder<int>(future: _counts[entry.id], builder: (context, stories) => (stories.data ?? 0) < 1
              ? const SizedBox(height: 6)
              : Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                  // 칩 아이콘은 선 아이콘(15h)
                  child: StoryChip('이야기 ${stories.data}', icon: Icons.book_outlined, minWidth: 71, height: 19,
                    style: const TextStyle(
                    fontSize: 8, fontWeight: FontWeight.w500, color: AppColors.black)))),
          Text(entry.oneLine, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w500, color: AppColors.black)),
        ])),
      ])),
  );
}

/// 작성: 2026-12-01 14:35 · 박건준
/// 수정: 2026-12-09 11:54 · 박건준
/// 클래스: CalendarDayPage
/// 목적: 달력에서 고른 날. 머리말 "독서 일지" 아래 "○월 ○일의 이야기"를 두고,
///       그날 다 읽은 책이 있으면 알린 뒤 그날 하루 카드를 바로 보여 준다(12f,
///       "눌러서 나의 이야기 보기" 단계 없음).
///       - 카드마다 책 머리말(표지·"N번째 이야기"·제목·저자)과 카드
///       - 달력은 15d부터 한 장만 넘긴다(여러 권인 날은 시트에서 고른 책).
///         여러 장을 받으면 좌우로 넘기고 페이지 점을 둔다
///       - 카드를 누르면 고치거나 저장하는 나의 이야기 화면(`DailyCardPage`)
/// 근거: 기획 — 피그마 수정안 캡처 13 "처음부터 이야기카드를 보여주기"
class CalendarDayPage extends StatefulWidget {
  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-09 11:54 · 박건준
  /// 함수: CalendarDayPage
  /// 목적: 그날 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       date — 날짜(YYYY-MM-DD)
  ///       day — 그날 칸 값
  ///       storyCount — 책 id·날짜로 그날까지의 이야기 수를 센다(테스트에서
  ///       바꿔 넣을 때만)
  const CalendarDayPage({super.key, required this.uid, required this.date, required this.day, this.storyCount});
  final String uid, date;
  final CalendarDay day;
  final Future<int> Function(String bookId, String date)? storyCount;

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: createState
  /// 목적: 보고 있는 카드 순번을 가진 `_CalendarDayPageState`를 만든다.
  @override
  State<CalendarDayPage> createState() => _CalendarDayPageState();
}

/// 작성: 2026-12-01 14:35 · 박건준
/// 수정: 2026-12-09 11:54 · 박건준
/// 클래스: _CalendarDayPageState
/// 목적: 보고 있는 카드 순번과 카드별 "N번째 이야기" 읽기를 관리한다.
class _CalendarDayPageState extends State<CalendarDayPage> {
  /// 보고 있는 카드 순번(0부터)
  int _page = 0;

  /// 하루 카드 id → 그날까지의 이야기 수(한 번만 읽는다)
  final _orders = <String, Future<int>>{};

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: _title
  /// 목적: 날짜 제목("12월 1일의 이야기")을 만든다.
  String get _title {
    final p = widget.date.split('-');
    return p.length == 3 ? '${int.tryParse(p[1]) ?? p[1]}월 ${int.tryParse(p[2]) ?? p[2]}일의 이야기' : '이날의 이야기';
  }

  /// 작성: 2026-12-09 11:54 · 박건준
  /// 수정: 2026-12-14 04:20 · 박건준
  /// 함수: _order
  /// 목적: 카드의 "N번째"를 셀 그 책 그날까지의 이야기 수를 읽는다. 실패하면
  ///       0(칩을 그리지 않는다)
  /// 인자: entry — 하루 카드
  Future<int> _order(CalendarEntry entry) =>
      _orders[entry.id] ??= countCalendarStories(widget.uid, entry, widget.storyCount);

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-15 00:25 · 박건준
  /// 함수: build
  /// 목적: 머리말, 날짜 제목, 완독 알림, 하루 카드 넘겨 보기, 페이지 점을
  ///       그린다.
  @override
  Widget build(BuildContext context) {
    final entries = widget.day.entries;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
          centerTitle: true, leading: appBackButton(context), title: const CalendarHeading()),
      body: SafeArea(top: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: Text(_title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
              color: AppColors.black))),
        for (final title in widget.day.completed) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(children: [
            const Icon(Icons.flag, size: 16, color: AppColors.sage),
            const SizedBox(width: 6),
            Expanded(child: Text('이날 「$title」을 다 읽었어요', style: AppText.small.copyWith(color: AppColors.primary))),
          ])),
        if (entries.isEmpty)
          Expanded(child: Center(child: Text('이날 남긴 이야기는 없어요', style: AppText.body.copyWith(color: AppColors.muted))))
        else ...[
          Expanded(child: PageView.builder(
            key: const ValueKey('calendar-day-pages'),
            itemCount: entries.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => _card(entries[i]),
          )),
          if (entries.length > 1) Padding(padding: const EdgeInsets.only(top: 6, bottom: 14), child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (var i = 0; i < entries.length; i++) Container(
              key: ValueKey('calendar-dot-$i'), width: 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(shape: BoxShape.circle, color: i == _page ? AppColors.primary : AppColors.line))],
          )),
        ],
      ])),
    );
  }

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 수정: 2026-12-15 01:46 · 박건준
  /// 함수: _card
  /// 목적: 하루 카드 한 장: 책 머리말(칩 "N번째 이야기")과 읽기 전용 카드.
  ///       카드를 누르면 나의 이야기 화면을 연다.
  /// 인자: entry — 하루 카드
  Widget _card(CalendarEntry entry) {
    final data = entry.data;
    final comment = data['comment'] is String ? (data['comment'] as String).trim() : '';
    final frog = data['frogIndex'] is int ? data['frogIndex'] as int : legacyStoryFrogIndex(entry.id);
    final details = StoryDetails(summary: entry.oneLine,
        comment: comment.isEmpty ? legacyStoryComment(entry.id) : comment,
        frogIndex: frog.clamp(0, storyFrogAssets.length - 1));
    return SingleChildScrollView(
      key: ValueKey('calendar-card-${entry.id}'),
      padding: const EdgeInsets.fromLTRB(13.5, 4, 13.5, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // 표지 107, 카드 종이 353(피그마 배치값 표 "독서일지 - 이야기카드 보기", 15g)
        FutureBuilder<int>(future: _order(entry), builder: (context, order) => Padding(
          padding: const EdgeInsets.only(left: 19.5), child: StoryBookHeader(
          title: entry.bookTitle, author: entry.author, coverUrl: entry.cover, coverWidth: 107, chipOnTop: true,
          chip: (order.data ?? 0) < 1 ? '' : '${storyOrdinal(order.data!)} 이야기'))),
        const SizedBox(height: 18),
        GestureDetector(
          // → 로직 이동: DailyCardPage()
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
              DailyCardPage(uid: widget.uid, entryId: entry.id, coverUrl: entry.cover))),
          child: StoryCard(bookTitle: entry.bookTitle, author: entry.author, body: entry.body,
              storyId: entry.id, coverUrl: entry.cover, details: details, showBook: false,
              style: StoryCardStyle.read(data['style']), highlights: StoryHighlight.read(data['highlights'], entry.body)),
        ),
      ]),
    );
  }
}
