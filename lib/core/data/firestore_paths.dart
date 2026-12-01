import 'package:cloud_firestore/cloud_firestore.dart';

/// 작성: 2026-11-29 16:20 · 박건준
/// 수정: 2026-12-01 15:21 · 박건준
/// 클래스: FirestorePaths
/// 목적: 앱이 쓰는 Firestore 경로를 한곳에서 정한다. 화면·서비스 코드는
///       `collection(...)`을 직접 쓰지 않고 이 클래스나 저장소 클래스
///       (`ShelfRepository`, `DailyEntryRepository`, `BookCardRepository`,
///       `BookNotesRepository`, `UserRepository`, `SessionRepository`)를 쓴다.
///       - `users/{uid}`: 사용자 문서(가입 정보·프로필 사진)
///       - `users/{uid}/books`: 서재 책
///       - `users/{uid}/dailyEntries/{YYYYMMDD_bookId}`: 하루 카드(서버가
///         만들고 앱은 편집 필드만 고친다)
///       - `users/{uid}/bookCards/{bookKey}`: 책 카드. 아래에 `versions`(이전
///         판, 읽기만)
///       - `users/{uid}/bookNotes/{bookId}`: 책 노트. 아래에 `sessions`(07
///         이전 대화 연결), `predictions`(다음 이야기 예상)
///       - `users/{uid}/sessions/{sessionId}`: 대화 세션(서버가 쓰고 앱은
///         읽기·탈퇴 때 삭제만). 아래에 `messages`
///       - `users/{uid}/savedQuotes`: 지금은 쓰는 화면이 없다. 탈퇴 때 지운다
///       - `users/{uid}/recommendations/{id}`: 추천 이력(서버가 쓰고 앱은
///         반응 `reactions`만 고친다)
///       - `users/{uid}/recommendationBlocks/{ISBN}`: "이 책 말고"(앱이 쓴다)
///       - `bookDossiers/{bookId}`: 책 배경 자료(서버가 쓰고 앱은 읽기만)
/// 근거: 기획 — 최종기획서 5장 Firestore 구조, 04단계 경로 이전 표
///       (`readingUsers`·`readingProfiles` → `users`)
abstract final class FirestorePaths {
  /// 작성: 2026-11-29 16:20 · 박건준
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 변수: users, books, dailyEntries, bookCards, versions
  /// 목적: 모음 이름(사용자·서재·카드).
  static const users = 'users'; // 사용자 문서
  static const books = 'books'; // 서재 책
  static const dailyEntries = 'dailyEntries'; // 하루 카드
  static const bookCards = 'bookCards'; // 책 카드
  static const versions = 'versions'; // 책 카드 이전 판

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 변수: bookNotes, sessions, messages, predictions
  /// 목적: 모음 이름(책 노트·대화).
  static const bookNotes = 'bookNotes'; // 책 노트
  static const sessions = 'sessions'; // 대화 세션, 책 노트 아래에서는 대화 연결
  static const messages = 'messages'; // 세션 메시지
  static const predictions = 'predictions'; // 다음 이야기 예상

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 변수: savedQuotes, ids, bookDossiers
  /// 목적: 모음 이름(지금 쓰는 화면이 없거나 앱이 쓰지 않는 모음).
  static const savedQuotes = 'savedQuotes'; // 저장한 문장
  static const ids = '_ids'; // 자동 id를 만들 때만 쓰는 이름(읽거나 쓰지 않는다)
  static const bookDossiers = 'bookDossiers'; // 책 배경 자료(서버 전용 쓰기)

  /// 작성: 2026-12-01 15:15 · 박건준
  /// 변수: recommendations, recommendationBlocks
  /// 목적: 모음 이름(추천 이력·"이 책 말고").
  static const recommendations = 'recommendations'; // 추천 이력
  static const recommendationBlocks = 'recommendationBlocks'; // 다음 추천에서 뺄 책

  /// 작성: 2026-11-30 22:40 · 박건준
  /// 수정: 2026-12-01 02:11 · 박건준
  /// 변수: memoryChunks, memoryBlocks, serverDeletedCollections
  /// 목적: 서버 전용 개인 기억 모음 이름(`users/{uid}` 아래). 앱은 규칙으로
  ///       읽지도 지우지도 못한다. 회원탈퇴 때 앱이 사용자 문서를 지우면 서버
  ///       `purgeMemory`가 이 모음과 책 카드 이전 판(`versions`)을 지운다
  ///       (`userCollections`에 넣지 않는다).
  /// 근거: 기획 — 08단계 결정 "memoryChunks는 앱 읽기·쓰기 모두 거부. 탈퇴는
  ///       서버 경로로 지운다"
  static const memoryChunks = 'memoryChunks'; // 기억 청크(임베딩)
  static const memoryBlocks = 'memoryBlocks'; // 사용자가 부정한 연결
  static const serverDeletedCollections = [memoryChunks, memoryBlocks, versions];

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 수정: 2026-12-01 15:21 · 박건준
  /// 변수: userCollections, childCollections
  /// 목적: 탈퇴 때 지우는 하위 모음 목록.
  ///       `userCollections`는 `users/{uid}` 아래 모음이고,
  ///       `childCollections`는 그 모음의 문서마다 아래에 있는 모음이다
  ///       (책 노트의 예측·대화 연결, 세션의 메시지). 새 하위 모음을 만들면
  ///       여기에도 넣는다. 책 카드의 이전 판은 앱이 지울 수 없어 서버가
  ///       지운다(`serverDeletedCollections`).
  static const userCollections = [books, dailyEntries, bookCards, bookNotes, sessions, savedQuotes,
    recommendations, recommendationBlocks];
  static const childCollections = { // 모음 이름 → 문서 아래 모음
    bookNotes: [predictions, sessions],
    sessions: [messages],
  };

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: _db
  /// 목적: 넘겨받은 Firestore가 없으면 기본 Firestore를 쓴다.
  /// 인자: db — 테스트에서 바꿔 넣을 Firestore. 없으면 null
  static FirebaseFirestore _db(FirebaseFirestore? db) => db ?? FirebaseFirestore.instance;

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: user
  /// 목적: 사용자 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       db — 테스트에서 바꿔 넣을 Firestore
  /// 반환: `users/{uid}` 문서
  static DocumentReference<Map<String, dynamic>> user(String uid, [FirebaseFirestore? db]) =>
      _db(db).collection(users).doc(uid);

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: userCollection
  /// 목적: 사용자 문서 아래 모음 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  ///       name — 모음 이름(`userCollections`의 값)
  ///       db — 테스트에서 바꿔 넣을 Firestore
  /// 반환: `users/{uid}/{name}` 모음
  static CollectionReference<Map<String, dynamic>> userCollection(String uid, String name,
      [FirebaseFirestore? db]) => user(uid, db).collection(name);

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: child
  /// 목적: 문서 아래 모음 위치를 돌려준다(책 노트의 `sessions` 등).
  /// 인자: parent — 위 문서
  ///       name — 모음 이름
  /// 반환: `{parent}/{name}` 모음
  static CollectionReference<Map<String, dynamic>> child(
      DocumentReference<Map<String, dynamic>> parent, String name) => parent.collection(name);

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: newId
  /// 목적: Firestore 자동 id 하나를 만든다. 문서는 만들지 않는다.
  /// 인자: uid — 사용자 id
  ///       db — 테스트에서 바꿔 넣을 Firestore
  /// 반환: 20자 자동 id
  static String newId(String uid, [FirebaseFirestore? db]) =>
      userCollection(uid, ids, db).doc().id;

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: bookDossier
  /// 목적: 책 배경 자료 문서 위치를 돌려준다. 앱은 읽기만 한다.
  /// 인자: bookId — 책 id
  ///       db — 테스트에서 바꿔 넣을 Firestore
  /// 반환: `bookDossiers/{bookId}` 문서
  static DocumentReference<Map<String, dynamic>> bookDossier(String bookId,
      [FirebaseFirestore? db]) => _db(db).collection(bookDossiers).doc(bookId);
}
