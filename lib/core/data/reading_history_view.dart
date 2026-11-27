import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'reading_history.dart';

class ReadingHistoryState {
  const ReadingHistoryState({required this.history, this.reviewsLoading = false,
    this.booksLoading = false, this.reviewsError, this.booksError});
  final ReadingHistory history;
  final bool reviewsLoading, booksLoading;
  final Object? reviewsError, booksError;
  bool get loading => reviewsLoading || booksLoading;
  bool get hasError => reviewsError != null || booksError != null;
}

/// books와 reviews를 각각 한 번 구독하고 메모리에서 연결합니다.
/// Firestore 필드/규칙 변경이나 추가 패키지가 필요하지 않습니다.
class ReadingHistoryView extends StatefulWidget {
  const ReadingHistoryView({super.key, required this.uid, required this.builder});
  final String uid;
  final Widget Function(BuildContext, ReadingHistoryState) builder;
  @override
  State<ReadingHistoryView> createState() => _ReadingHistoryViewState();
}

class _ReadingHistoryViewState extends State<ReadingHistoryView> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _reviews, _books;
  @override
  void initState() { super.initState(); _subscribe(); }
  @override
  void didUpdateWidget(covariant ReadingHistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uid != oldWidget.uid) _subscribe();
  }
  void _subscribe() {
    final root = FirebaseFirestore.instance.collection('readingUsers').doc(widget.uid);
    _reviews = root.collection('reviews').snapshots();
    _books = root.collection('books').snapshots();
  }
  List<HistoryDocument> _documents(QuerySnapshot<Map<String, dynamic>>? snap, {required bool books}) =>
    snap?.docs.map((doc) {
      final d = doc.data();
      final date = books ? (d['completedAt'] ?? d['registeredAt']) : (d['updatedAt'] ?? d['createdAt']);
      return HistoryDocument(doc.id, d, updatedAt: date is Timestamp ? date.toDate() : null);
    }).toList() ?? [];

  @override
  Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return widget.builder(context, const ReadingHistoryState(history: ReadingHistory()));
    }
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      key: ValueKey('reviews-${widget.uid}'), stream: _reviews,
      builder: (context, reviews) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        key: ValueKey('books-${widget.uid}'), stream: _books,
        builder: (context, books) => widget.builder(context, ReadingHistoryState(
          history: ReadingHistory.merge(
            reviews: _documents(reviews.data, books: false), shelf: _documents(books.data, books: true)),
          reviewsLoading: !reviews.hasData && !reviews.hasError,
          booksLoading: !books.hasData && !books.hasError,
          reviewsError: reviews.error, booksError: books.error,
        )),
      ),
    );
  }
}
