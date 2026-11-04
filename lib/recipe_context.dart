import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'kakao_book_api.dart';

String _text(Object? value) => value is String ? value.trim() : '';
DateTime? _completedAt(Object? value) => value is Timestamp ? value.toDate()
    : value is DateTime ? value : null;

/// Only confirmed completions count as read books. Registration and story edits
/// cannot move an unread book into the three most recently finished books.
List<ShelfBook> recentRecipeBooks(List<Map<String, dynamic>> documents) {
  final rows = documents.where((d) => d['status'] == 'completed' &&
    _text(d['title']).isNotEmpty && _completedAt(d['completedAt']) != null).toList()
    ..sort((a, b) {
      final time = _completedAt(b['completedAt'])!.compareTo(_completedAt(a['completedAt'])!);
      if (time != 0) return time;
      return '${_text(a['bookId'])}/${_text(a['title'])}/${_text(a['author'])}'
        .compareTo('${_text(b['bookId'])}/${_text(b['title'])}/${_text(b['author'])}');
    });
  final seen = <String>{};
  return List.unmodifiable(rows.map((d) => ShelfBook(
    id: _text(d['bookId']), title: _text(d['title']), author: _text(d['author']),
    cover: _text(d['cover']), publisher: _text(d['publisher'])))
    .where((book) => seen.add(book.documentId)).take(3));
}

class RecipeContext {
  const RecipeContext({this.recentBooks = const [], this.booksLoaded = true,
    this.profileGenres = const [], this.profileTopics = const [], this.notices = const []});
  final List<ShelfBook> recentBooks;
  final bool booksLoaded;
  final List<String> profileGenres, profileTopics, notices;

  bool get hasPersonalIngredients => profileGenres.isNotEmpty || profileTopics.isNotEmpty;

  /// Null means the default three; an empty set intentionally selects no books.
  List<ShelfBook> selectedRecentBooks(Set<String>? documentIds) => List.unmodifiable(
    recentBooks.take(3).where((book) => documentIds == null || documentIds.contains(book.documentId)));

  Map<String, Set<String>> get initialChoices {
    const genres = {
      '소설': 'genre_novel', '추리': 'genre_novel', '시': 'genre_essay', '에세이': 'genre_essay',
      '인문': 'genre_humanities', '철학': 'genre_humanities',
      '심리': 'genre_psychology', '자기계발': 'genre_psychology',
      '사회과학': 'genre_society', '역사': 'genre_society', '경제': 'genre_society',
      '과학': 'genre_science',
    };
    final selectedGenres = profileGenres.map((v) => genres[v]).whereType<String>().toSet().take(2).toSet();
    final rest = profileTopics.contains('위로와 공감');
    final growth = profileTopics.contains('도전과 성장');
    final curiosity = profileTopics.contains('새로운 지식');
    return {
      'genre': selectedGenres.isEmpty ? {'genre_novel'} : selectedGenres,
      'tone': {rest ? 'tone_healing' : growth ? 'tone_moving' : 'tone_deep'},
      'goal': {rest ? 'goal_comfort' : growth ? 'goal_growth' : curiosity ? 'goal_knowledge' : 'goal_hobby'},
    };
  }
}

class RecipeContextStore {
  static void _owner(String uid) {
    if (FirebaseAuth.instance.currentUser?.uid != uid) throw StateError('다시 로그인한 후 열어 주세요.');
  }

  static Future<RecipeContext> load(String uid) async {
    _owner(uid);
    final db = FirebaseFirestore.instance;
    final root = db.collection('readingUsers').doc(uid);
    final notices = <String>[];
    var booksLoaded = true;
    Future<List<Map<String, dynamic>>> readBooks() async {
      try {
        // One equality filter avoids a new composite-index requirement.
        // Sort by completedAt locally before selecting the newest three.
        final result = await root.collection('books').where('status', isEqualTo: 'completed')
          .get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
        return result.docs.map((d) => d.data()).toList();
      } catch (_) {
        booksLoaded = false;
        notices.add('최근 읽은 책을 불러오지 못했어. 다시 불러와 줘.');
        return [];
      }
    }
    Future<Map<String, dynamic>> readProfile() async {
      try {
        final profile = await db.collection('readingProfiles').doc(uid)
          .get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
        return profile.data() ?? {};
      } catch (_) { notices.add('가입할 때 고른 취향을 불러오지 못했어. 직접 골라도 괜찮아.'); return {}; }
    }
    final results = await Future.wait<Object>([
      readBooks(),
      readProfile(),
    ]);
    _owner(uid);
    final profile = results[1] as Map<String, dynamic>;
    List<String> strings(Object? value) => value is List ? value.whereType<String>().toList() : [];
    return RecipeContext(
      recentBooks: recentRecipeBooks(results[0] as List<Map<String, dynamic>>),
      booksLoaded: booksLoaded,
      profileGenres: strings(profile['genres']), profileTopics: strings(profile['topics']),
      notices: List.unmodifiable(notices),
    );
  }
}
