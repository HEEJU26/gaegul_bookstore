import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/data/firestore_paths.dart';
import '../../core/data/reading_history.dart';
import '../../core/data/user_repository.dart';
import '../../core/server/server_api.dart';
import '../library/kakao_book_api.dart';
import '../library/shelf_repository.dart';
import 'reference_recommendation_data.dart';

/// 작성: 2026-12-01 15:30 · 박건준
/// 수정: 2026-12-14 00:55 · 박건준
/// 클래스: RecommendedBook
/// 목적: 서버 추천 책 하나. 표지·출판사·소개는 카카오 값으로 화면에만 쓴다.
///       - bookKey: ISBN-13(반응·"이 책 말고" 키)
///       - source: ai(AI 제안)·knn(책 정보 보완)·author(같은 작가 검색)
///       - seenBefore: 최근 30일 안에 추천했던 책("전에 추천했던 책")
///       - editionLabel: 보통 판본이 없어 고른 특별판의 표시 이름(예:
///         리커버판, 13단계). 보통 판본이면 null
///       - tags: 그 책의 주제 낱말 0~3개(#은 붙지 않은 값, 15c). 옛 이력이나
///         태그가 없으면 빈 목록
class RecommendedBook {
  /// 작성: 2026-12-01 15:30 · 박건준
  /// 수정: 2026-12-14 00:55 · 박건준
  /// 함수: RecommendedBook
  /// 목적: 추천 책 값을 만든다.
  /// 인자: book — 책 정보(표지·소개 포함)
  ///       bookKey — 책 키(ISBN-13)
  ///       reason — 추천 이유
  ///       source — 출처
  ///       seenBefore — 전에 추천했던 책이면 true
  ///       editionLabel — 특별판 표시 이름. 보통 판본이면 null
  ///       tags — 주제 낱말(#은 붙이지 않는다). 없으면 빈 목록
  const RecommendedBook({required this.book, required this.bookKey, required this.reason, this.source = 'ai',
    this.seenBefore = false, this.editionLabel, this.tags = const []});
  final ShelfBook book;
  final String bookKey, reason, source;
  final bool seenBefore;
  final String? editionLabel;
  final List<String> tags;

  /// 작성: 2026-12-01 15:30 · 박건준
  /// 수정: 2026-12-14 00:55 · 박건준
  /// 함수: RecommendedBook.fromJson
  /// 목적: 서버 응답의 책 하나를 읽는다.
  /// 인자: data — 응답 항목
  factory RecommendedBook.fromJson(Map<String, dynamic> data) {
    String text(String key) => data[key] is String ? (data[key] as String).trim() : '';
    final book = ShelfBook.fromJson({'title': text('title'), 'authors': data['authors'] is List ? data['authors'] : [text('author')],
      'publisher': text('publisher'), 'isbn': text('isbn'), 'thumbnail': text('thumbnail'), 'contents': text('contents'),
      'url': text('url')});
    return RecommendedBook(book: book, bookKey: text('bookKey'), reason: text('reason'),
      source: text('source').isEmpty ? 'ai' : text('source'), seenBefore: data['seenBefore'] == true,
      editionLabel: data['edition'] == 'special' && text('editionLabel').isNotEmpty ? text('editionLabel') : null,
      // 태그는 서버가 정리해 준다. 옛 이력처럼 없거나 글이 아닌 값은 뺀다
      tags: [
        if (data['tags'] is List)
          for (final t in data['tags'] as List)
            if (t is String && t.trim().isNotEmpty) t.trim(),
      ]);
  }
}

/// 작성: 2026-12-01 15:30 · 박건준
/// 수정: 2026-12-01 19:55 · 박건준
/// 클래스: RecommendationResult
/// 목적: 서버 추천 결과(이력 id, 책, 안내, 가입 추천의 성향 문장).
class RecommendationResult {
  /// 작성: 2026-12-01 15:30 · 박건준
  /// 수정: 2026-12-01 19:55 · 박건준
  /// 함수: RecommendationResult
  /// 목적: 결과 값을 만든다.
  /// 인자: id — 추천 이력 id(반응을 남길 때 쓴다)
  ///       books — 추천 책
  ///       note — 결과가 적을 때 안내. 없으면 null
  ///       summary — 가입 추천의 성향 문장. 없으면 null
  const RecommendationResult({required this.id, required this.books, this.note, this.summary});
  final String id;
  final List<RecommendedBook> books;
  final String? note, summary;

  /// 작성: 2026-12-01 15:30 · 박건준
  /// 수정: 2026-12-01 19:55 · 박건준
  /// 함수: RecommendationResult.fromJson
  /// 목적: 서버 응답을 읽는다.
  /// 인자: data — 응답
  factory RecommendationResult.fromJson(Map<String, dynamic> data) => RecommendationResult(
    id: data['id'] is String ? data['id'] as String : '',
    books: (data['books'] as List? ?? const []).whereType<Map>()
        .map((m) => RecommendedBook.fromJson(Map<String, dynamic>.from(m))).where((b) => b.bookKey.isNotEmpty).toList(),
    note: data['note'] is String ? data['note'] as String : null,
    summary: data['summary'] is String && (data['summary'] as String).trim().isNotEmpty
        ? (data['summary'] as String).trim() : null);
}

/// 작성: 2026-12-01 15:30 · 박건준
/// 클래스: RecommendCall
/// 목적: 서버 `recommend` 호출 함수 모양(요청 값, 요청 id → 응답). 테스트에서
///       바꿔 넣는다.
typedef RecommendCall = Future<Map<String, dynamic>> Function(Map<String, dynamic> data, String requestId);

/// 작성: 2026-12-01 15:30 · 박건준
/// 수정: 2026-12-08 23:50 · 박건준
/// 클래스: RecommendationApi
/// 목적: 서버 추천(`recommend`) 호출. 앱은 AI를 직접 부르지 않는다.
///       - taste: 기준 책(서재 문서 id 또는 검색으로 고른 책의 제목·저자·
///         ISBN)과 탭(sameAuthor·similar)
///       - recipe: 레시피 칩
///       - signup: 가입 때 고른 감정·관심 분야(성향 문장 + 4권)
///       - excludeKeys: "다른 책 추천받기" 때 이번 화면에서 본 책 키
/// 근거: 기획 — 11단계 결정 "앱 AI 직접 호출 0"
class RecommendationApi {
  /// 작성: 2026-12-01 15:30 · 박건준
  /// 함수: RecommendationApi
  /// 목적: 호출기를 만든다.
  /// 인자: call — 서버 호출 함수(테스트에서만 넘긴다)
  RecommendationApi({RecommendCall? call}) : _call = call ?? _server;
  final RecommendCall _call;

  /// 작성: 2026-12-01 15:30 · 박건준
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: _server
  /// 목적: 실제 서버 `recommend`를 부른다(시간 제한 130초).
  /// 인자: data — 요청 값
  ///       requestId — 요청 id(같은 id면 서버가 AI 없이 같은 결과를 돌려준다)
  /// 근거: 기획 — 서버 함수 제한 120초 + 10초(`chatTurn` 150·앱 160과 같은 방식).
  ///       12e 실제 확인에서 가입 추천 4권이 AI 두 번으로 92초 걸린 경우가 있어
  ///       90초에서 늘렸다
  static Future<Map<String, dynamic>> _server(Map<String, dynamic> data, String requestId) =>
      // → 외부 API: 서버 recommend
      ServerApi.call('recommend', data, requestId: requestId, timeout: const Duration(seconds: 130));

  /// 작성: 2026-12-01 15:30 · 박건준
  /// 함수: taste
  /// 목적: 취향 저격 추천을 받는다.
  /// 인자: base — 기준 책
  ///       baseBookId — 기준 책이 서재 책이면 그 문서 id
  ///       sameAuthor — 같은 작가 탭이면 true
  ///       excludeKeys — 이번 화면에서 본 책 키
  ///       requestId — 요청 id(다시 시도할 때 같은 값을 쓴다)
  Future<RecommendationResult> taste({required ShelfBook base, String? baseBookId, required bool sameAuthor,
      List<String> excludeKeys = const [], required String requestId}) async {
    final isbn = RegExp(r'^\d{13}$').hasMatch(base.id) ? base.id : null;
    final data = <String, dynamic>{'mode': 'taste', 'tab': sameAuthor ? 'sameAuthor' : 'similar', 'excludeKeys': excludeKeys,
      if (baseBookId != null) 'baseBookId': baseBookId
      else 'base': {'title': base.title, 'author': base.author, 'isbn': ?isbn}};
    return RecommendationResult.fromJson(await _call(data, requestId));
  }

  /// 작성: 2026-12-01 15:30 · 박건준
  /// 함수: recipe
  /// 목적: AI 도서 레시피 추천을 받는다.
  /// 인자: recentBookIds — 최근 읽은 책 칩(서재 책 문서 id)
  ///       kinds·moods·reasons — 책 종류·분위기·읽고 싶은 이유 칩
  ///       length — 분량(짧게·보통·길게)
  ///       excludeKeys — 이번 화면에서 본 책 키
  ///       requestId — 요청 id
  Future<RecommendationResult> recipe({required List<String> recentBookIds, required List<String> kinds,
      required List<String> moods, required List<String> reasons, String length = '보통',
      List<String> excludeKeys = const [], required String requestId}) async =>
    RecommendationResult.fromJson(await _call({'mode': 'recipe', 'excludeKeys': excludeKeys, 'chips': {
      'recentBookIds': recentBookIds, 'kinds': kinds, 'moods': moods, 'reasons': reasons, 'length': length}}, requestId));

  /// 작성: 2026-12-01 19:55 · 박건준
  /// 수정: 2026-12-08 23:50 · 박건준
  /// 함수: signup
  /// 목적: 가입 취향 결과(성향 문장)와 첫 추천 4권을 받는다. 성별·연령대는
  ///       보내지 않는다.
  /// 인자: emotions — 요즘 감정
  ///       interests — 관심 분야
  ///       requestId — 요청 id
  Future<RecommendationResult> signup({required List<String> emotions, required List<String> interests,
      required String requestId}) async =>
    RecommendationResult.fromJson(await _call({'mode': 'signup', 'excludeKeys': const <String>[],
      'signup': {'emotions': emotions, 'interests': interests}}, requestId));
}

/// 작성: 2026-12-01 15:30 · 박건준
/// 클래스: RecommendationReaction
/// 목적: 추천 책 반응(서재에 담기·이미 읽었어요·이 책 말고).
enum RecommendationReaction { saved, alreadyRead, notThis }

/// 작성: 2026-12-01 15:30 · 박건준
/// 클래스: RecommendationRepository
/// 목적: 추천 반응 저장소. 앱은 추천 이력의 `reactions`만 고치고(규칙),
///       "이 책 말고"는 `recommendationBlocks/{ISBN}`에도 남겨 다음 추천에서
///       뺀다.
class RecommendationRepository {
  /// 작성: 2026-12-01 15:30 · 박건준
  /// 함수: RecommendationRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore(테스트에서만 넘긴다)
  ///       auth — 로그인(테스트에서만 넘긴다)
  RecommendationRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance, _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// 작성: 2026-12-01 15:30 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: react
  /// 목적: 추천 이력에 책 반응을 남긴다(`reactions.{bookKey}`). "이 책 말고"면
  ///       `recommendationBlocks/{bookKey}`에 제목·저자도 쓴다.
  /// 인자: uid — 사용자 id
  ///       recommendationId — 추천 이력 id
  ///       item — 추천 책
  ///       reaction — 반응
  /// 반환: 없음. 로그인 계정이 다르면 `StateError`
  Future<void> react(String uid, String recommendationId, RecommendedBook item, RecommendationReaction reaction) async {
    if (_auth.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
    final batch = _db.batch();
    if (recommendationId.isNotEmpty && !recommendationId.contains('/')) {
      batch.update(FirestorePaths.userCollection(uid, FirestorePaths.recommendations, _db).doc(recommendationId),
          // 책 키가 숫자로 시작해 문자열 경로("reactions.978…") 대신 FieldPath로 쓴다
          {FieldPath(['reactions', item.bookKey]): reaction.name});
    }
    if (reaction == RecommendationReaction.notThis && RegExp(r'^\d{13}$').hasMatch(item.bookKey)) {
      batch.set(FirestorePaths.userCollection(uid, FirestorePaths.recommendationBlocks, _db).doc(item.bookKey), {
        'title': item.book.title.length > 300 ? item.book.title.substring(0, 300) : item.book.title,
        'author': item.book.author.length > 300 ? item.book.author.substring(0, 300) : item.book.author,
        'createdAt': FieldValue.serverTimestamp()});
    }
    await batch.commit();
  }
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 15:30 · 박건준
/// 함수: loadRecommendationShelf
/// 목적: 서버에서 서재(`users/{uid}/books`)와 닉네임(`users/{uid}`)을 함께
///       읽는다(각 15초). 닉네임 읽기 실패는 빈 닉네임으로 넘어간다. 예전
///       `ReferenceRecommendationService.loadShelf`를 옮겼다.
/// 인자: uid — 사용자 id
///       shelf — 서재 저장소(테스트에서만 넘긴다)
///       users — 사용자 저장소(테스트에서만 넘긴다)
/// 반환: 최근 등록순 서재
Future<ReferenceRecommendationShelf> loadRecommendationShelf(String uid, {ShelfRepository? shelf,
    UserRepository? users}) async {
  Future<String> name() async {
    try {
      final doc = await (users ?? UserRepository()).user(uid)
        .get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15));
      return readingText(doc.data()?['nickname']);
    } catch (_) { return ''; }
  }
  final results = await Future.wait<Object>([
    (shelf ?? ShelfRepository()).books(uid).get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 15)),
    name(),
  ]);
  DateTime? date(Object? value) => value is Timestamp ? value.toDate() : value is DateTime ? value : null;
  final snapshot = results[0] as QuerySnapshot<Map<String, dynamic>>;
  final entries = snapshot.docs.map((doc) {
    final data = doc.data();
    return ReferenceShelfEntry(documentId: doc.id,
      book: ShelfBook(id: readingText(data['bookId']), title: readingText(data['title']),
        author: readingText(data['author']), cover: readingText(data['cover']), publisher: readingText(data['publisher'])),
      completed: data['status'] == 'completed', completedAt: date(data['completedAt']), registeredAt: date(data['registeredAt']));
  }).where((entry) => entry.book.title.isNotEmpty).toList()
    ..sort((a, b) => (b.registeredAt?.millisecondsSinceEpoch ?? 0).compareTo(a.registeredAt?.millisecondsSinceEpoch ?? 0));
  return ReferenceRecommendationShelf(entries: List.unmodifiable(entries), nickname: results[1] as String);
}
