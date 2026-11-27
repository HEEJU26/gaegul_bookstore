import '../library/kakao_book_api.dart';
import '../../core/data/reading_history.dart';

// Match edition labels in titles only. Mentions in a synopsis do not turn an
// ordinary edition into a special edition, and the original title/ISBN stay intact.
const _specialEditionPhrase =
    r'스페셜\s*에디션|특별\s*(?:판|에디션)|한정\s*(?:판|에디션)|'
    r'리커버(?:\s*(?:판|에디션))?|리\s*커버\s*판|'
    r'(?:컬렉터스?|콜렉터스?)\s*에디션|기념\s*(?:판|에디션)|'
    r'(?:친필\s*)?사인\s*본|'
    r'큰\s*글[자씨]\s*(?:책|도서|판|본)|대활자\s*(?:본|판|도서)|'
    r'(?<![A-Za-z])(?:special|limited|anniversary|collector(?:s[’\x27]?|[’\x27]s)?)'
    r'[\s-]+edition(?![A-Za-z])|'
    r'(?<![A-Za-z])large[\s-]+print(?![A-Za-z])';

final _specialEdition = RegExp(_specialEditionPhrase, caseSensitive: false);
final _bundleEdition = RegExp(
    r'(?:^|[\s(\[（【:：/·+\-]|\d)(?:박스\s*)?세트'
    r'(?=\s*(?:$|[)\]）】+]|(?:전|총)?\s*\d+\s*권|\((?:전|총)?\s*\d+\s*권))|'
    r'(?:^|[\s(\[（【:：/·+\-]|\d)(?:전집|합본(?:판|본)?|패키지)'
    r'(?=\s*(?:$|[)\]）】+]|(?:전|총)?\s*\d))|'
    r'(?<![A-Za-z])(?:box(?:ed)?\s*set|gift\s*set)(?![A-Za-z])',
    caseSensitive: false);

bool isSpecialRecommendationEdition(ShelfBook book) =>
    _specialEdition.hasMatch(book.title) || _bundleEdition.hasMatch(book.title);

final _bracketNote = RegExp(r'\([^()]*\)|\[[^\[\]]*\]|（[^（）]*）|【[^【】]*】');
final _ordinaryEditionNote = RegExp(
    r'^(?:\d+\s*(?:년|주년)\s*)?(?:최신\s*)?'
    r'(?:개정\s*증보판|개정판|증보판|양장본|양장|반양장|문고판|보급판|일반판|무선본|초판|재판)'
    r'(?:\s*[,·/]\s*(?:양장본|양장|무선본))?$', caseSensitive: false);
final _editionSuffix = RegExp(
    r'(?:\s+|\s*[-–—:：]\s*)(?:\d+\s*주년\s*)?(?:' +
    _specialEditionPhrase +
    r'|개정\s*증보판|개정판|증보판|양장본|문고판|보급판|일반판)\s*$',
    caseSensitive: false);

/// Used for comparison only. Keep real subtitles and volume numbers, instead
/// of stripping every bracketed phrase and merging unrelated books.
String recommendationWorkTitleKey(String title) {
  var base = title.replaceAllMapped(_bracketNote, (match) {
    final text = match.group(0)!;
    final note = text.substring(1, text.length - 1).trim();
    return _specialEdition.hasMatch(note) || _ordinaryEditionNote.hasMatch(note) ? '' : text;
  });
  base = base.replaceFirst(_editionSuffix, '').trim();
  return readingKey(base.isEmpty ? title : base);
}

bool sameRecommendedWork(ShelfBook a, ShelfBook b) {
  if (a.id.isNotEmpty && a.id == b.id) return true;
  final title = recommendationWorkTitleKey(a.title);
  if (title.isEmpty || title != recommendationWorkTitleKey(b.title)) return false;
  if (a.author.trim().isEmpty || b.author.trim().isEmpty) return true;
  String authors(String value) {
    final keys = readingAuthors(value).map(readingKey).where((name) => name.isNotEmpty).toSet().toList()..sort();
    return keys.join('|');
  }
  return authors(a.author) == authors(b.author);
}
