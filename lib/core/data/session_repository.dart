import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_paths.dart';

/// 작성: 2026-11-30 19:21 · 박건준
/// 수정: 2026-12-01 02:24 · 박건준
/// 클래스: SessionRepository
/// 목적: 대화 세션(`users/{uid}/sessions/{sessionId}`)과 메시지를 읽는다.
///       세션·메시지는 서버(`startSession`·`chatTurn`·`endSession`)만 쓰고 앱은
///       읽기만 한다(규칙으로 막혀 있다). 09단계부터 세션이 대화의 단위다
///       (책·날짜·하루 카드 id·책 카드 키·미리보기를 세션이 갖는다).
/// 근거: 기획 — 07단계 결정 "세션·메시지는 서버만 쓰고, 앱은 본인 것만 읽는다"
class SessionRepository {
  /// 작성: 2026-11-30 19:21 · 박건준
  /// 함수: SessionRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  SessionRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: session
  /// 목적: 세션 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       sessionId — 세션 id(앱이 만든다)
  /// 반환: `users/{uid}/sessions/{sessionId}` 문서
  DocumentReference<Map<String, dynamic>> session(String uid, String sessionId) =>
      FirestorePaths.userCollection(uid, FirestorePaths.sessions, _db).doc(sessionId);

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 함수: messages
  /// 목적: 세션 메시지 모음 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       sessionId — 세션 id
  /// 반환: `users/{uid}/sessions/{sessionId}/messages` 모음
  CollectionReference<Map<String, dynamic>> messages(String uid, String sessionId) =>
      FirestorePaths.child(session(uid, sessionId), FirestorePaths.messages);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: forBook
  /// 목적: 한 책의 세션 목록(서재 책 문서 id로 찾는다. 정렬은 화면이 한다).
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  Query<Map<String, dynamic>> forBook(String uid, String bookId) =>
      FirestorePaths.userCollection(uid, FirestorePaths.sessions, _db).where('bookId', isEqualTo: bookId);

  /// 작성: 2026-12-08 23:36 · 박건준
  /// 수정: 2026-12-09 12:02 · 박건준
  /// 함수: storyCount
  /// 목적: 한 책의 "이야기 수"를 센다. 그 책 daily 세션의 서로 다른 날짜
  ///       (`date`) 수다. 하루 카드가 날짜 × 책 1장이라 같은 날 여러 번 대화해도
  ///       1이고, 마무리 대화(completion)는 세지 않는다.
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  ///       upTo — 이 날짜(YYYY-MM-DD)까지만 센다. 없으면 전부. 대화 화면·
  ///         하루 카드의 "N번째 이야기"에 쓴다
  ///       source — 읽을 곳. 대화를 막 마친 뒤처럼 최신 값이 필요하면 서버
  /// 반환: 이야기 수(대화가 없으면 0)
  /// 근거: 기획 — 피그마 수정안 D8 "읽는 중 · 이야기 N", "두 번째 이야기".
  ///       `bookId` 같음 하나로 읽고 앱에서 거른다(새 복합 인덱스를 만들지
  ///       않으려고)
  Future<int> storyCount(String uid, String bookId, {String? upTo, Source source = Source.serverAndCache}) async {
    final rows = await forBook(uid, bookId).get(GetOptions(source: source));
    return countStories(rows.docs.map((row) => row.data()), upTo: upTo);
  }

  /// 작성: 2026-12-09 12:02 · 박건준
  /// 함수: watchStoryCount
  /// 목적: 한 책의 이야기 수를 세션 구독으로 센다. 대화를 시작·마치면(세션이
  ///       생기거나 바뀌면) 바로 새 값이 온다(홈 "읽는 중 · 이야기 N", 12f).
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  /// 반환: 이야기 수 흐름
  Stream<int> watchStoryCount(String uid, String bookId) =>
      forBook(uid, bookId).snapshots().map((rows) => countStories(rows.docs.map((row) => row.data())));

  /// 작성: 2026-12-09 12:02 · 박건준
  /// 함수: countStories
  /// 목적: 세션 문서 값들에서 daily 세션의 서로 다른 날짜 수를 센다.
  /// 인자: rows — 한 책의 세션 문서 값
  ///       upTo — 이 날짜(YYYY-MM-DD)까지만 센다. 없으면 전부
  /// 반환: 이야기 수
  static int countStories(Iterable<Map<String, dynamic>> rows, {String? upTo}) => {
    for (final row in rows)
      if (row['mode'] == 'daily' && row['date'] is String
          && (upTo == null || (row['date'] as String).compareTo(upTo) <= 0)) row['date'] as String,
  }.length;

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: read
  /// 목적: 서버에서 세션 문서와 메시지를 순서대로 읽고, 위기 안내로 대화가
  ///       잠겼는지 알려 준다(`crisisNotifiedLevel` 2 이상).
  /// 인자: uid — 사용자 id
  ///       sessionId — 세션 id
  /// 반환: 세션 필드(없으면 null), 메시지 목록(화면이 쓰는 맵 모양), 잠김 여부
  Future<({Map<String, dynamic>? data, List<Map<String, dynamic>> messages, bool locked})> read(
      String uid, String sessionId) async {
    const server = GetOptions(source: Source.server);
    final results = await Future.wait([
      session(uid, sessionId).get(server),
      messages(uid, sessionId).orderBy('order').get(server),
    ]);
    final doc = results[0] as DocumentSnapshot<Map<String, dynamic>>;
    final rows = results[1] as QuerySnapshot<Map<String, dynamic>>;
    final level = doc.data()?['crisisNotifiedLevel'];
    return (
      data: doc.data(),
      messages: [for (final row in rows.docs) row.data()],
      locked: level is int && level >= 2,
    );
  }
}
