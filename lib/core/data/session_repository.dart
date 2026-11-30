import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_paths.dart';

/// 작성: 2026-11-30 19:21 · 박건준
/// 클래스: SessionRepository
/// 목적: 대화 세션(`users/{uid}/sessions/{sessionId}`)과 메시지를 읽는다.
///       세션·메시지는 서버(`startSession`·`chatTurn`·`endSession`)만 쓰고 앱은
///       읽기만 한다(규칙으로 막혀 있다).
/// 근거: 기획 — 07단계 결정 "세션·메시지는 서버만 쓰고, 앱은 본인 것만 읽는다"
class SessionRepository {
  /// 작성: 2026-11-30 19:21 · 박건준
  /// 함수: SessionRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  SessionRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 함수: session
  /// 목적: 세션 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       sessionId — 세션 id(지금은 이야기 id와 같다)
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

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 함수: read
  /// 목적: 서버에서 세션 메시지를 순서대로 읽고, 위기 안내로 대화가 잠겼는지
  ///       알려 준다(`crisisNotifiedLevel` 2 이상).
  /// 인자: uid — 사용자 id
  ///       sessionId — 세션 id
  /// 반환: 메시지 목록(화면이 쓰는 맵 모양)과 잠김 여부. 세션이 없으면 빈
  ///       목록과 false
  Future<({List<Map<String, dynamic>> messages, bool locked})> read(String uid, String sessionId) async {
    const server = GetOptions(source: Source.server);
    final results = await Future.wait([
      session(uid, sessionId).get(server),
      messages(uid, sessionId).orderBy('order').get(server),
    ]);
    final doc = results[0] as DocumentSnapshot<Map<String, dynamic>>;
    final rows = results[1] as QuerySnapshot<Map<String, dynamic>>;
    final level = doc.data()?['crisisNotifiedLevel'];
    return (
      messages: [for (final row in rows.docs) row.data()],
      locked: level is int && level >= 2,
    );
  }
}
