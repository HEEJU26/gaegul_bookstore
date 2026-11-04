import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'bookmark_completion.dart';
import 'bookshelf_geometry.dart';

/// Firestore는 저장한 독후감을 읽기만 합니다. 애니메이션은 문서를 쓰지 않습니다.
class BookmarkShelfScene extends StatefulWidget {
  const BookmarkShelfScene({super.key, required this.uid, required this.queue,
    required this.active, required this.foreground, required this.onOpen});
  final String? uid;
  final BookmarkCompletionQueue queue;
  final bool active;
  final Widget foreground;
  final ValueChanged<BookmarkCompletion> onOpen;
  @override
  State<BookmarkShelfScene> createState() => _BookmarkShelfSceneState();
}

class _BookmarkShelfSceneState extends State<BookmarkShelfScene> {
  Stream<QuerySnapshot<Map<String, dynamic>>>? _stream;
  @override
  void initState() { super.initState(); _subscribe(); }
  @override
  void didUpdateWidget(covariant BookmarkShelfScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) _subscribe();
  }
  void _subscribe() {
    _stream = widget.uid == null ? null : FirebaseFirestore.instance
      .collection('readingUsers').doc(widget.uid).collection('reviews')
      .where('status', isEqualTo: 'completed').snapshots();
  }
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    key: ValueKey(widget.uid), stream: _stream,
    builder: (context, snap) {
      final docs = [...?snap.data?.docs];
      docs.sort((a, b) {
        final at = a.data()['updatedAt'], bt = b.data()['updatedAt'];
        final order = (at is Timestamp ? at.millisecondsSinceEpoch : 0)
          .compareTo(bt is Timestamp ? bt.millisecondsSinceEpoch : 0);
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
      final books = docs.where((d) => d.data()['createdAt'] != null).map((doc) {
        final d = doc.data();
        return BookmarkCompletion(uid: widget.uid!, reviewId: doc.id,
          createdAt: d['createdAt'] as Object, title: d['bookTitle'] as String? ?? '나의 책');
      }).toList();
      return BookmarkShelfView(uid: widget.uid, books: books, queue: widget.queue,
        ready: snap.hasData && !snap.hasError, active: widget.active,
        foreground: widget.foreground, onOpen: widget.onOpen);
    });
}

/// 실제 배경 책장과 같은 좌표에서 책이 날아 들어가고, 저장된 책등은 남습니다.
class BookmarkShelfView extends StatefulWidget {
  const BookmarkShelfView({super.key, required this.uid, required this.books,
    required this.queue, required this.ready, required this.active,
    required this.foreground, required this.onOpen, this.shelfBounds,
    this.flightOrigin, this.notificationTop});
  final Rect? shelfBounds;
  final Offset? flightOrigin;
  final double? notificationTop;
  final String? uid;
  final List<BookmarkCompletion> books;
  final BookmarkCompletionQueue queue;
  final bool ready, active;
  final Widget foreground;
  final ValueChanged<BookmarkCompletion> onOpen;
  @override
  State<BookmarkShelfView> createState() => _BookmarkShelfViewState();
}

class _BookmarkShelfViewState extends State<BookmarkShelfView> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1900))..addStatusListener(_status);
  BookmarkCompletion? _current;
  bool _scheduled = false;
  static const _art = AssetImage('assets/images/bookshelf.png');
  ImageStream? _artStream;
  ImageStreamListener? _artListener;
  Size _artSize = BookshelfGeometry.fallbackSize;
  bool _artReady = false, _artFailed = false;
  @override
  void initState() {
    super.initState();
    widget.queue.addListener(_schedule);
  }
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveArtwork();
    _schedule();
  }
  void _resolveArtwork() {
    final next = _art.resolve(createLocalImageConfiguration(context));
    if (_artStream?.key == next.key) return;
    if (_artStream != null && _artListener != null) _artStream!.removeListener(_artListener!);
    _artStream = next;
    _artListener ??= ImageStreamListener((info, synchronousCall) {
      final size = Size(info.image.width.toDouble(), info.image.height.toDouble());
      info.dispose();
      if (!mounted) return;
      setState(() { _artSize = size; _artReady = true; _artFailed = false; });
      _schedule();
    }, onError: (Object error, StackTrace? stack) {
      if (!mounted) return;
      setState(() { _artSize = BookshelfGeometry.fallbackSize; _artReady = true; _artFailed = true; });
      _schedule();
    });
    next.addListener(_artListener!);
  }
  @override
  void didUpdateWidget(covariant BookmarkShelfView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.queue != widget.queue) {
      oldWidget.queue.removeListener(_schedule);
      widget.queue.addListener(_schedule);
    }
    if (oldWidget.uid != widget.uid) {
      _motion.stop();
      _current = null;
    }
    _schedule();
  }
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      _sync();
    });
  }
  bool _exists(BookmarkCompletion book) => widget.books.any((b) => b.sameRecord(book));
  void _sync() {
    if (!widget.active || !widget.ready || !_artReady || widget.uid == null) {
      _motion.stop();
      return;
    }
    final pending = widget.queue.forUser(widget.uid!);
    if (_current != null && (!_exists(_current!) ||
        !pending.any((b) => b.sameRecord(_current!)))) {
      _motion.stop();
      setState(() => _current = null);
    }
    if (_current == null) {
      final available = pending.where(_exists);
      if (available.isEmpty) return;
      setState(() => _current = available.first);
      _motion.value = 0;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _finish();
    } else if (!_motion.isAnimating) {
      _motion.forward();
    }
  }
  void _status(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) _finish();
  }
  void _finish() {
    final done = _current;
    if (done == null) return;
    _motion.stop();
    setState(() => _current = null);
    widget.queue.consume(done);
  }
  @override
  void dispose() {
    widget.queue.removeListener(_schedule);
    if (_artStream != null && _artListener != null) _artStream!.removeListener(_artListener!);
    _motion.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final w = bounds.maxWidth, h = bounds.maxHeight;
    final frame = widget.shelfBounds ?? Rect.fromLTWH(w * .02, h * .33, w * .43, h * .32);
    final shelf = BookshelfGeometry.picture(frame, _artSize);
    final visible = widget.books.length <= BookshelfGeometry.capacity ? [...widget.books]
      : widget.books.sublist(widget.books.length - BookshelfGeometry.capacity);
    if (_current != null && !visible.any((b) => b.sameRecord(_current!)) && _exists(_current!)) {
      if (visible.length == BookshelfGeometry.capacity) visible.removeAt(0);
      visible.add(_current!);
    }
    Rect slot(int index) => BookshelfGeometry.slot(shelf, index);
    final waiting = widget.uid == null ? <BookmarkCompletion>[] : widget.queue.forUser(widget.uid!);
    return AnimatedBuilder(animation: _motion, builder: (context, _) {
      final current = _current;
      final targetIndex = current == null ? -1 : visible.indexWhere((b) => b.sameRecord(current));
      final progress = Curves.easeInOutCubic.transform(
        const Interval(.18, .84).transform(_motion.value));
      Rect? flying;
      if (targetIndex >= 0) {
        final target = slot(targetIndex);
        final start = Rect.fromCenter(center: widget.flightOrigin ?? Offset(w * .58, h * .48),
          width: math.min(82.0, w * .24), height: math.min(116.0, h * .25));
        flying = Rect.lerp(start, target, progress)!
          .translate(0, -math.sin(progress * math.pi) * h * .10);
      }
      return Stack(children: [
        Positioned.fromRect(rect: shelf,
          child: _artFailed ? const CustomPaint(painter: _ShelfFallback())
            : Image(image: _art, fit: BoxFit.contain, filterQuality: FilterQuality.high,
                excludeFromSemantics: true, errorBuilder: (_, __, ___) =>
                  const CustomPaint(painter: _ShelfFallback()))),
        for (var i = 0; i < visible.length; i++)
          if (_artReady && !waiting.any((event) => event.sameRecord(visible[i])))
            Positioned.fromRect(key: ValueKey('shelf-book-${visible[i].reviewId}'),
              rect: slot(i), child: Tooltip(message: visible[i].title,
              child: Semantics(button: true, label: visible[i].title + ' 독후감 열기',
                child: GestureDetector(onTap: () => widget.onOpen(visible[i]),
                  child: _BookSpine(book: visible[i]))))),
        Positioned.fill(child: IgnorePointer(child: widget.foreground)),
        if (current != null && flying != null) ...[
          Positioned.fromRect(rect: flying, child: IgnorePointer(
            child: Transform.rotate(angle: -.12 * (1 - progress),
              child: Stack(fit: StackFit.expand, children: [
                Opacity(opacity: (1 - progress * 1.3).clamp(0.0, 1.0).toDouble(),
                  child: _FlyingCover(book: current)),
                Opacity(opacity: (progress * 1.6).clamp(0.0, 1.0).toDouble(),
                  child: _BookSpine(book: current)),
              ])))),
          Positioned(top: widget.notificationTop ?? h * .09, left: 22, right: 22,
            child: Semantics(liveRegion: true, child: Material(color: const Color(0xFFFFFDF6),
              borderRadius: BorderRadius.circular(16), child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 6, 8), child: Row(children: [
                  const Icon(Icons.auto_awesome, color: Color(0xFF98AA7D), size: 19),
                  const SizedBox(width: 8),
                  Expanded(child: Text('「${current.title}」을 책장에 꽂았어요',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF6B553F), height: 1.5))),
                  IconButton(onPressed: _finish, tooltip: '애니메이션 건너뛰기',
                    icon: const Icon(Icons.close, size: 16)),
                ]))))),
        ],
      ]);
    });
  });
}

Color _bookColor(String id) {
  const colors = [Color(0xFF9FAC80), Color(0xFFC99D8C), Color(0xFF99B2B5),
    Color(0xFFD0B97D), Color(0xFFB7A4BE), Color(0xFFB1BE9D)];
  final hash = id.runes.fold<int>(0, (sum, rune) => (sum + rune) % colors.length);
  return colors[hash];
}

/// 작은 책등에는 글자를 억지로 축소하지 않습니다. 제목은 툴팁/접근성으로 읽습니다.
class _BookSpine extends StatelessWidget {
  const _BookSpine({required this.book});
  final BookmarkCompletion book;
  @override
  Widget build(BuildContext context) => ClipRect(child: CustomPaint(
    painter: _SpinePainter(_bookColor(book.reviewId))));
}

class _SpinePainter extends CustomPainter {
  const _SpinePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final round = RRect.fromRectAndRadius(rect.deflate(.35), const Radius.circular(1.8));
    canvas.drawRRect(round, Paint()..shader = LinearGradient(colors: [
      Color.lerp(color, Colors.black, .15)!, color, Color.lerp(color, Colors.white, .14)!,
    ]).createShader(rect));
    canvas.drawRRect(round, Paint()..color = const Color(0xFF76654E).withValues(alpha: .6)
      ..style = PaintingStyle.stroke..strokeWidth = .6);
    final accent = Paint()..color = const Color(0xFFF7EDCA).withValues(alpha: .78)..strokeWidth = .8;
    for (final y in [.13, .84]) {
      canvas.drawLine(Offset(size.width * .22, size.height * y),
        Offset(size.width * .78, size.height * y), accent);
    }
    canvas.drawCircle(Offset(size.width * .5, size.height * .47), size.width * .11, accent);
  }
  @override
  bool shouldRepaint(covariant _SpinePainter oldDelegate) => oldDelegate.color != color;
}

class _FlyingCover extends StatelessWidget {
  const _FlyingCover({required this.book});
  final BookmarkCompletion book;
  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: BorderRadius.circular(4),
    child: book.coverUrl.isEmpty ? _BookSpine(book: book)
      : Image.network(book.coverUrl.replaceFirst('http://', 'https://'),
        fit: BoxFit.contain, excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => _BookSpine(book: book)));
}

class _ShelfFallback extends CustomPainter {
  const _ShelfFallback();
  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(Rect.fromLTWH(size.width * .09, size.height * .23,
      size.width * .79, size.height * .72), Radius.circular(size.width * .13));
    canvas.drawRRect(frame, Paint()..color = const Color(0xFFD6B48A));
    canvas.drawRRect(frame, Paint()..color = const Color(0xFFA78560)
      ..strokeWidth = 2..style = PaintingStyle.stroke);
    final picture = Offset.zero & size;
    for (var row = 0; row < 3; row++) {
      final opening = BookshelfGeometry.opening(picture, row);
      canvas.drawRect(opening, Paint()..color = const Color(0xFFAB8B63));
      canvas.drawRect(Rect.fromLTWH(opening.left - 3, opening.bottom,
        opening.width + 6, size.height * .022), Paint()..color = const Color(0xFFEBD6B4));
    }
  }
  @override
  bool shouldRepaint(covariant _ShelfFallback oldDelegate) => false;
}
