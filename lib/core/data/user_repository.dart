import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'firestore_paths.dart';

/// 작성: 2026-11-29 16:20 · 박건준
/// 클래스: UserRepository
/// 목적: 사용자 문서(`users/{uid}`)를 읽고 쓴다. 이 문서에는 가입 정보
///       (`consents`·`nickname`·`taste`·`profile`·`signupStep`·
///       `signupCompletedAt`·`createdAt`·`updatedAt`, `SignupStore`가
///       쓴다)와 프로필 사진(`avatarBase64`·`avatarUpdatedAt`)이 함께 있다.
/// 근거: 기획 — 04단계 경로 이전 표 "`readingProfiles/{uid}` → `users/{uid}`의
///       필드". 두 문서의 필드 이름은 겹치지 않아 묶음 없이 그대로 합쳤다
class UserRepository {
  /// 작성: 2026-11-29 16:20 · 박건준
  /// 수정: 2026-12-15 01:59 · 박건준
  /// 함수: UserRepository
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다. 없으면
  ///       `testFirestore`, 그것도 없으면 앱 Firestore
  UserRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? testFirestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  /// 작성: 2026-12-15 01:59 · 박건준
  /// 변수: testFirestore
  /// 목적: 화면 모음·반응형 테스트에서 저장소를 직접 만드는 위젯(프로필
  ///       사진·정책 메뉴)이 가짜 Firestore를 쓰게 한다(15g). 앱에서는 늘 null
  @visibleForTesting
  static FirebaseFirestore? testFirestore;

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: user
  /// 목적: 사용자 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  /// 반환: `users/{uid}` 문서
  DocumentReference<Map<String, dynamic>> user(String uid) => FirestorePaths.user(uid, _db);

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: watch
  /// 목적: 사용자 문서를 실시간으로 구독한다.
  /// 인자: uid — 사용자 id
  /// 반환: 문서 구독
  Stream<DocumentSnapshot<Map<String, dynamic>>> watch(String uid) => user(uid).snapshots();

  /// 작성: 2026-11-29 16:20 · 박건준
  /// 함수: saveAvatar
  /// 목적: 프로필 사진을 사용자 문서에 합쳐 쓴다. 다른 필드는 그대로 둔다.
  /// 인자: uid — 사용자 id
  ///       base64Png — base64로 바꾼 사진
  /// 반환: 없음
  Future<void> saveAvatar(String uid, String base64Png) => user(uid).set({
    'avatarBase64': base64Png,
    'avatarUpdatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// 작성: 2026-12-09 12:03 · 박건준
  /// 함수: saveNickname
  /// 목적: 가입 정보의 닉네임(`nickname`)을 바꾼다. 다른 필드는 그대로 둔다.
  ///       규칙이 닉네임 형식(글자, 12자 이하)을 다시 검사한다.
  /// 인자: uid — 사용자 id
  ///       nickname — 새 닉네임(앞뒤 공백을 뺀 값)
  /// 반환: 없음
  Future<void> saveNickname(String uid, String nickname) => user(uid).set({
    'nickname': nickname.trim(),
    'updatedAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  /// 작성: 2026-12-09 19:14 · 박건준
  /// 함수: saveResearchConsent
  /// 목적: 연구 보관 동의(선택)를 켜거나 끈다(`consents.research`). 끄면 서버
  ///       `researchConsent` 트리거가 그 사용자 연구 보관 자료를 지운다.
  /// 인자: uid — 사용자 id
  ///       agreed — 동의하면 true
  ///       version — 지금 동의 버전(`consentVersions['research']`)
  /// 반환: 없음
  Future<void> saveResearchConsent(String uid, {required bool agreed, required String version}) =>
      user(uid).set({
        'consents': {'research': {'agreed': agreed, 'version': version, 'at': FieldValue.serverTimestamp()}},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
}
