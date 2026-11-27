import '../library/kakao_book_api.dart';
import '../../core/data/reading_history.dart';

/// 작성: 기존 개발팀
/// 변수: _specialEditionPhrase
/// 목적: 특별판 표시(스페셜·한정·리커버·기념·사인본·큰글자 등) 정규식 조각.
///       제목에서만 찾는다. 책 소개에 나온 말로 보통판을 특별판으로 보지 않고,
///       원래 제목·ISBN은 그대로 둔다.
const _specialEditionPhrase =
    r'스페셜\s*에디션|특별\s*(?:판|에디션)|한정\s*(?:판|에디션)|'
    r'리커버(?:\s*(?:판|에디션))?|리\s*커버\s*판|'
    r'(?:컬렉터스?|콜렉터스?)\s*에디션|기념\s*(?:판|에디션)|'
    r'(?:친필\s*)?사인\s*본|'
    r'큰\s*글[자씨]\s*(?:책|도서|판|본)|대활자\s*(?:본|판|도서)|'
    r'(?<![A-Za-z])(?:special|limited|anniversary|collector(?:s[’\x27]?|[’\x27]s)?)'
    r'[\s-]+edition(?![A-Za-z])|'
    r'(?<![A-Za-z])large[\s-]+print(?![A-Za-z])';

/// 작성: 기존 개발팀
/// 변수: _specialEdition
/// 목적: 특별판 표시 정규식.
final _specialEdition = RegExp(_specialEditionPhrase, caseSensitive: false);

/// 작성: 기존 개발팀
/// 변수: _bundleEdition
/// 목적: 세트·전집·합본·패키지 묶음 상품 정규식.
final _bundleEdition = RegExp(
    r'(?:^|[\s(\[（【:：/·+\-]|\d)(?:박스\s*)?세트'
    r'(?=\s*(?:$|[)\]）】+]|(?:전|총)?\s*\d+\s*권|\((?:전|총)?\s*\d+\s*권))|'
    r'(?:^|[\s(\[（【:：/·+\-]|\d)(?:전집|합본(?:판|본)?|패키지)'
    r'(?=\s*(?:$|[)\]）】+]|(?:전|총)?\s*\d))|'
    r'(?<![A-Za-z])(?:box(?:ed)?\s*set|gift\s*set)(?![A-Za-z])',
    caseSensitive: false);

/// 작성: 기존 개발팀
/// 함수: isSpecialRecommendationEdition
/// 목적: 추천에서 뺄 특별판·묶음 상품인지 제목으로 판단한다.
/// 인자: book — 후보 책
/// 반환: 특별판이나 묶음이면 true
bool isSpecialRecommendationEdition(ShelfBook book) =>
    _specialEdition.hasMatch(book.title) || _bundleEdition.hasMatch(book.title);

/// 작성: 기존 개발팀
/// 변수: _bracketNote
/// 목적: 괄호 안 메모(`()`, `[]`, `（）`, `【】`) 정규식.
final _bracketNote = RegExp(r'\([^()]*\)|\[[^\[\]]*\]|（[^（）]*）|【[^【】]*】');

/// 작성: 기존 개발팀
/// 변수: _ordinaryEditionNote
/// 목적: 개정판·양장본·문고판 같은 보통 판본 메모 정규식.
final _ordinaryEditionNote = RegExp(
    r'^(?:\d+\s*(?:년|주년)\s*)?(?:최신\s*)?'
    r'(?:개정\s*증보판|개정판|증보판|양장본|양장|반양장|문고판|보급판|일반판|무선본|초판|재판)'
    r'(?:\s*[,·/]\s*(?:양장본|양장|무선본))?$', caseSensitive: false);

/// 작성: 기존 개발팀
/// 변수: _editionSuffix
/// 목적: 제목 끝에 붙은 판본 표시 정규식.
final _editionSuffix = RegExp(
    r'(?:\s+|\s*[-–—:：]\s*)(?:\d+\s*주년\s*)?(?:' +
    _specialEditionPhrase +
    r'|개정\s*증보판|개정판|증보판|양장본|문고판|보급판|일반판)\s*$',
    caseSensitive: false);

/// 작성: 기존 개발팀
/// 함수: recommendationWorkTitleKey
/// 목적: 같은 작품인지 비교할 제목 열쇠를 만든다. 판본 메모와 끝의 판본
///       표시만 지우고, 진짜 부제와 권 번호는 남겨 다른 책을 합치지 않는다.
///       비교에만 쓴다.
/// 인자: title — 책 제목
/// 반환: 비교용 열쇠
String recommendationWorkTitleKey(String title) {
  var base = title.replaceAllMapped(_bracketNote, (match) {
    final text = match.group(0)!;
    final note = text.substring(1, text.length - 1).trim();
    return _specialEdition.hasMatch(note) || _ordinaryEditionNote.hasMatch(note) ? '' : text;
  });
  base = base.replaceFirst(_editionSuffix, '').trim();
  return readingKey(base.isEmpty ? title : base);
}

/// 작성: 기존 개발팀
/// 함수: sameRecommendedWork
/// 목적: 두 책이 판본만 다른 같은 작품인지 판단한다. id가 같거나, 제목
///       열쇠가 같고 저자 목록이 같으면(한쪽 저자가 비면 제목만) 같은 작품이다.
/// 인자: a — 책 하나
///       b — 다른 책
/// 반환: 같은 작품이면 true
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
