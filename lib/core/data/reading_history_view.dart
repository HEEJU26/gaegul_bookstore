import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'reading_history.dart';
import 'firestore_paths.dart';
import '../../features/story/daily_entry_repository.dart';

/// 작성: 기존 개발팀
/// 클래스: ReadingHistoryState
/// 목적: `ReadingHistoryView`가 화면에 넘기는 독서 기록과 읽기 상태.
class ReadingHistoryState {
  /// 작성: 기존 개발팀
  /// 함수: ReadingHistoryState
  /// 목적: 읽기 상태 값을 만든다.
  /// 인자: history — 지금까지 읽은 기록(읽는 중이면 일부일 수 있다)
  ///       reviewsLoading — 이야기를 아직 받지 못했으면 true
  ///       booksLoading — 서재 책을 아직 받지 못했으면 true
  ///       reviewsError — 이야기 읽기 오류. 없으면 null
  ///       booksError — 서재 책 읽기 오류. 없으면 null
  const ReadingHistoryState({required this.history, this.reviewsLoading = false,
    this.booksLoading = false, this.reviewsError, this.booksError});
  final ReadingHistory history;
  final bool reviewsLoading, booksLoading;
  final Object? reviewsError, booksError;
  /// 작성: 기존 개발팀
  /// 함수: loading
  /// 목적: 둘 중 하나라도 아직 받는 중인지 알려 준다.
  bool get loading => reviewsLoading || booksLoading;
  /// 작성: 기존 개발팀
  /// 함수: hasError
  /// 목적: 둘 중 하나라도 읽기 오류가 있는지 알려 준다.
  bool get hasError => reviewsError != null || booksError != null;
}

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 16:22 · 박건준
/// 클래스: ReadingHistoryView
/// 목적: 한 사용자의 서재 책과 이야기를 실시간으로 받아 `ReadingHistory`로
///       이어 붙여 화면에 넘긴다.
///       - 읽는 경로: `users/{uid}/books`, `users/{uid}/reviews`
///       - 두 모음을 각각 한 번씩만 구독하고 메모리에서 연결한다. Firestore
///         필드·규칙 변경이나 추가 패키지가 필요 없다
class ReadingHistoryView extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 함수: ReadingHistoryView
  /// 목적: 기록 구독 위젯을 만든다.
  /// 인자: uid — 기록을 읽을 사용자 id
  ///       builder — 읽기 상태가 바뀔 때마다 화면을 그리는 함수
  const ReadingHistoryView({super.key, required this.uid, required this.builder});
  final String uid;
  final Widget Function(BuildContext, ReadingHistoryState) builder;
  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 구독을 가진 `_ReadingHistoryViewState`를 만든다.
  @override
  State<ReadingHistoryView> createState() => _ReadingHistoryViewState();
}

/// 작성: 기존 개발팀
/// 클래스: _ReadingHistoryViewState
/// 목적: 사용자 id가 바뀌면 구독을 새로 만든다.
class _ReadingHistoryViewState extends State<ReadingHistoryView> {
  /// 이야기·서재 책 모음의 실시간 구독
  late Stream<QuerySnapshot<Map<String, dynamic>>> _reviews, _books;
  /// 작성: 기존 개발팀
  /// 함수: initState
  /// 목적: 처음 만들 때 구독을 시작한다.
  @override
  void initState() { super.initState(); _subscribe(); }
  /// 작성: 기존 개발팀
  /// 함수: didUpdateWidget
  /// 목적: 사용자 id가 바뀌었을 때만 구독을 새로 만든다.
  /// 인자: oldWidget — 이전 위젯
  @override
  void didUpdateWidget(covariant ReadingHistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uid != oldWidget.uid) _subscribe();
  }
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _subscribe
  /// 목적: `users/{uid}`의 `reviews`, `books` 모음 구독을 만든다.
  void _subscribe() {
    _reviews = FirestorePaths.userCollection(widget.uid, FirestorePaths.dailyEntries).snapshots();
    _books = FirestorePaths.userCollection(widget.uid, FirestorePaths.books).snapshots();
  }
  /// 작성: 기존 개발팀
  /// 함수: _documents
  /// 목적: 받은 문서들을 `HistoryDocument`로 옮기고 정렬 시각을 정한다.
  ///       책은 완독 시각(없으면 등록 시각), 이야기는 수정 시각(없으면 생성
  ///       시각)을 쓴다.
  /// 인자: snap — 받은 결과. 아직 없으면 null
  ///       books — 서재 책 모음이면 true
  /// 반환: 문서 목록. 결과가 없으면 빈 목록
  List<HistoryDocument> _documents(QuerySnapshot<Map<String, dynamic>>? snap, {required bool books}) =>
    snap?.docs.map((doc) {
      final d = doc.data();
      final date = books ? (d['completedAt'] ?? d['registeredAt']) : (d['updatedAt'] ?? d['createdAt']);
      return HistoryDocument(doc.id, d, updatedAt: date is Timestamp ? date.toDate() : null);
    }).toList() ?? [];

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: build
  /// 목적: 두 구독을 겹쳐 받아 기록을 만들고 `builder`로 그린다. 로그인 계정이
  ///       이 사용자가 아니면 빈 기록으로 그린다.
  @override
  Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return widget.builder(context, const ReadingHistoryState(history: ReadingHistory()));
    }
    // 바깥: 이야기 구독, 안쪽: 서재 책 구독
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      key: ValueKey('reviews-${widget.uid}'), stream: _reviews,
      builder: (context, reviews) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        key: ValueKey('books-${widget.uid}'), stream: _books,
        builder: (context, books) => widget.builder(context, ReadingHistoryState(
          history: ReadingHistory.merge(
            reviews: _documents(reviews.data, books: false)
              .map((doc) => HistoryDocument(doc.id, dailyEntryAsStory(doc.data), updatedAt: doc.updatedAt)).toList(),
            shelf: _documents(books.data, books: true)),
          reviewsLoading: !reviews.hasData && !reviews.hasError,
          booksLoading: !books.hasData && !books.hasError,
          reviewsError: reviews.error, booksError: books.error,
        )),
      ),
    );
  }
}
