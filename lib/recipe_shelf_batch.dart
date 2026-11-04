import 'kakao_book_api.dart';

class RecipeShelfBook {
  const RecipeShelfBook({required this.book, this.ingredients = const [], this.addedNow = false});
  final ShelfBook book;
  final List<String> ingredients;
  final bool addedNow;
  RecipeShelfBook confirmed(bool created) => RecipeShelfBook(book: book,
    ingredients: List.unmodifiable(ingredients), addedNow: created);
}

class RecipeShelfBatchResult {
  const RecipeShelfBatchResult({required this.failures, this.cancelled = false});
  final Map<String, Object> failures;
  final bool cancelled;
}

/// Receipts belong to one recipe. Only a completed repository call can add one.
/// A retry skips confirmed books, preserving earlier successes and their NEW flag.
class RecipeShelfBatch {
  final Map<String, RecipeShelfBook> _confirmed = {};
  bool _saving = false;
  List<RecipeShelfBook> get books => List.unmodifiable(_confirmed.values);
  int get addedCount => _confirmed.values.where((entry) => entry.addedNow).length;
  bool contains(String documentId) => _confirmed.containsKey(documentId);
  void reset() {
    if (_saving) throw StateError('책을 담는 중이야. 잠깐 기다려 줘.');
    _confirmed.clear();
  }

  Future<RecipeShelfBatchResult> save(Iterable<RecipeShelfBook> selected, {
      required Future<bool> Function(ShelfBook) register,
      required bool Function() isCurrent,
      void Function(String documentId)? onSaving}) async {
    if (_saving) throw StateError('책을 담는 중이야. 잠깐 기다려 줘.');
    _saving = true;
    final failures = <String, Object>{};
    var cancelled = false;
    final unique = {for (final entry in selected) entry.book.documentId: entry};
    try {
      for (final entry in unique.values) {
        if (!isCurrent()) { cancelled = true; break; }
        final id = entry.book.documentId;
        if (_confirmed.containsKey(id)) continue;
        onSaving?.call(id);
        try {
          final created = await register(entry.book);
          if (!isCurrent()) { cancelled = true; break; }
          _confirmed[id] = entry.confirmed(created);
        } catch (error) {
          if (!isCurrent()) { cancelled = true; break; }
          failures[id] = error;
        }
      }
    } finally { _saving = false; }
    return RecipeShelfBatchResult(failures: Map.unmodifiable(failures), cancelled: cancelled);
  }
}
