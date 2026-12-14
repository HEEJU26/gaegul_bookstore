import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../app/app_navigation.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
import '../../core/design/app_shapes.dart';
import '../conversation/reading_pages.dart';
import 'book_card_page.dart';
import 'book_card_repository.dart';
import 'daily_entry_repository.dart';
import '../../core/widgets/app_back_button.dart';

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: CompletionStats
/// 목적: 완독 화면 수치. 하루 카드(다 만든 것)로 센다.
///       - days: 함께한 날(하루 카드 날짜 수)
///       - stories: 나의 이야기 수(하루 카드 수)
///       - first·last: 첫·마지막 하루 카드의 한 줄과 날짜(처음의 나·지금의 나)
/// 근거: 기획 — 09단계 결정 "완독 화면: 함께한 날·나의 이야기 수·처음의 나와
///       지금의 나(첫·마지막 하루 카드의 한 줄)"
class CompletionStats {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: CompletionStats
  /// 목적: 수치를 만든다.
  /// 인자: days·stories — 함께한 날·이야기 수
  ///       first·last — 첫·마지막 한 줄(없으면 null)
  const CompletionStats({required this.days, required this.stories, this.first, this.last});
  final int days, stories;
  final CompletionLine? first, last;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: fromEntries
  /// 목적: 하루 카드 문서 목록에서 수치를 센다(ready만, 날짜순).
  /// 인자: entries — 하루 카드 문서 필드
  factory CompletionStats.fromEntries(Iterable<Map<String, dynamic>> entries) {
    final ready = entries.where((e) => e['status'] == 'ready' && (e['oneLine'] as String? ?? '').trim().isNotEmpty).toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    CompletionLine? pick(Map<String, dynamic>? e) =>
        e == null ? null : CompletionLine((e['oneLine'] as String).trim(), '${e['date'] ?? ''}');
    return CompletionStats(days: ready.map((e) => e['date']).toSet().length, stories: ready.length,
        first: pick(ready.firstOrNull), last: ready.length > 1 ? pick(ready.last) : null);
  }
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: CompletionLine
/// 목적: 완독 화면의 하루 카드 한 줄과 그 날짜(처음의 나·지금의 나).
class CompletionLine {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: CompletionLine
  /// 목적: 값을 만든다.
  /// 인자: line — 오늘의 한 줄
  ///       date — 날짜(YYYY-MM-DD)
  const CompletionLine(this.line, this.date);
  final String line, date;
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: CompletionPage
/// 목적: 완독 화면. "○○를 다 읽었어!", 함께한 날·나의 이야기 수, 처음의 나와
///       지금의 나, "다 읽은 이야기 나누기"(마무리 대화)와 "다음에 이야기
///       나누기"를 보여 준다. 다 읽은 이야기가 이미 있으면 "다 읽은 이야기
///       보기"도 둔다. 하루 카드가 하나도 없으면 바로 마무리 대화로 간다.
/// 근거: 기획 — 09단계 결정 "완독 흐름(피그마)", 피그마 05b(완독)
class CompletionPage extends StatefulWidget {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: CompletionPage
  /// 목적: 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  ///       book — 서재 책 문서 필드(제목·표지·ISBN)
  const CompletionPage({super.key, required this.uid, required this.bookId, required this.book});
  final String uid, bookId;
  final Map<String, dynamic> book;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: createState
  /// 목적: `_CompletionPageState`를 만든다.
  @override
  State<CompletionPage> createState() => _CompletionPageState();
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: _CompletionPageState
/// 목적: 하루 카드 구독과 마무리 대화 시작 상태를 관리한다.
class _CompletionPageState extends State<CompletionPage> {
  /// 이 책의 하루 카드 구독
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _entries =
      DailyEntryRepository().forBook(widget.uid, widget.bookId).snapshots();

  /// 이 책의 책 카드 구독
  late final String _bookKey = bookKeyOf(widget.bookId, widget.book['bookId']);
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _card =
      BookCardRepository().card(widget.uid, _bookKey).snapshots();

  /// 마무리 대화를 여는 중이면 true
  bool _starting = false;

  /// 하루 카드가 없어 바로 마무리 대화로 갔으면 true
  bool _autoStarted = false;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _title
  /// 목적: 책 제목.
  String get _title => (widget.book['title'] as String? ?? '').trim();

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _startCompletion
  /// 목적: 마무리 대화(`mode: completion`) 세션을 열고 대화 화면으로 간다.
  /// 인자: replace — 이 화면을 대화 화면으로 바꾸면 true(하루 카드가 없을 때)
  Future<void> _startCompletion({bool replace = false}) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('signed out');
      final sessionId = ReadingApi.id(widget.uid);
      // → 로직 이동: ReadingApi.start()
      await ReadingApi.start(sessionId: sessionId, bookId: widget.bookId, mode: 'completion');
      if (!mounted) return;
      final route = MaterialPageRoute<void>(builder: (_) => ConversationWorkspace(uid: widget.uid, sessionId: sessionId,
          bookId: widget.bookId, initialCoverUrl: widget.book['cover'] as String? ?? ''));
      // → 로직 이동: ConversationWorkspace()
      replace ? await Navigator.pushReplacement(context, route) : await Navigator.push(context, route);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ReadingApi.error(e))));
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-15 04:04 · 박건준
  /// 함수: build
  /// 목적: 개굴이 그림, 완독 문구, 수치, 처음의 나·지금의 나, 버튼을 그린다.
  ///       피그마에 탭이 없는 화면이라 하단 탭을 숨긴다(15h, D20).
  @override
  Widget build(BuildContext context) => StoryPageMode(active: true, child: Scaffold(backgroundColor: AppColors.background,
    appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent, centerTitle: true,
        leading: appBackButton(context), title: const Text('책 읽기', style: AppText.appBarTitle)),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(stream: _entries, builder: (context, snap) {
      if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
      final stats = CompletionStats.fromEntries(snap.data!.docs.map((d) => d.data()));
      if (stats.stories == 0 && !_autoStarted) {
        _autoStarted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _startCompletion(replace: true); });
      }
      return ListView(padding: const EdgeInsets.fromLTRB(22, 8, 22, 28), children: [
        Center(child: Image.asset('assets/images/frog_reading.png', width: 150, height: 150, fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.auto_stories, size: 90, color: AppColors.sage))),
        const SizedBox(height: 12),
        Text('$_title${_title.isEmpty ? '' : '를'} 다 읽었어요!', key: const ValueKey('completion-title'), textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: AppColors.ink)),
        const SizedBox(height: 6),
        const Text('책장에 끝까지 함께한 생각을 모아 볼게요', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 18),
        // 함께한 날 · 나의 이야기
        Container(padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(color: Colors.white,
            borderRadius: AppShapes.radiusCard, border: Border.all(color: AppColors.line)),
          child: Row(children: [
            Expanded(child: _stat('${stats.days}', '함께한 날', 'completion-days')),
            Container(width: 1, height: 36, color: AppColors.line),
            Expanded(child: _stat('${stats.stories}', '나의 이야기', 'completion-stories')),
          ])),
        if (stats.first != null) ...[
          const SizedBox(height: 22),
          const Text('처음의 나와 지금의 나', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _self('처음의 나', stats.first!, const Color(0xFFF2F2EC))),
            const SizedBox(width: 8),
            Expanded(child: stats.last == null ? const SizedBox() : _self('지금의 나', stats.last!, const Color(0xFFF9F2D0))),
          ]),
        ],
        const SizedBox(height: 26),
        SizedBox(height: 53, child: FilledButton(key: const ValueKey('completion-talk'),
            onPressed: _starting ? null : _startCompletion,
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary, shape: const StadiumBorder()),
            child: Text(_starting ? '준비하고 있어요…' : '다 읽은 이야기 나누기', style: const TextStyle(fontSize: 15)))),
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(stream: _card, builder: (context, card) =>
          card.data?.data()?['status'] == 'ready' ? TextButton(key: const ValueKey('completion-open-card'),
            // → 로직 이동: BookCardPage()
            onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BookCardPage(uid: widget.uid,
                bookKey: _bookKey, bookId: widget.bookId, coverUrl: widget.book['cover'] as String? ?? ''))),
            child: const Text('다 읽은 이야기 보기')) : const SizedBox()),
        TextButton(onPressed: () => Navigator.pop(context),
            child: const Text('다음에 이야기 나누기', style: TextStyle(color: AppColors.muted, decoration: TextDecoration.underline))),
      ]);
    })));

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _stat
  /// 목적: 수치 한 칸(숫자·이름)을 그린다.
  /// 인자: value — 숫자
  ///       label — 이름
  ///       key — 테스트 열쇠
  Widget _stat(String value, String label, String key) => Column(children: [
    Text(value, key: ValueKey(key), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink)),
    const SizedBox(height: 2),
    Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
  ]);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: _self
  /// 목적: 처음의 나·지금의 나 상자(날짜·한 줄)를 그린다.
  /// 인자: label — 상자 이름
  ///       value — 한 줄과 날짜
  ///       color — 배경색
  Widget _self(String label, CompletionLine value, Color color) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('$label · ${value.date}', style: const TextStyle(fontSize: 10, color: AppColors.primary)),
      const SizedBox(height: 5),
      Text('“${value.line}”', style: const TextStyle(fontSize: 12, height: 1.5, color: AppColors.ink)),
    ]));
}
