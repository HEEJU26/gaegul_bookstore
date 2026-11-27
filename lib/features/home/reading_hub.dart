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

const hubPaper = Color(0xFFF8F5ED);
const hubGreen = Color(0xFF566B3F);
const hubInk = Color(0xFF493D2D);
const hubLine = Color(0xFFE6DDCA);
typedef HubDoc = QueryDocumentSnapshot<Map<String, dynamic>>;
String _s(Map<String, dynamic> d, String k) => d[k] is String ? d[k] as String : '';
Widget _frog(double size) => Image.asset('assets/images/frog_reading.png', width: size, height: size, fit: BoxFit.contain);
Widget _card(Widget child, {Color color = const Color(0xFFFFFEFA)}) => Container(
    width: double.infinity, padding: const EdgeInsets.all(18), margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(color: color, border: Border.all(color: hubLine), borderRadius: BorderRadius.circular(22)), child: child);
Widget _label(String s) => Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(s,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: hubInk)));
Widget _button(String label, VoidCallback? action, {bool light = false}) => SizedBox(width: double.infinity,
    child: FilledButton(onPressed: action, style: FilledButton.styleFrom(
        backgroundColor: light ? const Color(0xFFFAF7E5) : hubGreen, foregroundColor: light ? hubGreen : Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16)), child: Text(label, textAlign: TextAlign.center)));
void _notice(BuildContext c, Object e) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(ReadingApi.error(e))));
void _review(BuildContext c, String uid, String id, String cover, {String? bookId, DateTime? previousConversationAt}) => Navigator.push(c,
    MaterialPageRoute<void>(builder: (_) => ReviewWorkspace(uid: uid, reviewId: id, initialCoverUrl: cover, bookId: bookId, previousConversationAt: previousConversationAt)));

/// The same subscriptions drive home, archive counts and the visible shelves.
class ReadingHub extends StatefulWidget {
  const ReadingHub({super.key, required this.uid, required this.archive,
    required this.onLogin, required this.onRegister, required this.onBook,
    required this.onArchive, required this.onProfile, this.onFirstRegister, this.initialArchiveStories = false});
  final String? uid;
  final bool archive, initialArchiveStories;
  final VoidCallback onLogin, onRegister, onArchive, onProfile;
  final VoidCallback? onFirstRegister;
  final ValueChanged<String> onBook;
  @override State<ReadingHub> createState() => _ReadingHubState();
}
class _ReadingHubState extends State<ReadingHub> {
  Stream<QuerySnapshot<Map<String, dynamic>>>? booksStream, reviewsStream;
  bool _openingFreeChat = false;
  String? _pendingFreeChatId;
  @override void initState() { super.initState(); _subscribe(); }
  @override void didUpdateWidget(covariant ReadingHub old) { super.didUpdateWidget(old); if (old.uid != widget.uid) _subscribe(); }
  void _subscribe() {
    final uid = widget.uid;
    _openingFreeChat = false;
    _pendingFreeChatId = null;
    if (uid == null) { booksStream = null; reviewsStream = null; return; }
    final root = FirebaseFirestore.instance.collection('readingUsers').doc(uid);
    booksStream = root.collection('books').snapshots(); reviewsStream = root.collection('reviews').snapshots();
  }
  @override Widget build(BuildContext context) {
    if (widget.uid == null) {
      return ColoredBox(color: hubPaper, child: Center(child: Padding(
        padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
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
  int _time(Map<String,dynamic> d) {
    final t = d['updatedAt'] ?? d['registeredAt'] ?? d['createdAt'];
    return t is Timestamp ? t.millisecondsSinceEpoch : 0;
  }
  Widget _home(List<HubDoc> books, List<HubDoc> reviews) {
    if (books.isEmpty) {
      return FirstBookHome(
      name: FirebaseAuth.instance.currentUser?.displayName ?? '', today: DateTime.now(),
      openingChat: _openingFreeChat,
      onRegister: widget.onFirstRegister ?? widget.onRegister,
      onRecommend: () => openRecipePot(context, uid: widget.uid!),
      onChat: () => _openFreeChat(reviews),
    );
    }
    final reading = books.where((b) => b.data()['status'] == 'reading').toList();
    final current = reading.isEmpty ? books.first : reading.first;
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim();
    final now = DateTime.now();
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
      _CurrentBook(uid: widget.uid!, book: current, onRegister: widget.onRegister,
          onOpen: () => showStoryLauncher(context, uid: widget.uid!, bookId: current.id, data: current.data())),
      const Padding(padding: EdgeInsets.only(top: 6, bottom: 10),
          child: Text('도서 추천', style: TextStyle(fontSize: 16,
              fontWeight: FontWeight.w700, color: hubInk))),
      HomeRecommendationCards(onTaste: () {
        final history = ReadingHistory.merge(
            reviews: reviews.map((d) => HistoryDocument(d.id, d.data())).toList(),
            shelf: books.map((d) => HistoryDocument(d.id, d.data())).toList());
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
            BookRecommendationPage(uid: widget.uid!, history: history)));
      }, onRecipe: () {
        openRecipePot(context, uid: widget.uid!);
      }),
      const SizedBox(height: 8),
      Row(children: [
        const Expanded(child: Text('내 책장', style: TextStyle(fontSize: 16,
            fontWeight: FontWeight.w700, color: hubInk))),
        TextButton(onPressed: widget.onArchive,
            style: TextButton.styleFrom(foregroundColor: hubGreen,
                minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            child: const Text('전체 보기 ›', style: TextStyle(fontSize: 12))),
      ]),
      _homeShelf(books),
      const SizedBox(height: 20),
      const PondStrip(), // 🪷 심심하면 나 튕겨 줄래? → 개굴이 튕기기 미니게임
    ]);
  }

  Widget _homeShelf(List<HubDoc> books) {
    // Match the archive's persistent color, spine width and three heights.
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
              onTap: () => widget.onBook(book.id)));
        },
      )),
      Semantics(label: '내 책장 전체 보기', button: true,
          child: InkWell(onTap: widget.onArchive, child: Container(height: 8,
              decoration: BoxDecoration(gradient: const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [Color(0xFFE3D1AF), Color(0xFFE3D1AF), Color(0xFFB6A47B), Color(0xFFB6A47B)],
                  stops: [0, .25, .25, 1]),
                  borderRadius: BorderRadius.circular(2), boxShadow: const [
                    BoxShadow(color: Color(0x22000000), offset: Offset(0, 3), blurRadius: 2)])))),
    ]);
  }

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
      // Retry the same ID after a failed acknowledgement; do not duplicate chats.
      final id = ongoing.isNotEmpty ? ongoing.first.id
          : (_pendingFreeChatId ??= '$freeConversationIdPrefix${ReadingApi.id()}');
      await ReadingApi.call({'action': 'start', 'reviewId': id, 'requestId': id,
        'bookTitle': freeConversationTitle, 'author': ''});
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      _pendingFreeChatId = null;
      await Navigator.push<void>(context, MaterialPageRoute<void>(builder: (_) =>
          ReviewWorkspace(uid: uid, reviewId: id)));
    } catch (e) {
      if (mounted && FirebaseAuth.instance.currentUser?.uid == uid) _notice(context, e);
    } finally {
      if (mounted && widget.uid == uid) setState(() => _openingFreeChat = false);
    }
  }
  Widget _archive(List<HubDoc> books, List<HubDoc> reviews) => ArchiveDashboard(
    key: ValueKey('archive-${widget.uid}'), uid: widget.uid!, books: books, reviews: reviews,
    initialStories: widget.initialArchiveStories,
    onOpenBook: widget.onBook, onRegister: widget.onRegister,
    onOpenReview: (id, cover, bookId) => _review(context, widget.uid!, id, cover, bookId: bookId),
    onTalkBook: (id, data) => showStoryLauncher(context, uid: widget.uid!, bookId: id, data: data),
  );
}

class _CurrentBook extends StatelessWidget {
  const _CurrentBook({required this.uid, required this.book, required this.onOpen, required this.onRegister});
  final String uid;
  final HubDoc book;
  final VoidCallback onOpen, onRegister;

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

  @override
  Widget build(BuildContext context) {
    final data = book.data();
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Stack(
      // Reserve room for the head so it never covers the greeting above.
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

DocumentReference<Map<String,dynamic>> _notes(String uid, String id) => FirebaseFirestore.instance
    .collection('readingUsers').doc(uid).collection('bookNotes').doc(id);
class HubBookDetail extends StatefulWidget {
  const HubBookDetail({super.key, required this.uid, required this.bookId});
  final String uid, bookId;
  @override State<HubBookDetail> createState() => _HubBookDetailState();
}
class _HubBookDetailState extends State<HubBookDetail> {
  bool busy = false;
  late final bookRef = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid).collection('books').doc(widget.bookId);
  late final bookStream = bookRef.snapshots();
  late final reviewsStream = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid).collection('reviews').snapshots();
  String? _pendingNewId;
  Future<void> _start(Map<String,dynamic> d, {bool fresh = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final id = fresh ? (_pendingNewId ??= ReadingApi.id()) : _s(d, 'reviewId');
      if (id.isEmpty || FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('책 연결 정보를 확인해 주세요.');
      await ReadingApi.call({'action': 'start', 'reviewId': id, 'requestId': id,
        'bookId': widget.bookId, 'bookTitle': d['title'], 'author': d['author']});
      if (mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid) {
        _pendingNewId = null;
        _review(context, widget.uid, id, _s(d, 'cover'), bookId: widget.bookId);
      }
    } catch (e) { if (mounted) _notice(context,e); }
    finally { if (mounted) setState(() => busy = false); }
  }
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
      if (value == 'complete') { await ShelfRepository().complete(widget.uid, widget.bookId); }
      else { await bookRef.delete(); if (mounted) Navigator.pop(context); }
    } catch (e) { if (mounted) _notice(context,e); }
    finally { if (mounted) setState(() => busy = false); }
  }
  // 다 읽음 → 다시 읽는 중으로
  Future<void> _setReading() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) throw StateError('로그인 계정이 바뀌었어요.');
      await bookRef.update({'status': 'reading', 'updatedAt': FieldValue.serverTimestamp()});
    } catch (e) { if (mounted) _notice(context, e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  // A. 상태 스위치: 📖 읽는 중 ↔ 🎉 다 읽음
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

  // E. 독서 타임라인 한 줄
  String _date(Map<String, dynamic> r) {
    final t = r['updatedAt'] ?? r['createdAt'];
    if (t is! Timestamp) return '';
    final d = t.toDate().toLocal();
    final now = DateTime.now();
    final today = d.year == now.year && d.month == now.month && d.day == now.day;
    return '${d.month}월 ${d.day}일${today ? ' · 오늘' : ''}';
  }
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
                onTap: busy ? null : () => _review(context, widget.uid, r.id, cover, bookId: widget.bookId),
                child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 12, 12), child: Row(children: [
                  Expanded(child: Text(title.isEmpty ? '나누던 이야기' : title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, height: 1.4, color: hubInk))),
                  const Icon(Icons.chevron_right, size: 18, color: Color(0xFFB0A898)),
                ])))),
      ]))),
    ]));
  }

  @override Widget build(BuildContext context) => Scaffold(backgroundColor: hubPaper,
      appBar: AppBar(backgroundColor: hubPaper, surfaceTintColor: Colors.transparent, title: const Text('책장', style: TextStyle(fontSize: 16))),
      body: StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: bookStream, builder: (context,snap) {
        if (snap.hasError) return const Center(child: Text('책 정보를 불러오지 못했어요.'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final d = snap.data!.data();
        if (d == null) return const Center(child: Text('책장에 없는 책이에요.'));
        final completed = d['status'] == 'completed';
        return ListView(padding: const EdgeInsets.fromLTRB(22, 10, 22, 30), children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [BookCover(title: _s(d,'title'), url: _s(d,'cover'), width: 80),
            const SizedBox(width: 18), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 4), Text(_s(d,'title'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: hubInk)),
              const SizedBox(height: 8), Text('${_s(d,'author')} · ${_s(d,'publisher')}', style: const TextStyle(fontSize: 12, color: hubInk)),
            ]))]),
          const SizedBox(height: 18),
          _statusSwitch(completed),
          const SizedBox(height: 12),
          _button(busy ? '준비하고 있어요…' : '이 책으로 이어서 이야기하기', busy ? null : () => showStoryLauncher(context, uid: widget.uid, bookId: widget.bookId, data: d)),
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
class _Predictions extends StatefulWidget {
  const _Predictions({required this.uid, required this.bookId});
  final String uid, bookId;
  @override State<_Predictions> createState() => _PredictionsState();
}
class _PredictionsState extends State<_Predictions> {
  bool busy = false;
  late final stream = _notes(widget.uid,widget.bookId).collection('predictions').orderBy('createdAt').snapshots();
  Future<void> _add() async {
    final input = TextEditingController();
    final text = await showDialog<String>(context: context, builder: (c) => AlertDialog(title: const Text('다음 이야기를 예상해 볼까?'),
        content: TextField(controller: input, maxLength: 500, minLines: 2, maxLines: 5, decoration: const InputDecoration(hintText: '앞으로 어떤 일이 일어날 것 같아?')),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('취소')),
          TextButton(onPressed: () { if (input.text.trim().isNotEmpty) Navigator.pop(c,input.text.trim()); }, child: const Text('저장'))]));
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

class _StoryLaunchResult {
  const _StoryLaunchResult(this.reviewId, this.previousConversationAt);
  final String reviewId;
  final DateTime? previousConversationAt;
}

Future<void> showStoryLauncher(BuildContext context, {required String uid, required String bookId, required Map<String, dynamic> data}) async {
  final result = await showModalBottomSheet<_StoryLaunchResult>(context: context, isScrollControlled: true,
      backgroundColor: Colors.transparent, useSafeArea: true,
      builder: (_) => _StoryLauncher(uid: uid, bookId: bookId, data: data));
  if (result != null && context.mounted && FirebaseAuth.instance.currentUser?.uid == uid) {
    _review(context, uid, result.reviewId, _s(data, 'cover'), bookId: bookId,
        previousConversationAt: result.previousConversationAt);
  }
}
class _StoryLauncher extends StatefulWidget {
  const _StoryLauncher({required this.uid, required this.bookId, required this.data});
  final String uid, bookId;
  final Map<String, dynamic> data;
  @override State<_StoryLauncher> createState() => _StoryLauncherState();
}
class _StoryLauncherState extends State<_StoryLauncher> {
  bool busy = false, _loading = true, _fresh = false;
  bool _sessionsReady = false;
  String? _resumeId, _loadError, _lookupWarning, _pendingNewId, _resumePreview;
  DateTime? _lastTalkAt;
  @override void initState() { super.initState(); _findLatest(); }
  void _checkUser() {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      throw StateError('로그인 계정이 바뀌었어요. 창을 닫고 다시 로그인해 주세요.');
    }
  }
  String _lookupError(Object error, String target) {
    if (error is FirebaseException && error.code == 'permission-denied') {
      return target.contains('bookNotes/sessions')
          ? '$target 읽기 권한이 없어요. 안내된 대화 연결용 규칙을 게시한 뒤 다시 불러와 주세요.'
          : '$target 읽기 권한이 없어요. 기존 reviews 규칙과 로그인 상태를 확인해 주세요.';
    }
    return ReadingApi.error(error);
  }
  Future<void> _findLatest() async {
    try {
      _checkUser();
      final root = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid);
      // The book's original review does not depend on the optional session links.
      // Keep that conversation available if the extra path has not been enabled yet.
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
          break; // active is already sorted newest first.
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
  Future<void> _start(Map<String,dynamic> d, {bool fresh = false}) async {
    if (busy || _loading || _loadError != null || (fresh && !_sessionsReady)
        || (!fresh && _resumeId == null)) {
      return;
    }
    setState(() => busy = true);
    try {
      _checkUser();
      final id = fresh ? (_pendingNewId ??= ReadingApi.id()) : _resumeId!;
      await ReadingApi.call({'action': 'start', 'reviewId': id, 'requestId': id,
        'bookId': widget.bookId, 'bookTitle': d['title'], 'author': d['author']});
      _checkUser();
      if (mounted) Navigator.pop(context, _StoryLaunchResult(id, _lastTalkAt));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ReadingApi.error(e))));
    } finally { if (mounted) setState(() => busy = false); }
  }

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
        Positioned(right: 26, top: -29, child: IgnorePointer(child: Image.asset('assets/images/frog_peek.png', width: 80, height: 40, fit: BoxFit.contain))),
      ])));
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