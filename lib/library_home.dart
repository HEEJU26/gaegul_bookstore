import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'app_artwork.dart';
import 'book_cover.dart';
import 'bookmark_completion.dart';
import 'home_room.dart';
import 'friendship_level.dart';
import 'profile_photo.dart';

const _paper = Color(0xFFFAF7F0);
const _ink = Color(0xFF5D5746);
const _green = Color(0xFF849665);

class HomeBook {
  const HomeBook({required this.documentId, required this.title,
    required this.cover, required this.completed, required this.reviewId, this.date});
  final String documentId, title, cover, reviewId;
  final bool completed;
  final DateTime? date;
}

/// 기존 사용자 책/완성 독후감을 각각 한 번 구독합니다. 최근 도서에서 본인 도서 등록을 삭제할 수 있습니다.
class LibraryHomePage extends StatefulWidget {
  const LibraryHomePage({super.key, required this.uid, required this.queue,
    required this.active, required this.onRegister, required this.onBook,
    required this.onReview, required this.onProfile, required this.onLogin});
  final String? uid;
  final BookmarkCompletionQueue queue;
  final bool active;
  final VoidCallback onRegister, onProfile, onLogin;
  final ValueChanged<String> onBook;
  final ValueChanged<BookmarkCompletion> onReview;

  @override
  State<LibraryHomePage> createState() => _LibraryHomePageState();
}

class _LibraryHomePageState extends State<LibraryHomePage> {
  late final Stream<User?> _users = FirebaseAuth.instance.userChanges();
  Stream<QuerySnapshot<Map<String, dynamic>>>? _books, _reviews;
  @override
  void initState() { super.initState(); _subscribe(); }
  @override
  void didUpdateWidget(covariant LibraryHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) _subscribe();
  }
  void _subscribe() {
    final uid = widget.uid;
    if (uid == null) { _books = null; _reviews = null; return; }
    final user = FirebaseFirestore.instance.collection('readingUsers').doc(uid);
    _books = user.collection('books').snapshots();
    _reviews = user.collection('reviews').where('status', isEqualTo: 'completed').snapshots();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _users, initialData: FirebaseAuth.instance.currentUser,
    builder: (context, auth) {
      final signedIn = widget.uid != null && auth.data?.uid == widget.uid &&
        FirebaseAuth.instance.currentUser?.uid == widget.uid;
      if (!signedIn) return _screen(name: '방문자', signedIn: false);
      final rawName = auth.data?.displayName?.trim() ?? '';
      final name = rawName.isEmpty ? '독서 친구' : rawName;
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        key: ValueKey('home-books-${widget.uid}'), stream: _books,
        builder: (context, books) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          key: ValueKey('home-reviews-${widget.uid}'), stream: _reviews,
          builder: (context, reviews) {
            final rows = books.data?.docs.map((doc) {
              final d = doc.data();
              final date = d['completedAt'] ?? d['registeredAt'];
              return HomeBook(documentId: doc.id, title: d['title'] as String? ?? '나의 책',
                cover: d['cover'] as String? ?? '', completed: d['status'] == 'completed',
                reviewId: d['reviewId'] as String? ?? '',
                date: date is Timestamp ? date.toDate() : null);
            }).toList() ?? <HomeBook>[];
            rows.sort((a, b) {
              final order = (b.date?.millisecondsSinceEpoch ?? 0)
                .compareTo(a.date?.millisecondsSinceEpoch ?? 0);
              return order != 0 ? order : a.documentId.compareTo(b.documentId);
            });
            final saved = [...?reviews.data?.docs]..sort((a, b) {
              final at = a.data()['updatedAt'], bt = b.data()['updatedAt'];
              final order = (at is Timestamp ? at.millisecondsSinceEpoch : 0)
                .compareTo(bt is Timestamp ? bt.millisecondsSinceEpoch : 0);
              return order != 0 ? order : a.id.compareTo(b.id);
            });
            final placed = saved.where((d) => d.data()['createdAt'] != null).map((doc) {
              final d = doc.data();
              final linked = rows.where((book) => book.reviewId == doc.id).toList();
              return BookmarkCompletion(uid: widget.uid!, reviewId: doc.id,
                createdAt: d['createdAt'] as Object,
                title: d['bookTitle'] as String? ?? '나의 책',
                coverUrl: linked.length == 1 ? linked.single.cover : '');
            }).toList();
            return _screen(name: name, signedIn: true, books: rows, saved: placed,
              booksLoading: !books.hasData && !books.hasError,
              booksError: books.hasError, completedReviewCount: reviews.data?.docs.length, reviewsReady: reviews.hasData && !reviews.hasError);
          },
        ),
      );
    },
  );

  Widget _screen({required String name, required bool signedIn,
    List<HomeBook> books = const [], List<BookmarkCompletion> saved = const [],
    bool booksLoading = false, bool booksError = false, bool reviewsReady = false,
    int? completedReviewCount}) =>
    SafeArea(bottom: false, child: Stack(children: [
      Positioned.fill(child: HomeRoom(uid: signedIn ? widget.uid : null,
        books: saved, ready: reviewsReady, queue: widget.queue,
        active: widget.active, onOpen: widget.onReview)),
      Positioned(top: 10, left: 14, right: 14,
        child: HomeProfileHeader(name: name, uid: signedIn ? widget.uid : null,
          completedReviews: reviewsReady ? completedReviewCount : null,
          signedIn: signedIn, onTap: signedIn ? widget.onProfile : widget.onLogin)),
      Positioned.fill(child: HomeRecentBooks(
        uid: signedIn ? widget.uid : null, name: name, books: books,
        loading: booksLoading, hasError: booksError, queue: widget.queue,
        active: widget.active, onRegister: signedIn ? widget.onRegister : widget.onLogin,
        onBook: widget.onBook, onLogin: widget.onLogin)),
    ]));
}

class HomeProfileHeader extends StatelessWidget {
  const HomeProfileHeader({super.key, required this.name,
    required this.completedReviews, required this.signedIn, required this.onTap, this.uid});
  final String name;
  final String? uid;
  final int? completedReviews;
  final bool signedIn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stage = FriendshipLevel.fromCount(completedReviews ?? 0);
    final value = stage.position;
    if (signedIn && uid != null && completedReviews != null) {
      FriendshipVisitMemory.seed(uid!, completedReviews!);
    }
    final label = !signedIn ? '로그인하고 함께 읽어요'
      : completedReviews == null ? '기록 불러오는 중' : stage.label;
    return LayoutBuilder(builder: (context, bounds) => Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: math.min(215.0, bounds.maxWidth * .60),
          child: Material(color: const Color(0xFFFFFDFA),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30),
              side: const BorderSide(color: Color(0xFFEAE4D8))),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(12),
              child: Row(children: [
                Container(width: 48, height: 48, padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(shape: BoxShape.circle,
                    color: const Color(0xFFE9E5CF), border: Border.all(color: const Color(0xFFB2AA91))),
                  child: ProfilePhoto(uid: signedIn ? uid : null, size: 40,
                    photoUrl: signedIn ? FirebaseAuth.instance.currentUser?.photoURL : null,
                    fallback: const OptionalArtwork(paths: ['assets/images/frog_profile.png', AppArtwork.readingFrog],
                      width: 40, height: 40,
                      fallback: Icon(Icons.face_outlined, size: 32, color: _green)))),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _ink)),
                  const SizedBox(height: 3),
                  Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9, height: 1.2, color: _ink)),
                  const SizedBox(height: 8),
                  ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(
                    value: value, minHeight: 7, color: const Color(0xFF7F8D5F),
                    backgroundColor: const Color(0xFFE7E1D3))),
                ])),
              ])),
            ),
          )),
        const Spacer(),
        Padding(padding: const EdgeInsets.only(top: 9),
          child: OptionalArtwork(paths: const ['assets/images/bookshop_logo.png'],
            width: math.min(94.0, bounds.maxWidth * .30), height: 35,
            fallback: const FittedBox(fit: BoxFit.scaleDown,
              child: Text('개굴책방', style: TextStyle(fontSize: 22,
                fontWeight: FontWeight.w800, color: _green, letterSpacing: 2))))),
      ],
    ));
  }
}

class HomeRecentBooks extends StatefulWidget {
  const HomeRecentBooks({super.key, required this.uid, required this.name,
    required this.books, required this.loading, required this.hasError,
    required this.queue, required this.active, required this.onRegister,
    required this.onBook, required this.onLogin});
  final String? uid;
  final String name;
  final List<HomeBook> books;
  final bool loading, hasError, active;
  final BookmarkCompletionQueue queue;
  final VoidCallback onRegister, onLogin;
  final ValueChanged<String> onBook;
  @override
  State<HomeRecentBooks> createState() => _HomeRecentBooksState();
}

class _HomeRecentBooksState extends State<HomeRecentBooks> {
  final Set<String> _removing = <String>{};

  bool _owns(String uid) => mounted && widget.uid == uid &&
    FirebaseAuth.instance.currentUser?.uid == uid;

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _stopReading(HomeBook book) async {
    final uid = widget.uid;
    if (uid == null || !_owns(uid)) {
      _notice('로그인 상태를 확인해 주세요.');
      return;
    }
    final key = '$uid/${book.documentId}';
    if (_removing.contains(key)) return;
    setState(() => _removing.add(key));
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('『${book.title}』을\n그만 읽으시겠어요?',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _ink, fontSize: 14, height: 1.5)),
              const SizedBox(height: 10),
              const Text('등록한 책이 목록에서 삭제돼요.\n작성한 이야기는 기록보관소에 남아요.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _ink, fontSize: 11, height: 1.5)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: TextButton.styleFrom(foregroundColor: _ink),
                  child: const Text('확인'))),
                Expanded(child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: TextButton.styleFrom(foregroundColor: _ink),
                  child: const Text('취소'))),
              ]),
            ]),
          ),
        ),
      );
      if (confirmed != true || !_owns(uid)) return;
      final db = FirebaseFirestore.instance;
      final ref = db.collection('readingUsers').doc(uid)
        .collection('books').doc(book.documentId);
      // A transaction fails offline and cannot delete a newly re-registered copy.
      await db.runTransaction<void>((transaction) async {
        if (!_owns(uid)) throw StateError('account-changed');
        final current = await transaction.get(ref);
        if (!current.exists) return;
        if (current.data()?['reviewId'] != book.reviewId) {
          throw StateError('book-changed');
        }
        if (!_owns(uid)) throw StateError('account-changed');
        transaction.delete(ref);
      });
      if (_owns(uid)) _notice('책을 목록에서 삭제했어요.');
    } on FirebaseException catch (error) {
      if (_owns(uid)) {
        _notice(error.code == 'permission-denied'
          ? '삭제 권한이 없어요. Firestore의 도서 삭제 규칙을 확인해 주세요.'
          : '책을 삭제하지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.');
      }
    } catch (_) {
      if (_owns(uid)) _notice('도서 정보가 변경되었거나 삭제하지 못했어요. 목록에서 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _removing.remove(key));
    }
  }

  final _panel = DraggableScrollableController();
  double _collapsed = .10, _expanded = .39;
  bool _scheduled = false;
  @override
  void initState() { super.initState(); widget.queue.addListener(_checkQueue); _checkQueue(); }
  @override
  void didUpdateWidget(covariant HomeRecentBooks oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.queue != widget.queue) {
      oldWidget.queue.removeListener(_checkQueue);
      widget.queue.addListener(_checkQueue);
    }
    _checkQueue();
  }
  void _checkQueue() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !widget.active || widget.uid == null || !_panel.isAttached) return;
      if (widget.queue.forUser(widget.uid!).isNotEmpty) _panel.jumpTo(_collapsed);
    });
  }
  @override
  void dispose() {
    widget.queue.removeListener(_checkQueue);
    _panel.dispose();
    super.dispose();
  }
  void _toggle() {
    if (!_panel.isAttached) return;
    final target = _panel.size > _collapsed + .04 ? _collapsed : _expanded;
    if (MediaQuery.disableAnimationsOf(context)) _panel.jumpTo(target);
    else _panel.animateTo(target, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final scaler = MediaQuery.textScalerOf(context);
    final headerHeight = math.max(35.0, scaler.scale(13) * 1.3 + 16);
    final collapsedHeight = 25 + headerHeight;
    final contentHeight = widget.uid == null ? 64.0
      : widget.loading || widget.hasError || widget.books.isEmpty
        ? math.max(120.0, scaler.scale(14) * 4 + 48)
        : _bookRowHeight(bounds.maxWidth);
    final available = math.max(1.0, bounds.maxHeight);
    _collapsed = (collapsedHeight / available).clamp(.01, .90).toDouble();
    // 표지 + 상태 표시 + 그만 읽기 버튼 + 여백까지만 펼칩니다. 화면 비율로 크게 늘리지 않습니다.
    _expanded = ((collapsedHeight + 12 + contentHeight + 16) / available)
      .clamp(_collapsed, .98).toDouble();
    return DraggableScrollableSheet(controller: _panel,
      initialChildSize: _collapsed, minChildSize: _collapsed, maxChildSize: _expanded,
      snap: true,
      builder: (context, scroll) => Material(color: _paper,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          side: BorderSide(color: Color(0xFFE5DCC7))),
        clipBehavior: Clip.antiAlias,
        child: ListView(controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
            Semantics(button: true, label: '최근 도서 펼치거나 접기', onTap: _toggle,
              child: GestureDetector(key: const ValueKey('home-recent-toggle'),
                behavior: HitTestBehavior.opaque, onTap: _toggle,
                child: SizedBox(height: 25, child: Center(child: Container(width: 68, height: 4,
                  decoration: BoxDecoration(color: const Color(0xFF69665B), borderRadius: BorderRadius.circular(8))))))),
            AnimatedBuilder(animation: _panel, builder: (context, _) {
              final open = _panel.isAttached && _panel.size > _collapsed + .035;
              return SizedBox(height: headerHeight, child: Row(children: [
                Expanded(child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${widget.name}님의 ', style: const TextStyle(color: _green, fontWeight: FontWeight.w700)),
                  const TextSpan(text: '최근 도서'),
                ]), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: _ink))),
                if (open) TextButton(onPressed: widget.onRegister,
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10),
                    backgroundColor: const Color(0xFFFFFDF8), foregroundColor: _ink,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9))),
                  child: const Text('책 등록하기  ›', style: TextStyle(fontSize: 10))),
              ]));
            }),
            const SizedBox(height: 12),
            if (widget.uid == null)
              TextButton(onPressed: widget.onLogin, child: const Text('로그인하고 내 책장을 채워 보세요'))
            else if (widget.loading)
              const SizedBox(height: 120, child: Center(child: CircularProgressIndicator(color: _green)))
            else if (widget.hasError)
              const Padding(padding: EdgeInsets.all(20), child: Text('최근 도서를 불러오지 못했어요.\n연결을 확인한 뒤 다시 열어 주세요.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: _ink, height: 1.6)))
            else if (widget.books.isEmpty)
              Column(children: [const Padding(padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('아직 등록한 책이 없어요.', style: TextStyle(color: _ink))),
                TextButton(onPressed: widget.onRegister, child: const Text('첫 책 등록하기'))])
            else _books(bounds.maxWidth),
          ],
        ),
      ),
    );
  });

  double _cellWidth(double width) => ((width - 56) / 3).clamp(74.0, 118.0).toDouble();
  double _coverWidth(double width) => _cellWidth(width) * .64;
  double get _actionHeight => math.max(
    26.0, MediaQuery.textScalerOf(context).scale(10) * 1.3 + 10);
  double _bookRowHeight(double width) => _coverWidth(width) * 1.43 + 10 +
    MediaQuery.textScalerOf(context).scale(10) * 1.2 + 6 + 5 + _actionHeight * 2 + 8;

  Widget _bookAction({required String label, required bool selected,
    required VoidCallback? onPressed}) {
    return SizedBox(height: _actionHeight, child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: _ink,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        alignment: Alignment.centerLeft),
      child: Row(children: [
        Container(width: 13, height: 13,
          decoration: BoxDecoration(shape: BoxShape.circle,
            color: selected ? const Color(0xFF91A46C) : const Color(0xFFE2EBED)),
          child: Icon(Icons.check, size: 10,
            color: selected ? Colors.white : const Color(0xFFA8BCC6))),
        const SizedBox(width: 6),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, height: 1.3))),
      ]),
    ));
  }

  Widget _books(double width) {
    final cellWidth = _cellWidth(width);
    final coverWidth = _coverWidth(width);
    return SizedBox(height: _bookRowHeight(width), child: ListView.separated(
      scrollDirection: Axis.horizontal, itemCount: widget.books.length,
      separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final book = widget.books[index];
        final busy = _removing.contains('${widget.uid}/${book.documentId}');
        return SizedBox(
          key: ValueKey('${widget.uid}/${book.documentId}'),
          width: cellWidth,
          child: Column(children: [
            Tooltip(message: book.title,
              child: InkWell(
                onTap: busy ? null : () => widget.onBook(book.documentId),
                borderRadius: BorderRadius.circular(5),
                child: Column(children: [
                  BookCover(title: book.title, url: book.cover, width: coverWidth),
                  const SizedBox(height: 10),
                  Container(
                    width: coverWidth,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    decoration: BoxDecoration(
                      color: book.completed ? const Color(0xFF34372E) : Colors.white,
                      borderRadius: BorderRadius.circular(12)),
                    child: Text(book.completed ? '완독' : '읽는 중',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10, height: 1.2,
                        color: book.completed ? Colors.white : _ink))),
                ]),
              ),
            ),
            const SizedBox(height: 5),
            SizedBox(width: math.max(coverWidth, 64.0),
              child: _bookAction(label: '완독', selected: book.completed,
                onPressed: busy ? null : () => widget.onBook(book.documentId))),
            SizedBox(width: math.max(coverWidth, 64.0),
              child: _bookAction(label: busy ? '처리 중…' : '그만 읽기', selected: false,
                onPressed: busy ? null : () => _stopReading(book))),
          ]),
        );
      },
    ));
  }
}
