import 'dart:async';
import '../recommendation/book_recommendation_page.dart';
import '../archive/archive_dashboard.dart';
import '../archive/archive_records.dart';
import 'home_dashboard.dart';
import 'home_recommendation_cards.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/widgets/book_cover.dart';
import '../conversation/reading_pages.dart';
import '../library/shelf_repository.dart';
import 'first_book_home.dart';
import 'story_start_sheet.dart';
import '../conversation/tone_picker_sheet.dart';
import '../recipe/recipe_page.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
import '../../core/design/app_shapes.dart';
import '../story/book_card_page.dart';
import '../story/book_card_repository.dart';
import '../story/completion_page.dart';
import '../story/daily_card_page.dart';
import '../story/daily_entry_repository.dart';
import '../../core/data/book_notes_repository.dart';
import '../../core/data/session_repository.dart';
import '../../core/widgets/app_back_button.dart';

/// 작성: 기존 개발팀
/// 클래스: HubDoc
/// 목적: Firestore 문서 한 건의 짧은 이름.
typedef HubDoc = QueryDocumentSnapshot<Map<String, dynamic>>;

/// 작성: 기존 개발팀
/// 함수: _s
/// 목적: 문서 필드가 문자열이면 돌려준다.
/// 인자: d — 문서 필드
///       k — 필드 이름
/// 반환: 문자열이 아니면 빈 문자열
String _s(Map<String, dynamic> d, String k) => d[k] is String ? d[k] as String : '';

/// 작성: 기존 개발팀
/// 함수: _frog
/// 목적: 책 읽는 개굴이 그림.
/// 인자: size — 그림 크기(논리 픽셀)
Widget _frog(double size) => Image.asset('assets/images/frog_reading.png', width: size, height: size, fit: BoxFit.contain);

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 함수: _card
/// 목적: 둥근 테두리 카드 틀.
/// 인자: child — 카드 안 내용
///       color — 바탕색
Widget _card(Widget child, {Color color = AppColors.surface}) => Container(
    width: double.infinity, padding: const EdgeInsets.all(18), margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(color: color, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(22)), child: child);

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 함수: _label
/// 목적: 영역 제목 글을 그린다.
/// 인자: s — 제목
Widget _label(String s) => Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(s,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)));

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 함수: _button
/// 목적: 가로로 꽉 찬 큰 버튼을 그린다.
/// 인자: label — 버튼 글
///       action — 누르면 할 일. null이면 막힌다
///       light — 밝은 버튼이면 true
Widget _button(String label, VoidCallback? action, {bool light = false}) => SizedBox(width: double.infinity,
    child: FilledButton(onPressed: action, style: FilledButton.styleFrom(
        backgroundColor: light ? const Color(0xFFFAF7E5) : AppColors.primary, foregroundColor: light ? AppColors.primary : Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16)), child: Text(label, textAlign: TextAlign.center)));

/// 작성: 기존 개발팀
/// 함수: _notice
/// 목적: 오류를 화면 아래 짧은 안내로 띄운다.
/// 인자: c — 안내를 띄울 위치
///       e — 오류
void _notice(BuildContext c, Object e) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(ReadingApi.error(e))));

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:44 · 박건준
/// 함수: _conversation
/// 목적: 개굴이 대화 화면을 연다.
/// 인자: c — 화면 이동에 쓸 위치
///       uid — 사용자 id
///       sessionId — 대화 세션 id
///       cover — 표지 주소
///       bookId — 서재 책 문서 id. 모르면 null
void _conversation(BuildContext c, String uid, String sessionId, String cover, {String? bookId}) => Navigator.push(c,
    // → 로직 이동: ConversationWorkspace()
    MaterialPageRoute<void>(builder: (_) => ConversationWorkspace(uid: uid, sessionId: sessionId, initialCoverUrl: cover, bookId: bookId)));

/// 작성: 기존 개발팀
/// 수정: 2026-12-08 23:58 · 박건준
/// 클래스: ReadingHub
/// 목적: 홈 탭과 기록 보관소 탭 화면. 같은 서재·이야기 구독으로 홈의 지금
///       읽는 책·내 책장과 보관소의 개수·책장을 함께 그린다.
///       - 홈: `HomeDashboard`(로고·인사말, 지금 읽는 책과 이야기 수, 내 책장
///         표지 3권, 도서 추천 버튼과 시트)
///       - 서재가 비면 첫 책 안내(`FirstBookHome`)
///       - 보관소: `ArchiveDashboard`
class ReadingHub extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:50 · 박건준
  /// 함수: ReadingHub
  /// 목적: 홈·보관소 화면을 만든다.
  /// 인자: uid — 로그인 사용자 id. null이면 로그인 안내
  ///       archive — 기록 보관소 탭이면 true
  ///       onLogin — 로그인이 필요할 때 부른다
  ///       onRegister — 책 등록 화면을 연다
  ///       onBook — 서재 책을 누르면 그 문서 id로 부른다
  ///       onArchive — 기록 보관소 탭으로 바꾼다
  ///       onFirstRegister — 첫 책 등록 화면을 연다. null이면 `onRegister`
  ///       initialArchiveStories — 보관소를 이야기 탭으로 열면 true
  ///       archiveFocusBookId — 이야기 탭에서 맨 위에 두고 강조할 책 id
  const ReadingHub({super.key, required this.uid, required this.archive,
    required this.onLogin, required this.onRegister, required this.onBook,
    required this.onArchive, this.onFirstRegister, this.initialArchiveStories = false,
    this.archiveFocusBookId});
  final String? uid, archiveFocusBookId;
  final bool archive, initialArchiveStories;
  final VoidCallback onLogin, onRegister, onArchive;
  final VoidCallback? onFirstRegister;
  final ValueChanged<String> onBook;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 서재·이야기 구독을 가진 `_ReadingHubState`를 만든다.
  @override State<ReadingHub> createState() => _ReadingHubState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 클래스: _ReadingHubState
/// 목적: 서재·이야기 구독을 관리한다.
class _ReadingHubState extends State<ReadingHub> {
  /// `users/{uid}`의 `books`, `dailyEntries`(하루 카드) 실시간 구독. 로그아웃이면 null
  Stream<QuerySnapshot<Map<String, dynamic>>>? booksStream, reviewsStream;

  /// 지금 읽는 책의 이야기 수 구독과 그 책 id. 책이 같으면 다시 만들지 않는다
  Stream<int>? _stories;
  String? _storiesBook;

  /// 작성: 2026-12-08 23:58 · 박건준
  /// 수정: 2026-12-09 12:02 · 박건준
  /// 함수: _storyCount
  /// 목적: 지금 읽는 책의 이야기 수를 세션 구독(`SessionRepository.
  ///       watchStoryCount`)으로 받는다. 대화를 마치면 하루 카드가 없어도 바로
  ///       바뀐다(12e 결정 2). 책이 바뀔 때만 구독을 새로 만든다.
  /// 인자: bookId — 지금 읽는 책 문서 id
  /// 반환: 이야기 수 흐름
  Stream<int> _storyCount(String bookId) {
    if (bookId != _storiesBook || _stories == null) {
      _storiesBook = bookId;
      _stories = SessionRepository().watchStoryCount(widget.uid!, bookId);
    }
    return _stories!;
  }

  /// 작성: 2026-12-08 23:58 · 박건준
  /// 함수: _openRecommendations
  /// 목적: 도서 추천 시트(취향 저격·오늘의 메뉴)를 연다. 홈 버튼과 책 없는 홈의
  ///       "추천해드릴게요" 링크가 같이 쓴다.
  void _openRecommendations() => showHomeRecommendationSheet(context,
    // → 로직 이동: BookRecommendationPage()(서버 추천)
    onTaste: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
        BookRecommendationPage(uid: widget.uid!))),
    // → 로직 이동: openRecipe()
    onRecipe: () => openRecipe(context, uid: widget.uid!));

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 처음 만들 때 구독을 시작한다.
  @override void initState() { super.initState(); _subscribe(); }

  /// 작성: 기존 개발팀
  /// 함수: didUpdateWidget
  /// 목적: 사용자 id가 바뀌었을 때만 구독을 새로 만든다.
  /// 인자: old — 이전 위젯
  @override void didUpdateWidget(covariant ReadingHub old) { super.didUpdateWidget(old); if (old.uid != widget.uid) _subscribe(); }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _subscribe
  /// 목적: `users/{uid}/books`와 `dailyEntries`(하루 카드) 구독을 만든다.
  void _subscribe() {
    final uid = widget.uid;
    if (uid == null) { booksStream = null; reviewsStream = null; return; }
    booksStream = ShelfRepository().books(uid).snapshots();
    reviewsStream = DailyEntryRepository().entries(uid).snapshots();
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:25 · 박건준
  /// 함수: build
  /// 목적: 로그아웃이면 로그인 안내, 로그인이면 두 구독을 받아 최근순으로
  ///       정렬한 뒤 홈 또는 보관소를 그린다.
  @override Widget build(BuildContext context) {
    if (widget.uid == null) {
      return ColoredBox(color: AppColors.background, child: Center(child: Padding(
        padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
      // → 로직 이동: HomePage()
      _frog(120), _label('나의 독서 친구, 개굴책방'), _button('로그인하고 책장 채우기', widget.onLogin)]))));
    }
    return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: booksStream, builder: (c, b) =>
        StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: reviewsStream, builder: (c, r) {
          if (b.hasError || r.hasError) {
            return Center(child: Padding(padding: const EdgeInsets.all(24),
              child: Text('기록을 불러오지 못했어요.\n${ReadingApi.error(b.error ?? r.error!)}')));
          }
          if (!b.hasData || !r.hasData) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          final books = [...b.data!.docs]..sort((a,b) => _time(b.data()).compareTo(_time(a.data())));
          // 이야기는 다 만든 하루 카드만 센다(만드는 중·실패는 카드 화면에서 본다)
          final reviews = r.data!.docs.where((e) => e.data()['status'] == 'ready').toList()
            ..sort((a,b) => _time(b.data()).compareTo(_time(a.data())));
          return ColoredBox(color: AppColors.background, child: SafeArea(bottom: false,
              child: widget.archive ? _archive(books, reviews) : _home(books, reviews)));
        }));
  }

  /// 작성: 기존 개발팀
  /// 함수: _time
  /// 목적: 문서 정렬 시각(수정 → 등록 → 생성 시각 순으로 있는 값)을 돌려준다.
  /// 인자: d — 문서 필드
  /// 반환: 밀리초. 시각이 없으면 0
  int _time(Map<String,dynamic> d) {
    final t = d['updatedAt'] ?? d['registeredAt'] ?? d['createdAt'];
    return t is Timestamp ? t.millisecondsSinceEpoch : 0;
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 12:02 · 박건준
  /// 함수: _home
  /// 목적: 홈 탭을 그린다. 서재가 비면 첫 책 안내, 아니면 `HomeDashboard`
  ///       (로고·인사말·지금 읽는 책·내 책장 표지 3권·도서 추천 버튼). 지금
  ///       읽는 책은 읽는 중인 책 중 가장 최근, 없으면 가장 최근 책이다.
  /// 인자: books — 서재 책(최근순)
  ///       reviews — 하루 카드(최근순)
  Widget _home(List<HubDoc> books, List<HubDoc> reviews) {
    final name = FirebaseAuth.instance.currentUser?.displayName ?? '';
    if (books.isEmpty) {
      // → 로직 이동: FirstBookHome()
      return FirstBookHome(name: name,
        onRegister: widget.onFirstRegister ?? widget.onRegister,
        // → 로직 이동: showHomeRecommendationSheet()
        onRecommend: _openRecommendations);
    }
    final reading = books.where((b) => b.data()['status'] == 'reading').toList();
    final current = reading.isEmpty ? books.first : reading.first;
    // → 로직 이동: SessionRepository.watchStoryCount()
    return StreamBuilder<int>(stream: _storyCount(current.id), builder: (context, stories) =>
      // → 로직 이동: HomeDashboard()
      HomeDashboard(
        name: name, current: current, books: books, stories: stories.data,
        talks: archiveLastTalks(reviews.map((r) => ArchiveDocument(r.id, r.data()))),
        // → 로직 이동: showStoryLauncher()
        onTalk: () => showStoryLauncher(context, uid: widget.uid!, bookId: current.id, data: current.data()),
        onRegister: widget.onRegister, onBook: widget.onBook, onArchive: widget.onArchive,
        // → 로직 이동: showHomeRecommendationSheet()
        onRecommend: _openRecommendations,
      ));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:50 · 박건준
  /// 함수: _archive
  /// 목적: 기록 보관소 탭을 그린다.
  /// 인자: books — 서재 책(최근순)
  ///       reviews — 하루 카드(최근순)
  // → 로직 이동: ArchiveDashboard()
  Widget _archive(List<HubDoc> books, List<HubDoc> reviews) => ArchiveDashboard(
    key: ValueKey('archive-${widget.uid}'), uid: widget.uid!, books: books, reviews: reviews,
    initialStories: widget.initialArchiveStories, focusBookId: widget.archiveFocusBookId,
    onOpenBook: widget.onBook,
    // → 로직 이동: showStoryLauncher()
    onTalkBook: (id, data) => showStoryLauncher(context, uid: widget.uid!, bookId: id, data: data),
  );
}

/// 작성: 기존 개발팀
/// 클래스: HubBookDetail
/// 목적: 책 상세 화면. 읽는 중 ↔ 다 읽음 전환, 이어서 이야기하기, 이 책과
///       나눈 이야기 목록, 새 이야기 시작, 나의 예측, 그만 읽기를 보여 준다.
/// 근거: 기획 — 최종기획서 3장 "책 상세: 읽는 중 ↔ 다 읽음 전환, 이 책과 나눈
///       이야기, 나의 예측"
class HubBookDetail extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: HubBookDetail
  /// 목적: 책 상세 화면을 만든다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  const HubBookDetail({super.key, required this.uid, required this.bookId});
  final String uid, bookId;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 책·이야기 구독을 가진 `_HubBookDetailState`를 만든다.
  @override State<HubBookDetail> createState() => _HubBookDetailState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 클래스: _HubBookDetailState
/// 목적: 책 문서와 이야기 구독, 상태 변경·삭제 진행 상태를 관리한다.
class _HubBookDetailState extends State<HubBookDetail> {
  /// 상태 변경·시작·삭제 처리 중이면 true
  bool busy = false;

  /// `users/{uid}/books/{bookId}` 문서
  late final bookRef = ShelfRepository().books(widget.uid).doc(widget.bookId);

  /// 책 문서 실시간 구독
  late final bookStream = bookRef.snapshots();

  /// 이 책의 하루 카드 실시간 구독
  late final reviewsStream = DailyEntryRepository().forBook(widget.uid, widget.bookId).snapshots();

  /// 시작 확인을 받지 못한 새 대화 세션 id. 다시 시도할 때 같은 id를 쓴다
  String? _pendingNewId;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _start
  /// 목적: 이 책으로 새 대화 세션을 열고 대화 화면을 연다.
  /// 인자: d — 서재 책 문서 필드
  /// 반환: 없음. 실패하면 화면 아래 안내를 띄운다
  Future<void> _start(Map<String,dynamic> d) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final id = _pendingNewId ??= ReadingApi.id(widget.uid);
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('책 연결 정보가 이상해요. 홈에서 다시 열어 주세요.');
      // → 로직 이동: ReadingApi.start()
      await ReadingApi.start(sessionId: id, bookId: widget.bookId);
      if (mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid) {
        _pendingNewId = null;
        // → 로직 이동: ConversationWorkspace()
        _conversation(context, widget.uid, id, _s(d, 'cover'), bookId: widget.bookId);
      }
    } catch (e) { if (mounted) _notice(context,e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _action
  /// 목적: 다 읽음으로 바꾸거나 책을 서재에서 지운다. 다 읽음으로 바꾸면
  ///       완독 화면(`CompletionPage`)을 연다. 지우기는 확인 창을 거치고, 책
  ///       문서(`books/{bookId}`)만 지우며 카드·대화는 남긴다.
  /// 인자: value — `complete`(다 읽음) 또는 `delete`(그만 읽기)
  /// 반환: 없음. 지우면 이 화면을 닫는다
  Future<void> _action(String value) async {
    if (busy) return;
    if (value == 'delete') {
      final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('이 책을 그만 읽을까요?'),
          content: const Text('책장에서는 지워지고, 남긴 이야기와 대화는 그대로 있어요.'), actions: [
            TextButton(onPressed: () => Navigator.pop(c,false), child: const Text('취소')),
            TextButton(onPressed: () => Navigator.pop(c,true), child: const Text('그만 읽기'))]));
      if (yes != true || !mounted) return;
    }
    setState(() => busy = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('로그인 계정이 바뀌었어요.');
      // → 로직 이동: ShelfRepository.complete()
      if (value == 'complete') {
        final book = await ShelfRepository().complete(widget.uid, widget.bookId);
        // → 로직 이동: CompletionPage()
        if (mounted) {
          unawaited(Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
              CompletionPage(uid: widget.uid, bookId: widget.bookId, book: book))));
        }
      }
      else { await bookRef.delete(); if (mounted) Navigator.pop(context); }
    } catch (e) { if (mounted) _notice(context,e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 함수: _setReading
  /// 목적: 다 읽은 책을 다시 읽는 중으로 바꾼다. 책 문서의 `status`를
  ///       `reading`으로, `updatedAt`을 지금으로 쓴다. 완독 시각은 그대로 둔다.
  Future<void> _setReading() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('로그인 계정이 바뀌었어요.');
      await bookRef.update({'status': 'reading', 'updatedAt': FieldValue.serverTimestamp()});
    } catch (e) { if (mounted) _notice(context, e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _statusSwitch
  /// 목적: 📖 읽는 중 ↔ 🎉 다 읽음 두 칸 스위치를 그린다. 지금 상태 칸은 눌리지
  ///       않는다.
  /// 인자: completed — 다 읽은 책이면 true
  Widget _statusSwitch(bool completed) {
    Widget seg(String label, bool on, VoidCallback tap) => Expanded(child: GestureDetector(
        onTap: busy || on ? null : tap,
        child: AnimatedContainer(duration: const Duration(milliseconds: 180),
            height: 42, alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? Colors.white : Colors.transparent,
                borderRadius: AppShapes.radiusPill,
                boxShadow: on ? const [BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1))] : null),
            child: Text(label, style: TextStyle(fontSize: 13,
                fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                color: on ? AppColors.primary : AppColors.muted)))));
    return Container(padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0xFFECE6D6), borderRadius: AppShapes.radiusPill),
        child: Row(children: [
          seg('📖 읽는 중', !completed, _setReading),
          seg('🎉 다 읽음', completed, () => _action('complete')),
        ]));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _date
  /// 목적: 이야기 타임라인 한 줄의 날짜 문구("11월 27일 · 오늘")를 만든다.
  /// 인자: r — 하루 카드 문서 필드(`date`: YYYY-MM-DD)
  /// 반환: 날짜 문구. 날짜가 없으면 빈 문자열
  String _date(Map<String, dynamic> r) {
    final parts = '${r['date'] ?? ''}'.split('-').map(int.tryParse).toList();
    if (parts.length != 3 || parts.any((p) => p == null)) return '';
    final d = DateTime(parts[0]!, parts[1]!, parts[2]!);
    final now = DateTime.now();
    final today = d.year == now.year && d.month == now.month && d.day == now.day;
    return '${d.month}월 ${d.day}일${today ? ' · 오늘' : ''}';
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _timelineItem
  /// 목적: 이 책과 나눈 이야기 한 줄(점·세로선, 날짜·상태, 한 줄 카드)을
  ///       그린다. 누르면 그 하루 카드를 연다.
  /// 인자: r — 하루 카드 문서
  ///       cover — 책 표지 주소
  ///       last — 마지막 줄이면 true(아래 세로선을 그리지 않는다)
  Widget _timelineItem(HubDoc r, String cover, bool last) {
    final data = r.data();
    final saved = data['status'] == 'ready';
    final title = _s(data, 'oneLine').trim();
    final date = _date(data);
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: 22, child: Stack(alignment: Alignment.topCenter, children: [
        if (!last) Positioned(top: 8, bottom: 0, child: Container(width: 2, color: const Color(0xFFD7E2C4))),
        Container(margin: const EdgeInsets.only(top: 3), width: 12, height: 12,
            decoration: BoxDecoration(color: saved ? AppColors.primary : const Color(0xFFE8C25A), shape: BoxShape.circle,
                border: Border.all(color: AppColors.background, width: 2))),
      ])),
      const SizedBox(width: 8),
      Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text([if (date.isNotEmpty) date, saved ? '나의 이야기' : data['status'] == 'failed' ? '다시 만들기 ›' : '쓰는 중'].join(' · '),
            style: TextStyle(fontSize: 11, color: saved ? AppColors.muted : const Color(0xFF9A7A2C),
                fontWeight: saved ? FontWeight.w500 : FontWeight.w700)),
        const SizedBox(height: 5),
        Material(color: AppColors.surface, shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
            child: InkWell(borderRadius: BorderRadius.circular(14),
                // → 로직 이동: DailyCardPage()
                onTap: busy ? null : () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
                    DailyCardPage(uid: widget.uid, entryId: r.id, coverUrl: cover))),
                child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 12, 12), child: Row(children: [
                  Expanded(child: Text(title.isEmpty ? '이날의 이야기' : title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, height: 1.4, color: AppColors.ink))),
                  const Icon(Icons.chevron_right, size: 18, color: Color(0xFFB0A898)),
                ])))),
      ]))),
    ]));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 00:50 · 박건준
  /// 함수: build
  /// 목적: 책 문서를 구독해 표지·정보, 상태 스위치, 이어서 이야기하기, 이 책과
  ///       나눈 이야기, 새 이야기 시작, 나의 예측, 그만 읽기를 그린다.
  ///       이 책과 나눈 이야기는 이 책의 하루 카드를 날짜 순(오래된 것부터)으로
  ///       보여 주고, 다 읽은 이야기(책 카드)가 있으면 맨 위에 둔다.
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
          leading: appBackButton(context), title: const Text('책장', style: AppText.appBarTitle)),
      body: StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: bookStream, builder: (context,snap) {
        if (snap.hasError) return const Center(child: Text('책 정보를 불러오지 못했어요.'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
        final d = snap.data!.data();
        if (d == null) return const Center(child: Text('책장에 없는 책이에요.'));
        final completed = d['status'] == 'completed';
        return ListView(padding: const EdgeInsets.fromLTRB(22, 10, 22, 30), children: [
          // 표지와 제목·저자·출판사
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [BookCover(title: _s(d,'title'), url: _s(d,'cover'), width: 80),
            const SizedBox(width: 18), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 4), Text(_s(d,'title'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.ink)),
              const SizedBox(height: 8), Text('${_s(d,'author')} · ${_s(d,'publisher')}', style: const TextStyle(fontSize: 12, color: AppColors.ink)),
            ]))]),
          const SizedBox(height: 18),
          _statusSwitch(completed),
          const SizedBox(height: 12),
          // → 로직 이동: showStoryLauncher()
          _button(busy ? '준비하고 있어요…' : '이 책으로 이어서 이야기하기', busy ? null : () => showStoryLauncher(context, uid: widget.uid, bookId: widget.bookId, data: d)),
          // 다 읽은 이야기(책 카드)
          StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
              stream: BookCardRepository().card(widget.uid, bookKeyOf(widget.bookId, d['bookId'])).snapshots(),
              builder: (context, card) {
                final data = card.data?.data();
                if (data == null || data['status'] != 'ready') {
                  return completed ? Padding(padding: const EdgeInsets.only(top: 10), child: _button('다 읽은 이야기 나누기', busy ? null : () =>
                      // → 로직 이동: CompletionPage()
                      Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
                          CompletionPage(uid: widget.uid, bookId: widget.bookId, book: d))), light: true)) : const SizedBox();
                }
                return Padding(padding: const EdgeInsets.only(top: 10), child: _card(InkWell(key: const ValueKey('book-detail-book-card'),
                  // → 로직 이동: BookCardPage()
                  onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BookCardPage(uid: widget.uid,
                      bookKey: card.data!.id, bookId: widget.bookId, coverUrl: _s(d, 'cover')))),
                  child: Row(children: [
                    const Icon(Icons.auto_stories_outlined, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(child: Text('다 읽은 이야기 · ${data['title'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis)),
                    const Icon(Icons.chevron_right, size: 18, color: Color(0xFFB0A898)),
                  ])), color: const Color(0xFFF9F2D0)));
              }),
          // 이 책과 나눈 이야기: 이 책의 하루 카드
          StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: reviewsStream, builder: (context,s) {
            if (s.hasError) {
              return const Padding(padding: EdgeInsets.only(top: 16), child: Text('이야기를 불러오지 못했어요.'));
            }
            if (!s.hasData) return const Padding(padding: EdgeInsets.all(20), child: LinearProgressIndicator());
            final rows = [...s.data!.docs]..sort((a, b) => '${a.data()['date']}'.compareTo('${b.data()['date']}'));
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('이 책과 나눈 이야기 ${rows.length}'),
              if (rows.isEmpty) _card(const Text('읽으면서 떠오른 생각을 개굴이에게 들려주세요.')),
              for (var i = 0; i < rows.length; i++) _timelineItem(rows[i], _s(d,'cover'), i == rows.length - 1),
            ]);
          }),
          const SizedBox(height: 4),
          InkWell(onTap: busy ? null : () => _start(d), borderRadius: AppShapes.radiusMedium,
              child: Container(padding: const EdgeInsets.symmetric(vertical: 13), alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: AppShapes.radiusMedium,
                      border: Border.all(color: const Color(0xFFC9D6B2), width: 1.5)),
                  child: const Text('＋ 새 이야기 시작하기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)))),
          _Predictions(uid: widget.uid, bookId: widget.bookId),
          const SizedBox(height: 18),
          Center(child: TextButton(onPressed: busy ? null : () => _action('delete'),
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFA89B84)),
              child: const Text('이 책 그만 읽기', style: TextStyle(fontSize: 12, decoration: TextDecoration.underline,
                  decorationColor: Color(0xFFA89B84))))),
        ]);
      }));
}

/// 작성: 기존 개발팀
/// 클래스: _Predictions
/// 목적: 책 상세의 "나의 예측" 영역. 다음 이야기를 예상해 적고 목록으로
///       보여 준다.
class _Predictions extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: _Predictions
  /// 목적: 예측 영역을 만든다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  const _Predictions({required this.uid, required this.bookId});
  final String uid, bookId;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 예측 구독을 가진 `_PredictionsState`를 만든다.
  @override State<_Predictions> createState() => _PredictionsState();
}

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 16:22 · 박건준
/// 클래스: _PredictionsState
/// 목적: 예측 목록 구독과 저장 진행 상태를 관리한다.
class _PredictionsState extends State<_Predictions> {
  /// 저장 중이면 true
  bool busy = false;

  /// `bookNotes/{bookId}/predictions`를 만든 순서로 받는 구독
  late final stream = BookNotesRepository().predictions(widget.uid, widget.bookId).orderBy('createdAt').snapshots();

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _add
  /// 목적: 예측 입력 창을 띄우고, 입력한 글을 트랜잭션으로 저장한다.
  ///       책 노트 문서가 없으면 먼저 만들고(만든 시각만),
  ///       `bookNotes/{bookId}/predictions`에 새 문서를 쓴다.
  /// 반환: 없음. 실패하면 화면 아래 안내를 띄운다
  Future<void> _add() async {
    final input = TextEditingController();
    final text = await showDialog<String>(context: context, builder: (c) => AlertDialog(title: const Text('다음 이야기를 예상해 볼까요?'),
        content: TextField(controller: input, maxLength: 500, minLines: 2, maxLines: 5, decoration: const InputDecoration(hintText: '앞으로 어떤 일이 일어날 것 같아?')),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('취소')),
          TextButton(onPressed: () { if (input.text.trim().isNotEmpty) Navigator.pop(c,input.text.trim()); }, child: const Text('저장'))]));
    // 300ms 뒤 입력칸을 정리한다(기다리는 이유 미확인)
    await Future<void>.delayed(const Duration(milliseconds: 300)); input.dispose();
    if (text == null || !mounted) return;
    setState(() => busy = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('로그인 계정이 바뀌었어요.');
      final notes = BookNotesRepository().note(widget.uid, widget.bookId);
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final state = await tx.get(notes);
        if (!state.exists) tx.set(notes, {'updatedAt': FieldValue.serverTimestamp()});
        tx.set(BookNotesRepository().predictions(widget.uid, widget.bookId).doc(), {'text': text, 'createdAt': FieldValue.serverTimestamp()});
      });
    } catch (e) { if (mounted) _notice(context,e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: build
  /// 목적: 제목·개수와 기록하기 버튼, 예측 카드 목록을 그린다.
  @override Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: stream, builder: (c,s) => Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [_label('나의 예측 ${s.data?.docs.length ?? 0}'), const Spacer(),
    TextButton(onPressed: busy ? null : _add, child: const Text('+ 기록하기'))]),
    if (s.hasError) const Text('예측 기록을 저장하지 못했어요. 다시 로그인해 주세요.', style: TextStyle(color: Colors.orange)),
    if (s.hasData && s.data!.docs.isEmpty) _card(const Text('다음 장면을 예상하고, 다 읽은 뒤 다시 확인해 보세요.'), color: const Color(0xFFF9F2D0)),
    for (final r in s.data?.docs ?? <HubDoc>[]) _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('“${_s(r.data(),'text')}”', style: const TextStyle(color: AppColors.ink, height: 1.6)), const SizedBox(height: 8),
      Text('읽으며 남긴 예측', style: const TextStyle(fontSize: 11, color: AppColors.primary)),
    ]), color: const Color(0xFFF9F2D0)),
  ]));
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:42 · 박건준
/// 함수: showStoryLauncher
/// 목적: "오늘은 어떤 이야기를 할까요?" 시트(`StoryStartSheet`)를 띄우고 고른
///       것으로 이어 간다. 창이 닫히는 사이 로그인 계정이 바뀌면 열지 않는다.
///       - 다 읽었어: 책을 다 읽음으로 바꾸고 완독 화면(`CompletionPage`)
///       - 그 밖: 책 화면(`StoryBookPage`)에서 [이야기 시작하기]를 누르면
///         처음 대화일 때 개굴이를 고르고(`pickToneIfFirst`) 시작을 요청해
///         대화 화면으로 바꾼다(어제 이야기 이어서는 이전 세션 id를, 오늘
///         기록 이어서 하기는 `todayResume`을 서버에 보낸다)
/// 인자: context — 창을 띄울 위치
///       uid — 사용자 id
///       bookId — 서재 책 문서 id
///       data — 서재 책 문서 필드
/// 근거: 기획 — 최종기획서 4-4 "오늘의 이야기" 흐름, 10단계 결정 "시트"
Future<void> showStoryLauncher(BuildContext context, {required String uid, required String bookId, required Map<String, dynamic> data}) async {
  // → 로직 이동: StoryStartSheet()
  final pick = await showModalBottomSheet<StoryStartPick>(context: context, isScrollControlled: true,
      backgroundColor: Colors.transparent, useSafeArea: true,
      builder: (_) => StoryStartSheet(book: data, load: () => loadStoryStartOptions(uid, bookId)));
  if (pick == null || !context.mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
  if (pick.choice == StoryStartChoice.finished) {
    try {
      // → 로직 이동: ShelfRepository.complete()
      final book = await ShelfRepository().complete(uid, bookId);
      if (!context.mounted) return;
      // → 로직 이동: CompletionPage()
      unawaited(Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
          CompletionPage(uid: uid, bookId: bookId, book: book))));
    } catch (e) {
      if (context.mounted) _notice(context, e);
    }
    return;
  }
  final newId = ReadingApi.id(uid); // 새로 만들 때 쓸 세션 id(다시 시도해도 같은 id)
  // → 로직 이동: StoryBookPage() → TonePickerPage()(처음) → ConversationWorkspace()
  unawaited(Navigator.push(context, MaterialPageRoute<void>(builder: (_) => StoryBookPage(
    book: data, stories: pick.stories, pickTone: pickToneIfFirst,
    start: () => ReadingApi.start(sessionId: newId, bookId: bookId, continueFrom: pick.previousId,
        todayResume: pick.choice == StoryStartChoice.today),
    errorText: ReadingApi.error,
    onReady: (c, id) => Navigator.pushReplacement(c, MaterialPageRoute<void>(builder: (_) =>
        ConversationWorkspace(uid: uid, sessionId: id, initialCoverUrl: _s(data, 'cover'), bookId: bookId)))))));
}
