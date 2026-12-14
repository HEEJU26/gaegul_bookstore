import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/data/firestore_paths.dart';

/// 작성: 2026-12-01 02:24 · 박건준
/// 클래스: DailyEntryRepository
/// 목적: 하루 카드(`users/{uid}/dailyEntries/{YYYYMMDD_bookId}`) 저장소.
///       카드는 서버(`buildCard`)가 만들고, 앱은 읽기·지우기와 편집 필드
///       (형광펜·꾸미기·본문·한 줄) 고치기만 한다(규칙으로 막는다).
///       - 지우면 서버 트리거가 그 카드에 묶인 대화 세션·메시지·기억까지
///         지운다
/// 근거: 기획 — 09단계 결정 "데이터", "편집(앱이 쓰는 필드)"
class DailyEntryRepository {
  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: DailyEntryRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  ///       auth — Firebase 로그인. 테스트에서 바꿔 넣을 때만 넘긴다
  DailyEntryRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: entries
  /// 목적: 사용자의 하루 카드 모음 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  CollectionReference<Map<String, dynamic>> entries(String uid) =>
      FirestorePaths.userCollection(uid, FirestorePaths.dailyEntries, _db);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: entry
  /// 목적: 하루 카드 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       entryId — 하루 카드 id
  DocumentReference<Map<String, dynamic>> entry(String uid, String entryId) => entries(uid).doc(entryId);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: forBook
  /// 목적: 한 책의 하루 카드 구독(서재 책 문서 id로 찾는다).
  /// 인자: uid — 사용자 id
  ///       bookId — 서재 책 문서 id
  Query<Map<String, dynamic>> forBook(String uid, String bookId) => entries(uid).where('bookId', isEqualTo: bookId);

  /// 작성: 2026-12-01 14:35 · 박건준
  /// 함수: forMonth
  /// 목적: 한 달의 다 만든 하루 카드(달력 탭). `date`(YYYY-MM-DD) 범위로
  ///       찾는다. 인덱스: `status` + `date`(firestore.indexes.json).
  /// 인자: uid — 사용자 id
  ///       month — 그 달의 아무 날(연·월만 쓴다)
  Query<Map<String, dynamic>> forMonth(String uid, DateTime month) {
    String key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-01';
    return entries(uid).where('status', isEqualTo: 'ready')
        .where('date', isGreaterThanOrEqualTo: key(DateTime(month.year, month.month)))
        .where('date', isLessThan: key(DateTime(month.year, month.month + 1)));
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: saveEdits
  /// 목적: 편집 필드를 저장한다(형광펜·꾸미기, 고쳤으면 한 줄·본문).
  /// 인자: uid — 사용자 id
  ///       entryId — 하루 카드 id
  ///       highlights — 형광펜 표시
  ///       style — 카드 꾸미기
  ///       oneLine·body — 한 줄·본문(같이 넘긴다)
  /// 반환: 없음. 로그인 계정이 바뀌었으면 `StateError`
  Future<void> saveEdits(String uid, String entryId, {required List<Map<String, dynamic>> highlights,
      required Map<String, dynamic> style, required String oneLine, required String body}) async {
    if (_auth.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
    await entry(uid, entryId).update({'highlights': highlights, 'style': style, 'oneLine': oneLine, 'body': body,
      'updatedAt': FieldValue.serverTimestamp()});
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: delete
  /// 목적: 하루 카드를 지운다(서버가 묶인 대화·기억을 함께 지운다).
  /// 인자: uid — 사용자 id
  ///       entryId — 하루 카드 id
  Future<void> delete(String uid, String entryId) async {
    if (_auth.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
    await entry(uid, entryId).delete();
  }
}

/// 작성: 2026-12-01 02:24 · 박건준
/// 함수: dailyEntryAsStory
/// 목적: 하루 카드 문서를 기록 보관소·독서 기록이 읽는 이야기 모양으로 바꾼다
///       (09단계 전 `reviews` 문서와 같은 필드 이름).
///       - title·summary: 오늘의 한 줄, body: 본문, status: 다 만든 카드는
///         completed(저장한 이야기)
///       - storyDetails: 한 줄·개굴이 한마디·그림 번호, storyStyle: 꾸미기
/// 인자: entry — 하루 카드 문서 필드
/// 반환: 이야기 모양 맵(서재 책은 `bookId`로 잇는다)
Map<String, dynamic> dailyEntryAsStory(Map<String, dynamic> entry) {
  final oneLine = (entry['oneLine'] as String? ?? '').trim();
  final comment = (entry['comment'] as String? ?? '').trim();
  final frog = entry['frogIndex'];
  return {
    'bookId': entry['bookId'], 'bookTitle': entry['bookTitle'], 'author': entry['author'], 'date': entry['date'],
    'title': oneLine, 'body': entry['body'] ?? '', 'highlights': entry['highlights'] ?? const [],
    'storyStyle': entry['style'] ?? const {},
    'status': entry['status'] == 'ready' ? 'completed' : entry['status'] == 'failed' ? 'failed' : 'draft',
    if (oneLine.isNotEmpty) 'storyDetails': {'version': 1, 'summary': oneLine,
      'comment': comment.isEmpty ? '오늘 남긴 생각, 잘 담아 둘게' : comment, 'frogIndex': frog is int && frog >= 0 && frog < 9 ? frog : 0},
    'createdAt': entry['createdAt'], 'updatedAt': entry['updatedAt'],
  };
}
