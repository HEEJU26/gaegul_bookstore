import '../recommendation/book_recommendation_page.dart';
import '../../core/data/reading_history.dart';
import '../archive/archive_dashboard.dart';
import '../archive/archive_book_style.dart';
import 'home_recommendation_cards.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/widgets/book_cover.dart';
import '../conversation/reading_pages.dart';
import '../library/shelf_repository.dart';
import '../profile/profile_photo.dart';
import 'first_book_home.dart';
import '../conversation/conversation_kind.dart';
import '../conversation/conversation_turn.dart';
import '../minigame/pond_strip.dart';
import '../recipe/recipe_pot_page.dart';

/// 작성: 기존 개발팀
/// 변수: hubPaper, hubGreen, hubInk, hubLine
/// 목적: 홈·기록 보관소·책 상세 화면 색.
const hubPaper = Color(0xFFF8F5ED); // 바탕
const hubGreen = Color(0xFF566B3F); // 강조(카드·버튼)
const hubInk = Color(0xFF493D2D); // 글자
const hubLine = Color(0xFFE6DDCA); // 카드 테두리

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
/// 함수: _card
/// 목적: 둥근 테두리 카드 틀.
/// 인자: child — 카드 안 내용
///       color — 바탕색
Widget _card(Widget child, {Color color = const Color(0xFFFFFEFA)}) => Container(
    width: double.infinity, padding: const EdgeInsets.all(18), margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(color: color, border: Border.all(color: hubLine), borderRadius: BorderRadius.circular(22)), child: child);

/// 작성: 기존 개발팀
/// 함수: _label
/// 목적: 영역 제목 글을 그린다.
/// 인자: s — 제목
Widget _label(String s) => Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(s,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: hubInk)));

/// 작성: 기존 개발팀
/// 함수: _button
/// 목적: 가로로 꽉 찬 큰 버튼을 그린다.
/// 인자: label — 버튼 글
///       action — 누르면 할 일. null이면 막힌다
///       light — 밝은 버튼이면 true
Widget _button(String label, VoidCallback? action, {bool light = false}) => SizedBox(width: double.infinity,
    child: FilledButton(onPressed: action, style: FilledButton.styleFrom(
        backgroundColor: light ? const Color(0xFFFAF7E5) : hubGreen, foregroundColor: light ? hubGreen : Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16)), child: Text(label, textAlign: TextAlign.center)));

/// 작성: 기존 개발팀
/// 함수: _notice
/// 목적: 오류를 화면 아래 짧은 안내로 띄운다.
/// 인자: c — 안내를 띄울 위치
///       e — 오류
void _notice(BuildContext c, Object e) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(ReadingApi.error(e))));

/// 작성: 기존 개발팀
/// 함수: _review
/// 목적: 대화·이야기 작업 화면을 연다.
/// 인자: c — 화면 이동에 쓸 위치
///       uid — 사용자 id
///       id — 이야기(`reviews` 문서) id
///       cover — 표지 주소
///       bookId — 서재 책 문서 id. 책 없는 대화면 null
///       previousConversationAt — 마지막으로 감상을 나눈 시각. 이어서 할 때
///       인사말에 쓴다
void _review(BuildContext c, String uid, String id, String cover, {String? bookId, DateTime? previousConversationAt}) => Navigator.push(c,
    // → 로직 이동: ReviewWorkspace()
    MaterialPageRoute<void>(builder: (_) => ReviewWorkspace(uid: uid, reviewId: id, initialCoverUrl: cover, bookId: bookId, previousConversationAt: previousConversationAt)));

/// 작성: 기존 개발팀
/// 클래스: ReadingHub
/// 목적: 홈 탭과 기록 보관소 탭 화면. 같은 서재·이야기 구독으로 홈의 지금
///       읽는 책·내 책장과 보관소의 개수·책장을 함께 그린다.
///       - 홈: 인사말, 지금 읽는 책 카드, 도서 추천 카드, 내 책장, 미니게임 띠
///       - 서재가 비면 첫 책 안내(`FirstBookHome`)
///       - 보관소: `ArchiveDashboard`
class ReadingHub extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ReadingHub
  /// 목적: 홈·보관소 화면을 만든다.
  /// 인자: uid — 로그인 사용자 id. null이면 로그인 안내
  ///       archive — 기록 보관소 탭이면 true
  ///       onLogin — 로그인이 필요할 때 부른다
  ///       onRegister — 책 등록 화면을 연다
  ///       onBook — 서재 책을 누르면 그 문서 id로 부른다
  ///       onArchive — 기록 보관소 탭으로 바꾼다
  ///       onProfile — 마이페이지 탭으로 바꾼다
  ///       onFirstRegister — 첫 책 등록 화면을 연다. null이면 `onRegister`
  ///       initialArchiveStories — 보관소를 이야기 탭으로 열면 true
  const ReadingHub({super.key, required this.uid, required this.archive,
    required this.onLogin, required this.onRegister, required this.onBook,
    required this.onArchive, required this.onProfile, this.onFirstRegister, this.initialArchiveStories = false});
  final String? uid;
  final bool archive, initialArchiveStories;
  final VoidCallback onLogin, onRegister, onArchive, onProfile;
  final VoidCallback? onFirstRegister;
  final ValueChanged<String> onBook;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 서재·이야기 구독을 가진 `_ReadingHubState`를 만든다.
  @override State<ReadingHub> createState() => _ReadingHubState();
}

/// 작성: 기존 개발팀
/// 클래스: _ReadingHubState
/// 목적: 서재·이야기 구독과 책 없는 대화 여는 상태를 관리한다.
class _ReadingHubState extends State<ReadingHub> {
  /// `readingUsers/{uid}`의 `books`, `reviews` 실시간 구독. 로그아웃이면 null
  Stream<QuerySnapshot<Map<String, dynamic>>>? booksStream, reviewsStream;

  /// 책 없는 대화를 여는 중이면 true
  bool _openingFreeChat = false;

  /// 시작 확인을 받지 못한 책 없는 대화 id. 다시 시도할 때 같은 id를 쓴다
  String? _pendingFreeChatId;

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
  /// 함수: _subscribe
  /// 목적: `readingUsers/{uid}/books`와 `reviews` 구독을 만들고 책 없는 대화
  ///       상태를 비운다.
  void _subscribe() {
    final uid = widget.uid;
    _openingFreeChat = false;
    _pendingFreeChatId = null;
    if (uid == null) { booksStream = null; reviewsStream = null; return; }
    final root = FirebaseFirestore.instance.collection('readingUsers').doc(uid);
    booksStream = root.collection('books').snapshots(); reviewsStream = root.collection('reviews').snapshots();
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 로그아웃이면 로그인 안내, 로그인이면 두 구독을 받아 최근순으로
  ///       정렬한 뒤 홈 또는 보관소를 그린다.
  @override Widget build(BuildContext context) {
    if (widget.uid == null) {
      return ColoredBox(color: hubPaper, child: Center(child: Padding(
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
          if (!b.hasData || !r.hasData) return const Center(child: CircularProgressIndicator(color: hubGreen));
          final books = [...b.data!.docs]..sort((a,b) => _time(b.data()).compareTo(_time(a.data())));
          final reviews = [...r.data!.docs]..sort((a,b) => _time(b.data()).compareTo(_time(a.data())));
          return ColoredBox(color: hubPaper, child: SafeArea(bottom: false,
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
  /// 함수: _home
  /// 목적: 홈 탭을 그린다. 서재가 비면 첫 책 안내, 아니면 인사말, 지금 읽는 책
  ///       (읽는 중인 책 중 가장 최근, 없으면 가장 최근 책), 도서 추천, 내 책장,
  ///       미니게임 띠를 차례로 그린다.
  /// 인자: books — 서재 책(최근순)
  ///       reviews — 이야기(최근순)
  Widget _home(List<HubDoc> books, List<HubDoc> reviews) {
    if (books.isEmpty) {
      // → 로직 이동: FirstBookHome()
      return FirstBookHome(
      name: FirebaseAuth.instance.currentUser?.displayName ?? '', today: DateTime.now(),
      openingChat: _openingFreeChat,
      onRegister: widget.onFirstRegister ?? widget.onRegister,
      // → 로직 이동: openRecipePot()
      onRecommend: () => openRecipePot(context, uid: widget.uid!),
      onChat: () => _openFreeChat(reviews),
    );
    }
    final reading = books.where((b) => b.data()['status'] == 'reading').toList();
    final current = reading.isEmpty ? books.first : reading.first;
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim();
    final now = DateTime.now();
    // 위: 날짜·인사말과 프로필 사진(누르면 마이페이지)
    return ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 20), children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${now.month}월 ${now.day}일 · 개굴책방',
              style: const TextStyle(fontSize: 10, height: 1.4, color: hubInk)),
          const SizedBox(height: 6),
          Text('${name == null || name.isEmpty ? '독서 친구' : name}님,\n오늘은 어떤 책을 읽어볼까요?',
              style: const TextStyle(fontSize: 19, height: 1.4, color: hubInk)),
        ])),
        const SizedBox(width: 12),
        Semantics(label: '마이페이지 열기', button: true, child: InkWell(
          // → 로직 이동: LibraryShell._select()
          onTap: widget.onProfile, customBorder: const CircleBorder(),
          child: Padding(padding: const EdgeInsets.all(4), child: Container(
            width: 40, height: 40, padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: const Color(0xFFE9E6D1), shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFDCD5BF))),
            child: ProfilePhoto(uid: widget.uid, size: 30, photoUrl: user?.photoURL,
                fallback: _frog(30)),
          )),
        )),
      ]),
      const SizedBox(height: 8),
      // 지금 읽는 책 카드
      _CurrentBook(uid: widget.uid!, book: current, onRegister: widget.onRegister,
          // → 로직 이동: showStoryLauncher()
          onOpen: () => showStoryLauncher(context, uid: widget.uid!, bookId: current.id, data: current.data())),
      const Padding(padding: EdgeInsets.only(top: 6, bottom: 10),
          child: Text('도서 추천', style: TextStyle(fontSize: 16,
              fontWeight: FontWeight.w700, color: hubInk))),
      // 도서 추천 카드: 취향 저격, AI 도서 레시피
      HomeRecommendationCards(onTaste: () {
        final history = ReadingHistory.merge(
            reviews: reviews.map((d) => HistoryDocument(d.id, d.data())).toList(),
            shelf: books.map((d) => HistoryDocument(d.id, d.data())).toList());
        // → 로직 이동: BookRecommendationPage()
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
            BookRecommendationPage(uid: widget.uid!, history: history)));
      }, onRecipe: () {
        // → 로직 이동: openRecipePot()
        openRecipePot(context, uid: widget.uid!);
      }),
      const SizedBox(height: 8),
      // 내 책장 제목과 전체 보기
      Row(children: [
        const Expanded(child: Text('내 책장', style: TextStyle(fontSize: 16,
            fontWeight: FontWeight.w700, color: hubInk))),
        // → 로직 이동: LibraryShell._select()
        TextButton(onPressed: widget.onArchive,
            style: TextButton.styleFrom(foregroundColor: hubGreen,
                minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            child: const Text('전체 보기 ›', style: TextStyle(fontSize: 12))),
      ]),
      _homeShelf(books),
      const SizedBox(height: 20),
      const PondStrip(), // 홈 하단 미니게임 띠. 03단계에서 마이페이지로 옮긴다
    ]);
  }

  /// 작성: 기존 개발팀
  /// 함수: _homeShelf
  /// 목적: 내 책장을 가로로 스크롤되는 책등으로 그린다. 책등 색·너비·세 가지
  ///       높이는 기록 보관소와 같은 규칙을 쓴다. 아래 선반을 누르면 보관소로
  ///       간다.
  /// 인자: books — 서재 책(최근순)
  Widget _homeShelf(List<HubDoc> books) {
    // 글자 크기에 따라 1~2배로 키운다
    final scale = (MediaQuery.textScalerOf(context).scale(10) / 10)
        .clamp(1.0, 2.0).toDouble();
    final spineWidth = (34 * scale).clamp(34.0, 52.0).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 112 * scale, child: ListView.separated(
        key: PageStorageKey('home-book-spines-${widget.uid}'),
        primary: false, scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(8, 4 * scale, 8, 0),
        itemCount: books.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, index) {
          final book = books[index];
          final data = book.data();
          final reviewId = _s(data, 'reviewId');
          final colorIndex = archiveBookColorIndex(bookId: book.id, reviewId: reviewId);
          return Align(alignment: Alignment.bottomCenter, child: ArchiveBookSpine(
              key: ValueKey('home-book-spine-${book.id}'),
              title: _s(data, 'title'), width: spineWidth,
              height: (98.0 + colorIndex % 3 * 5) * scale,
              color: archiveBookColor(bookId: book.id, reviewId: reviewId),
              // → 로직 이동: HubBookDetail()
              onTap: () => widget.onBook(book.id)));
        },
      )),
      Semantics(label: '내 책장 전체 보기', button: true,
          // → 로직 이동: LibraryShell._select()
          child: InkWell(onTap: widget.onArchive, child: Container(height: 8,
              decoration: BoxDecoration(gradient: const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [Color(0xFFE3D1AF), Color(0xFFE3D1AF), Color(0xFFB6A47B), Color(0xFFB6A47B)],
                  stops: [0, .25, .25, 1]),
                  borderRadius: BorderRadius.circular(2), boxShadow: const [
                    BoxShadow(color: Color(0x22000000), offset: Offset(0, 3), blurRadius: 2)])))),
    ]);
  }

  /// 작성: 기존 개발팀
  /// 함수: _openFreeChat
  /// 목적: 책 없는 대화를 연다. 진행 중인 책 없는 대화가 있으면 그것을 잇고,
  ///       없으면 새 id로 시작을 요청한 뒤 대화 화면을 연다.
  ///       최종기획서에서 삭제 결정(03단계 제거 예정).
  /// 인자: reviews — 이야기 목록
  /// 반환: 없음. 실패하면 화면 아래 안내를 띄운다
  Future<void> _openFreeChat(List<HubDoc> reviews) async {
    if (_openingFreeChat) return;
    final uid = widget.uid;
    if (uid == null) { widget.onLogin(); return; }
    setState(() => _openingFreeChat = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
      }
      final ongoing = reviews.where((review) =>
      isFreeConversation(review.id) && review.data()['status'] == 'chat');
      // 시작 확인을 받지 못했으면 같은 id로 다시 요청해 대화가 둘로 늘지 않게 한다
      final id = ongoing.isNotEmpty ? ongoing.first.id
          : (_pendingFreeChatId ??= '$freeConversationIdPrefix${ReadingApi.id()}');
      // → 로직 이동: ReadingApi.call()
      await ReadingApi.call({'action': 'start', 'reviewId': id, 'requestId': id,
        'bookTitle': freeConversationTitle, 'author': ''});
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      _pendingFreeChatId = null;
      // → 로직 이동: ReviewWorkspace()
      await Navigator.push<void>(context, MaterialPageRoute<void>(builder: (_) =>
          ReviewWorkspace(uid: uid, reviewId: id)));
    } catch (e) {
      if (mounted && FirebaseAuth.instance.currentUser?.uid == uid) _notice(context, e);
    } finally {
      if (mounted && widget.uid == uid) setState(() => _openingFreeChat = false);
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _archive
  /// 목적: 기록 보관소 탭을 그린다.
  /// 인자: books — 서재 책(최근순)
  ///       reviews — 이야기(최근순)
  // → 로직 이동: ArchiveDashboard()
  Widget _archive(List<HubDoc> books, List<HubDoc> reviews) => ArchiveDashboard(
    key: ValueKey('archive-${widget.uid}'), uid: widget.uid!, books: books, reviews: reviews,
    initialStories: widget.initialArchiveStories,
    onOpenBook: widget.onBook, onRegister: widget.onRegister,
    // → 로직 이동: ReviewWorkspace()
    onOpenReview: (id, cover, bookId) => _review(context, widget.uid!, id, cover, bookId: bookId),
    // → 로직 이동: showStoryLauncher()
    onTalkBook: (id, data) => showStoryLauncher(context, uid: widget.uid!, bookId: id, data: data),
  );
}

/// 작성: 기존 개발팀
/// 클래스: _CurrentBook
/// 목적: 홈의 지금 읽는 책 카드. 표지·상태(읽는 중 N일째)·제목·저자, 책 등록
///       버튼, "개굴이랑 이야기하기" 버튼을 보여 준다. 위에 개굴이 머리 그림이
///       걸쳐 있다.
class _CurrentBook extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: _CurrentBook
  /// 목적: 카드를 만든다.
  /// 인자: uid — 사용자 id
  ///       book — 보여 줄 서재 책 문서
  ///       onOpen — "개굴이랑 이야기하기"를 누르면 부른다
  ///       onRegister — "책 등록"을 누르면 부른다
  const _CurrentBook({required this.uid, required this.book, required this.onOpen, required this.onRegister});
  final String uid;
  final HubDoc book;
  final VoidCallback onOpen, onRegister;

  /// 작성: 기존 개발팀
  /// 함수: _status
  /// 목적: 책 상태 문구를 만든다. 다 읽었으면 "다 읽은 책", 읽는 중이면 등록한
  ///       날을 1일째로 센 "읽는 중 · N일째".
  /// 인자: data — 서재 책 문서 필드
  /// 반환: 상태 문구. 등록 시각을 모르면 "읽는 중"
  String _status(Map<String, dynamic> data) {
    if (data['status'] == 'completed') return '다 읽은 책';
    final registered = data['registeredAt'];
    if (registered is! Timestamp) return '읽는 중';
    final start = registered.toDate().toLocal();
    final now = DateTime.now();
    final elapsed = DateTime(now.year, now.month, now.day)
        .difference(DateTime(start.year, start.month, start.day)).inDays;
    final days = elapsed < 0 ? 1 : elapsed + 1;
    return '읽는 중 · $days일째';
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 개굴이 머리 그림과 초록 카드를 겹쳐 그린다.
  @override
  Widget build(BuildContext context) {
    final data = book.data();
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Stack(
      // 머리 그림 자리를 위에 남겨 위쪽 인사말을 가리지 않게 한다
      clipBehavior: Clip.none,
      children: [
        Positioned(top: 0, right: 24, child: ExcludeSemantics(child: Image.asset(
            'assets/images/frog_peek.png', width: 86, height: 47,
            fit: BoxFit.contain, alignment: Alignment.bottomCenter))),
        Padding(padding: const EdgeInsets.only(top: 45), child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
          decoration: BoxDecoration(color: hubGreen, borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0x14566B3F), blurRadius: 10, offset: Offset(0, 4))]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // 표지, 상태·책 등록 버튼, 제목, 저자
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BookCover(title: _s(data, 'title'), url: _s(data, 'cover'), width: 64),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Align(alignment: Alignment.centerLeft,
                      child: Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0xFF95A77C), borderRadius: BorderRadius.circular(12)),
                          child: Text(_status(data), maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10, height: 1.2,
                                  fontWeight: FontWeight.w600, color: Colors.white))))),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(onPressed: onRegister,
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFAF7E5),
                          side: const BorderSide(color: Color(0xFFB8C3A4), width: 0.8),
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: const StadiumBorder()),
                      icon: const Icon(Icons.add, size: 12),
                      label: const Text('책 등록', style: TextStyle(fontSize: 10, height: 1.2))),
                ]),
                const SizedBox(height: 7),
                Text(_s(data, 'title'), maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, height: 1.2, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 5),
                Text(_s(data, 'author'), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFE8EDD8), fontSize: 11, height: 1.3)),

              ])),
            ]),
            const SizedBox(height: 12),
            // 개굴이랑 이야기하기 버튼
            SizedBox(width: double.infinity, child: FilledButton(
              onPressed: onOpen,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFAF7E5),
                  foregroundColor: hubGreen, elevation: 0, minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  shape: const StadiumBorder(), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.chat_bubble_outline, size: 15), SizedBox(width: 7),
                Flexible(child: Text('개굴이랑 이야기하기', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
              ]),
            )),
          ]),
        )),
      ],
    ));
  }
}

/// 작성: 기존 개발팀
/// 함수: _notes
/// 목적: 책 노트 문서 위치를 돌려준다.
/// 인자: uid — 사용자 id
///       id — 서재 책 문서 id
/// 반환: `readingUsers/{uid}/bookNotes/{id}` 문서
DocumentReference<Map<String,dynamic>> _notes(String uid, String id) => FirebaseFirestore.instance
    .collection('readingUsers').doc(uid).collection('bookNotes').doc(id);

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
/// 클래스: _HubBookDetailState
/// 목적: 책 문서와 이야기 구독, 상태 변경·삭제 진행 상태를 관리한다.
class _HubBookDetailState extends State<HubBookDetail> {
  /// 상태 변경·시작·삭제 처리 중이면 true
  bool busy = false;

  /// `readingUsers/{uid}/books/{bookId}` 문서
  late final bookRef = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid).collection('books').doc(widget.bookId);

  /// 책 문서 실시간 구독
  late final bookStream = bookRef.snapshots();

  /// `readingUsers/{uid}/reviews` 실시간 구독
  late final reviewsStream = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid).collection('reviews').snapshots();

  /// 시작 확인을 받지 못한 새 이야기 id. 다시 시도할 때 같은 id를 쓴다
  String? _pendingNewId;

  /// 작성: 기존 개발팀
  /// 함수: _start
  /// 목적: 이 책으로 대화 시작을 요청하고 대화 화면을 연다.
  /// 인자: d — 서재 책 문서 필드
  ///       fresh — 새 이야기면 true(새 id), 아니면 책의 처음 `reviewId`
  /// 반환: 없음. 실패하면 화면 아래 안내를 띄운다
  Future<void> _start(Map<String,dynamic> d, {bool fresh = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final id = fresh ? (_pendingNewId ??= ReadingApi.id()) : _s(d, 'reviewId');
      if (id.isEmpty || FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('책 연결 정보를 확인해 주세요.');
      // → 로직 이동: ReadingApi.call()
      await ReadingApi.call({'action': 'start', 'reviewId': id, 'requestId': id,
        'bookId': widget.bookId, 'bookTitle': d['title'], 'author': d['author']});
      if (mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid) {
        _pendingNewId = null;
        // → 로직 이동: ReviewWorkspace()
        _review(context, widget.uid, id, _s(d, 'cover'), bookId: widget.bookId);
      }
    } catch (e) { if (mounted) _notice(context,e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 함수: _action
  /// 목적: 다 읽음으로 바꾸거나 책을 서재에서 지운다. 지우기는 확인 창을
  ///       거치고, 책 문서(`books/{bookId}`)만 지우며 이야기는 남긴다.
  /// 인자: value — `complete`(다 읽음) 또는 `delete`(그만 읽기)
  /// 반환: 없음. 지우면 이 화면을 닫는다
  Future<void> _action(String value) async {
    if (busy) return;
    if (value == 'delete') {
      final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('이 책을 그만 읽을까요?'),
          content: const Text('책장에서는 지워지고, 작성한 이야기는 남아요.'), actions: [
            TextButton(onPressed: () => Navigator.pop(c,false), child: const Text('취소')),
            TextButton(onPressed: () => Navigator.pop(c,true), child: const Text('그만 읽기'))]));
      if (yes != true || !mounted) return;
    }
    setState(() => busy = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('로그인 계정이 바뀌었어요.');
      // → 로직 이동: ShelfRepository.complete()
      if (value == 'complete') { await ShelfRepository().complete(widget.uid, widget.bookId); }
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
                borderRadius: BorderRadius.circular(999),
                boxShadow: on ? const [BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1))] : null),
            child: Text(label, style: TextStyle(fontSize: 13,
                fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                color: on ? hubGreen : const Color(0xFF8A7F6A))))));
    return Container(padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0xFFECE6D6), borderRadius: BorderRadius.circular(999)),
        child: Row(children: [
          seg('📖 읽는 중', !completed, _setReading),
          seg('🎉 다 읽음', completed, () => _action('complete')),
        ]));
  }

  /// 작성: 기존 개발팀
  /// 함수: _date
  /// 목적: 이야기 타임라인 한 줄의 날짜 문구("11월 27일 · 오늘")를 만든다.
  /// 인자: r — 이야기 문서 필드
  /// 반환: 날짜 문구. 시각이 없으면 빈 문자열
  String _date(Map<String, dynamic> r) {
    final t = r['updatedAt'] ?? r['createdAt'];
    if (t is! Timestamp) return '';
    final d = t.toDate().toLocal();
    final now = DateTime.now();
    final today = d.year == now.year && d.month == now.month && d.day == now.day;
    return '${d.month}월 ${d.day}일${today ? ' · 오늘' : ''}';
  }

  /// 작성: 기존 개발팀
  /// 함수: _timelineItem
  /// 목적: 이 책과 나눈 이야기 한 줄(점·세로선, 날짜·상태, 제목 카드)을 그린다.
  ///       누르면 그 이야기를 연다.
  /// 인자: r — 이야기 문서
  ///       cover — 책 표지 주소
  ///       last — 마지막 줄이면 true(아래 세로선을 그리지 않는다)
  Widget _timelineItem(HubDoc r, String cover, bool last) {
    final data = r.data();
    final saved = data['status'] == 'completed';
    final title = _s(data, 'title').trim();
    final date = _date(data);
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: 22, child: Stack(alignment: Alignment.topCenter, children: [
        if (!last) Positioned(top: 8, bottom: 0, child: Container(width: 2, color: const Color(0xFFD7E2C4))),
        Container(margin: const EdgeInsets.only(top: 3), width: 12, height: 12,
            decoration: BoxDecoration(color: saved ? hubGreen : const Color(0xFFE8C25A), shape: BoxShape.circle,
                border: Border.all(color: hubPaper, width: 2))),
      ])),
      const SizedBox(width: 8),
      Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text([if (date.isNotEmpty) date, saved ? '저장한 이야기' : '이어서 하기 ›'].join(' · '),
            style: TextStyle(fontSize: 11, color: saved ? const Color(0xFF8A7F6A) : const Color(0xFF9A7A2C),
                fontWeight: saved ? FontWeight.w500 : FontWeight.w700)),
        const SizedBox(height: 5),
        Material(color: const Color(0xFFFFFEFA), shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: const BorderSide(color: hubLine)),
            child: InkWell(borderRadius: BorderRadius.circular(14),
                // → 로직 이동: ReviewWorkspace()
                onTap: busy ? null : () => _review(context, widget.uid, r.id, cover, bookId: widget.bookId),
                child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 12, 12), child: Row(children: [
                  Expanded(child: Text(title.isEmpty ? '나누던 이야기' : title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, height: 1.4, color: hubInk))),
                  const Icon(Icons.chevron_right, size: 18, color: Color(0xFFB0A898)),
                ])))),
      ]))),
    ]));
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 책 문서를 구독해 표지·정보, 상태 스위치, 이어서 이야기하기, 이 책과
  ///       나눈 이야기, 새 이야기 시작, 나의 예측, 그만 읽기를 그린다.
  ///       이야기 목록은 책의 처음 `reviewId`와 `bookNotes/{bookId}/sessions`에
  ///       연결된 이야기를 합쳐 최근순으로 보여 준다.
  @override Widget build(BuildContext context) => Scaffold(backgroundColor: hubPaper,
      appBar: AppBar(backgroundColor: hubPaper, surfaceTintColor: Colors.transparent, title: const Text('책장', style: TextStyle(fontSize: 16))),
      body: StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: bookStream, builder: (context,snap) {
        if (snap.hasError) return const Center(child: Text('책 정보를 불러오지 못했어요.'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final d = snap.data!.data();
        if (d == null) return const Center(child: Text('책장에 없는 책이에요.'));
        final completed = d['status'] == 'completed';
        return ListView(padding: const EdgeInsets.fromLTRB(22, 10, 22, 30), children: [
          // 표지와 제목·저자·출판사
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [BookCover(title: _s(d,'title'), url: _s(d,'cover'), width: 80),
            const SizedBox(width: 18), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 4), Text(_s(d,'title'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: hubInk)),
              const SizedBox(height: 8), Text('${_s(d,'author')} · ${_s(d,'publisher')}', style: const TextStyle(fontSize: 12, color: hubInk)),
            ]))]),
          const SizedBox(height: 18),
          _statusSwitch(completed),
          const SizedBox(height: 12),
          // → 로직 이동: showStoryLauncher()
          _button(busy ? '준비하고 있어요…' : '이 책으로 이어서 이야기하기', busy ? null : () => showStoryLauncher(context, uid: widget.uid, bookId: widget.bookId, data: d)),
          // 이 책과 나눈 이야기: 대화 연결 목록과 이야기 구독을 함께 받는다
          StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
              stream: _notes(widget.uid,widget.bookId).collection('sessions').snapshots(), builder: (context, links) =>
              StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: reviewsStream, builder: (context,s) {
                if (s.hasError || links.hasError) {
                  return const Padding(padding: EdgeInsets.only(top: 16),
                    child: Text('이야기를 불러오지 못했어요. 연결과 추가 규칙을 확인해 주세요.'));
                }
                if (!s.hasData) return const Padding(padding: EdgeInsets.all(20), child: LinearProgressIndicator());
                final ids = {d['reviewId'], ...?links.data?.docs.map((link) => link.id)};
                int time(HubDoc r) { final t = r.data()['updatedAt'] ?? r.data()['createdAt']; return t is Timestamp ? t.millisecondsSinceEpoch : 0; }
                final rows = s.data!.docs.where((r) => ids.contains(r.id)).toList()..sort((a, b) => time(b).compareTo(time(a)));
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label('이 책과 나눈 이야기 ${rows.length}'),
                  if (rows.isEmpty) _card(const Text('읽으면서 떠오른 생각을 개굴이에게 들려주세요.')),
                  for (var i = 0; i < rows.length; i++) _timelineItem(rows[i], _s(d,'cover'), i == rows.length - 1),
                ]);
              })),
          const SizedBox(height: 4),
          InkWell(onTap: busy ? null : () => _start(d, fresh: true), borderRadius: BorderRadius.circular(16),
              child: Container(padding: const EdgeInsets.symmetric(vertical: 13), alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFC9D6B2), width: 1.5)),
                  child: const Text('＋ 새 이야기 시작하기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: hubGreen)))),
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
/// 클래스: _PredictionsState
/// 목적: 예측 목록 구독과 저장 진행 상태를 관리한다.
class _PredictionsState extends State<_Predictions> {
  /// 저장 중이면 true
  bool busy = false;

  /// `bookNotes/{bookId}/predictions`를 만든 순서로 받는 구독
  late final stream = _notes(widget.uid,widget.bookId).collection('predictions').orderBy('createdAt').snapshots();

  /// 작성: 기존 개발팀
  /// 함수: _add
  /// 목적: 예측 입력 창을 띄우고, 입력한 글을 트랜잭션으로 저장한다.
  ///       책 노트 문서가 없으면 먼저 만들고(`page`·`total` 0),
  ///       `bookNotes/{bookId}/predictions`에 새 문서를 쓴다.
  /// 반환: 없음. 실패하면 화면 아래 안내를 띄운다
  Future<void> _add() async {
    final input = TextEditingController();
    final text = await showDialog<String>(context: context, builder: (c) => AlertDialog(title: const Text('다음 이야기를 예상해 볼까?'),
        content: TextField(controller: input, maxLength: 500, minLines: 2, maxLines: 5, decoration: const InputDecoration(hintText: '앞으로 어떤 일이 일어날 것 같아?')),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('취소')),
          TextButton(onPressed: () { if (input.text.trim().isNotEmpty) Navigator.pop(c,input.text.trim()); }, child: const Text('저장'))]));
    // 300ms 뒤 입력칸을 정리한다(기다리는 이유 미확인)
    await Future<void>.delayed(const Duration(milliseconds: 300)); input.dispose();
    if (text == null || !mounted) return;
    setState(() => busy = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('로그인 계정이 바뀌었어요.');
      final notes = _notes(widget.uid,widget.bookId);
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final state = await tx.get(notes);
        if (!state.exists) tx.set(notes, {'page': 0, 'total': 0, 'updatedAt': FieldValue.serverTimestamp()});
        tx.set(notes.collection('predictions').doc(), {'text': text, 'page': 0, 'createdAt': FieldValue.serverTimestamp()});
      });
    } catch (e) { if (mounted) _notice(context,e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 제목·개수와 기록하기 버튼, 예측 카드 목록을 그린다.
  @override Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: stream, builder: (c,s) => Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [_label('나의 예측 ${s.data?.docs.length ?? 0}'), const Spacer(),
    TextButton(onPressed: busy ? null : _add, child: const Text('+ 기록하기'))]),
    if (s.hasError) const Text('예측 기록 권한을 확인해 주세요.', style: TextStyle(color: Colors.orange)),
    if (s.hasData && s.data!.docs.isEmpty) _card(const Text('다음 장면을 예상하고, 다 읽은 뒤 다시 확인해 보세요.'), color: const Color(0xFFF9F2D0)),
    for (final r in s.data?.docs ?? <HubDoc>[]) _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('“${_s(r.data(),'text')}”', style: const TextStyle(color: hubInk, height: 1.6)), const SizedBox(height: 8),
      Text('읽으며 남긴 예측', style: const TextStyle(fontSize: 11, color: hubGreen)),
    ]), color: const Color(0xFFF9F2D0)),
  ]));
}

/// 작성: 기존 개발팀
/// 클래스: _StoryLaunchResult
/// 목적: 이야기 시작 창이 돌려주는 결과(열 이야기 id, 마지막 대화 시각).
class _StoryLaunchResult {
  /// 작성: 기존 개발팀
  /// 함수: _StoryLaunchResult
  /// 목적: 결과 값을 만든다.
  /// 인자: reviewId — 열 이야기 id
  ///       previousConversationAt — 마지막으로 감상을 나눈 시각. 없으면 null
  const _StoryLaunchResult(this.reviewId, this.previousConversationAt);
  final String reviewId;
  final DateTime? previousConversationAt;
}

/// 작성: 기존 개발팀
/// 함수: showStoryLauncher
/// 목적: 책으로 이야기를 시작하는 아래 창을 띄우고, 고른 이야기로 대화 화면을
///       연다. 창이 닫히는 사이 로그인 계정이 바뀌면 열지 않는다.
/// 인자: context — 창을 띄울 위치
///       uid — 사용자 id
///       bookId — 서재 책 문서 id
///       data — 서재 책 문서 필드
Future<void> showStoryLauncher(BuildContext context, {required String uid, required String bookId, required Map<String, dynamic> data}) async {
  // → 로직 이동: _StoryLauncher()
  final result = await showModalBottomSheet<_StoryLaunchResult>(context: context, isScrollControlled: true,
      backgroundColor: Colors.transparent, useSafeArea: true,
      builder: (_) => _StoryLauncher(uid: uid, bookId: bookId, data: data));
  if (result != null && context.mounted && FirebaseAuth.instance.currentUser?.uid == uid) {
    // → 로직 이동: ReviewWorkspace()
    _review(context, uid, result.reviewId, _s(data, 'cover'), bookId: bookId,
        previousConversationAt: result.previousConversationAt);
  }
}

/// 작성: 기존 개발팀
/// 클래스: _StoryLauncher
/// 목적: 이야기 시작 창. 이전 이야기 이어서 / 새 이야기 중 하나를 고르고
///       시작한다. 이어서 할 때는 지난번에 나눈 생각을 보여 준다.
class _StoryLauncher extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: _StoryLauncher
  /// 목적: 시작 창을 만든다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  ///       data — 서재 책 문서 필드
  const _StoryLauncher({required this.uid, required this.bookId, required this.data});
  final String uid, bookId;
  final Map<String, dynamic> data;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 대화 찾기 상태를 가진 `_StoryLauncherState`를 만든다.
  @override State<_StoryLauncher> createState() => _StoryLauncherState();
}

/// 작성: 기존 개발팀
/// 클래스: _StoryLauncherState
/// 목적: 이어 갈 대화 찾기, 선택(이어서·새 이야기), 시작 요청 상태를
///       관리한다.
class _StoryLauncherState extends State<_StoryLauncher> {
  /// `busy`: 시작 요청 중. `_loading`: 대화 찾는 중. `_fresh`: 새 이야기를
  /// 골랐다
  bool busy = false, _loading = true, _fresh = false;

  /// 책별 대화 연결 목록(`bookNotes/{bookId}/sessions`)을 읽었으면 true. 새
  /// 이야기는 이것이 true일 때만 시작할 수 있다
  bool _sessionsReady = false;

  /// `_resumeId`: 이어 갈 대화 id. `_loadError`: 기본 대화 읽기 오류.
  /// `_lookupWarning`: 연결 목록 읽기 경고. `_pendingNewId`: 시작 확인을 받지
  /// 못한 새 이야기 id. `_resumePreview`: 이어 갈 대화의 마지막 감상
  String? _resumeId, _loadError, _lookupWarning, _pendingNewId, _resumePreview;

  /// 진행 중인 대화에서 마지막으로 감상을 나눈 시각
  DateTime? _lastTalkAt;

  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 창을 열면 이어 갈 대화를 찾는다.
  @override void initState() { super.initState(); _findLatest(); }

  /// 작성: 기존 개발팀
  /// 함수: _checkUser
  /// 목적: 로그인 계정이 이 사용자인지 확인한다.
  /// 반환: 없음. 다르면 `StateError`
  void _checkUser() {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      throw StateError('로그인 계정이 바뀌었어요. 창을 닫고 다시 로그인해 주세요.');
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _lookupError
  /// 목적: 대화 찾기 오류를 화면 문구로 바꾼다. 권한 오류는 어떤 경로의
  ///       규칙을 확인할지 알린다.
  /// 인자: error — 받은 오류
  ///       target — 읽으려던 경로 이름
  /// 반환: 안내 문구
  String _lookupError(Object error, String target) {
    if (error is FirebaseException && error.code == 'permission-denied') {
      return target.contains('bookNotes/sessions')
          ? '$target 읽기 권한이 없어요. 안내된 대화 연결용 규칙을 게시한 뒤 다시 불러와 주세요.'
          : '$target 읽기 권한이 없어요. 기존 reviews 규칙과 로그인 상태를 확인해 주세요.';
    }
    return ReadingApi.error(error);
  }

  /// 작성: 기존 개발팀
  /// 함수: _findLatest
  /// 목적: 이 책으로 이어 갈 대화를 서버에서 찾는다.
  ///       1. 책의 처음 `reviewId` 대화를 읽는다
  ///       2. `bookNotes/{bookId}/sessions`의 연결 목록과 그 대화들을 읽는다.
  ///          실패해도 1번 대화는 쓸 수 있게 경고만 남긴다
  ///       3. 진행 중(`chat`) 대화 중 가장 최근 것을 이어 갈 대화로 고른다
  ///       4. 감상이 있는 가장 최근 대화의 시각과 마지막 감상을 기억한다
  /// 반환: 없음. 결과는 상태 필드에 채운다
  Future<void> _findLatest() async {
    try {
      _checkUser();
      final root = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid);
      // 책의 처음 대화는 추가 연결 목록과 상관없이 읽는다. 연결 목록 경로가
      // 아직 열리지 않았어도 그 대화는 이어 갈 수 있게 한다.
      final docs = <DocumentSnapshot<Map<String, dynamic>>>[];
      final originalId = _s(widget.data, 'reviewId');
      if (originalId.isNotEmpty) {
        docs.add(await root.collection('reviews').doc(originalId)
            .get(const GetOptions(source: Source.server)));
      }
      String? warning;
      var sessionsReady = false;
      var target = '책별 대화 연결 목록(bookNotes/sessions)';
      try {
        final links = await _notes(widget.uid, widget.bookId).collection('sessions')
            .get(const GetOptions(source: Source.server));
        _checkUser();
        final ids = links.docs.map((d) => d.id).toSet()..remove(originalId);
        target = '추가 대화 내용(reviews)';
        final linked = await Future.wait(ids.map((id) => root.collection('reviews').doc(id)
            .get(const GetOptions(source: Source.server))));
        docs.addAll(linked);
        sessionsReady = true;
      } catch (e) {
        warning = _lookupError(e, target);
      }
      _checkUser();
      final active = docs.where((d) => d.exists && d.data()?['status'] == 'chat').toList()
        ..sort((a,b) {
          int time(DocumentSnapshot<Map<String,dynamic>> d) {
            final t = d.data()?['updatedAt']; return t is Timestamp ? t.millisecondsSinceEpoch : 0;
          }
          return time(b).compareTo(time(a));
        });
      DateTime? lastTalkAt;
      for (final doc in active) {
        final data = doc.data()!;
        final raw = data['messages'];
        final time = data['updatedAt'];
        if (raw is List && raw.whereType<Map>().any(isConversationMaterial) && time is Timestamp) {
          lastTalkAt = time.toDate().toLocal();
          break; // `active`는 이미 최근순이다
        }
      }
      if (!mounted) return;
      setState(() {
        _lastTalkAt = lastTalkAt;
        _resumeId = active.isEmpty ? null : active.first.id;
        final raw = active.isEmpty ? null : active.first.data()?['messages'];
        final words = raw is List ? raw.whereType<Map>().where(isConversationMaterial).toList() : <Map>[];
        _resumePreview = words.isEmpty ? null : words.last['content'] as String?;
        _sessionsReady = sessionsReady;
        _lookupWarning = warning;
        _loadError = null;
        _fresh = sessionsReady && _resumeId == null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
        _loading = false;
        _sessionsReady = false;
        _resumeId = null;
        _lookupWarning = null;
        _loadError = _lookupError(e, '기본 대화 내용(reviews)');
      });
      }
    }
  }

  /// 작성: 기존 개발팀
  /// 함수: _start
  /// 목적: 고른 대화(이어서 또는 새 이야기)로 시작을 요청하고, 성공하면 창을
  ///       닫으며 결과를 돌려준다.
  /// 인자: d — 서재 책 문서 필드
  ///       fresh — 새 이야기면 true
  /// 반환: 없음. 실패하면 화면 아래 안내를 띄운다
  Future<void> _start(Map<String,dynamic> d, {bool fresh = false}) async {
    if (busy || _loading || _loadError != null || (fresh && !_sessionsReady)
        || (!fresh && _resumeId == null)) {
      return;
    }
    setState(() => busy = true);
    try {
      _checkUser();
      final id = fresh ? (_pendingNewId ??= ReadingApi.id()) : _resumeId!;
      // → 로직 이동: ReadingApi.call()
      await ReadingApi.call({'action': 'start', 'reviewId': id, 'requestId': id,
        'bookId': widget.bookId, 'bookTitle': d['title'], 'author': d['author']});
      _checkUser();
      // → 로직 이동: showStoryLauncher()(결과를 돌려주며 창 닫기)
      if (mounted) Navigator.pop(context, _StoryLaunchResult(id, _lastTalkAt));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ReadingApi.error(e))));
    } finally { if (mounted) setState(() => busy = false); }
  }

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 제목, 책 정보 카드, 대화 찾기 결과(진행·오류·경고), 이어서/새
  ///       이야기 선택, 지난번 생각, 시작 버튼을 그린다. 시작 요청 중에는 창을
  ///       닫지 못한다.
  @override Widget build(BuildContext context) => PopScope(canPop: !busy, child: Padding(
      padding: EdgeInsets.only(top: 30, bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(decoration: const BoxDecoration(color: hubPaper, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            child: SafeArea(top: false, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: hubLine, borderRadius: BorderRadius.circular(5)))),
                  const SizedBox(height: 14),
                  Row(children: [const Expanded(child: Text('오늘은 어떤 이야기 할까?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: hubInk))),
                    IconButton(onPressed: busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.close, size: 20))]),
                  const Text('책을 읽으며 떠오른 생각을 들려줘', style: TextStyle(fontSize: 12, color: hubGreen)),
                  const SizedBox(height: 16),
                  _card(Row(children: [BookCover(title: _s(widget.data, 'title'), url: _s(widget.data, 'cover'), width: 40),
                    const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_s(widget.data, 'title'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, color: hubInk)),
                      const SizedBox(height: 4), Text(_s(widget.data, 'author'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: hubGreen)),
                    ]))])),
                  // 대화 찾는 중 / 읽기 오류 / 선택과 시작 버튼
                  if (_loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: hubGreen)))
                  else if (_loadError != null) ...[
                    Text(_loadError!, style: const TextStyle(color: Colors.deepOrange)),
                    TextButton(onPressed: busy ? null : () { setState(() { _loading = true; _loadError = null; }); _findLatest(); }, child: const Text('다시 불러오기')),
                  ] else ...[
                    if (_lookupWarning != null) ...[
                      Text(_lookupWarning!, style: const TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF986D35))),
                      Text(_resumeId == null ? '아직 전체 대화 목록을 확인하지 못했어요.' : '지금은 책에 처음 연결된 대화만 이어갈 수 있어요.',
                          style: const TextStyle(fontSize: 12, height: 1.5, color: hubInk)),
                      TextButton(onPressed: busy ? null : () {
                        setState(() { _loading = true; _loadError = null; });
                        _findLatest();
                      }, child: const Text('다시 불러오기')),
                    ],
                    // 이어서 / 새 이야기 선택
                    Row(children: [Expanded(child: _choice(false, _lookupWarning == null ? '이전 이야기 이어서' : '기본 대화 이어서',
                        _resumeId == null ? (_sessionsReady ? '이어갈 대화가 없어요' : '대화 목록 확인 필요') : '나누던 생각을 이어가요')),
                      const SizedBox(width: 10), Expanded(child: _choice(true, '새 이야기', _sessionsReady ? '새로운 생각을 남겨요' : '대화 연결 권한 확인 필요'))]),
                    if (!_fresh && _resumePreview != null) Padding(
                        padding: const EdgeInsets.only(top: 12), child: _card(Column(
                        crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('지난번에 나눈 생각', style: TextStyle(fontSize: 11, color: hubGreen)),
                      const SizedBox(height: 6),
                      Text(_resumePreview!, maxLines: 3, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, height: 1.5, color: hubInk)),
                      const SizedBox(height: 4),
                      const Text('그 생각, 오늘도 그대로야?', style: TextStyle(fontSize: 12, color: hubGreen)),
                    ]))),
                    const SizedBox(height: 16),
                    _button(busy ? (_fresh ? '책 소개를 확인하고 있어…' : '대화를 불러오고 있어…') : '개굴이랑 이야기 시작',
                        busy || (_fresh ? !_sessionsReady : _resumeId == null)
                            ? null : () => _start(widget.data, fresh: _fresh)),
                  ],
                ])))),
        // 창 위로 고개를 내민 개굴이
        Positioned(right: 26, top: -29, child: IgnorePointer(child: Image.asset('assets/images/frog_peek.png', width: 80, height: 40, fit: BoxFit.contain))),
      ])));

  /// 작성: 기존 개발팀
  /// 함수: _choice
  /// 목적: 선택 칸 하나(제목·부제)를 그린다. 고른 칸은 초록 테두리다.
  /// 인자: fresh — 새 이야기 칸이면 true
  ///       title — 칸 제목
  ///       subtitle — 칸 부제(쓸 수 없는 이유 포함)
  Widget _choice(bool fresh, String title, String subtitle) {
    final enabled = !busy && !_loading && (fresh ? _sessionsReady : _resumeId != null);
    return OutlinedButton(onPressed: enabled ? () => setState(() => _fresh = fresh) : null,
        style: OutlinedButton.styleFrom(backgroundColor: _fresh == fresh ? const Color(0xFFE9EFDD) : Colors.white,
            side: BorderSide(color: _fresh == fresh ? hubGreen : hubLine), padding: const EdgeInsets.all(12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 5), Text(subtitle, style: const TextStyle(fontSize: 10))]));
  }
}