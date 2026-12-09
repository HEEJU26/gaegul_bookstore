import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/data/user_repository.dart';
import 'package:gaegulbook/features/profile/profile_edit_page.dart';

/// 작성: 2026-12-09 12:03 · 박건준
/// 클래스: _FakeUser
/// 목적: 테스트용 로그인 사용자. 표시 이름 바꾸기만 기록한다.
class _FakeUser implements User {
  /// 작성: 2026-12-09 12:03 · 박건준
  /// 함수: _FakeUser
  /// 목적: 사용자를 만든다.
  /// 인자: displayName — 처음 표시 이름
  _FakeUser(this.displayName);

  @override
  String? displayName;

  /// 표시 이름을 바꾼 횟수
  int updates = 0;

  /// 작성: 2026-12-09 12:03 · 박건준
  /// 함수: uid
  /// 목적: 사용자 id(늘 u1).
  @override
  String get uid => 'u1';

  /// 작성: 2026-12-09 12:03 · 박건준
  /// 함수: updateDisplayName
  /// 목적: 표시 이름을 바꾸고 횟수를 센다.
  /// 인자: displayName — 새 표시 이름
  @override
  Future<void> updateDisplayName(String? displayName) async {
    updates++;
    this.displayName = displayName;
  }

  /// 작성: 2026-12-09 12:03 · 박건준
  /// 함수: noSuchMethod
  /// 목적: 쓰지 않는 기능은 부르면 실패하게 둔다.
  /// 인자: invocation — 부른 기능
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 작성: 2026-12-09 12:03 · 박건준
/// 함수: main
/// 목적: 내 정보 수정의 닉네임 저장이 가입 정보(`users/{uid}.nickname`)와
///       Firebase 표시 이름을 함께 바꾸고, 다른 가입 정보는 그대로 두는지
///       확인한다.
void main() {
  test('닉네임을 바꾸면 users/{uid}.nickname과 표시 이름을 함께 바꾸고 다른 필드는 남긴다', () async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1').set({'nickname': '개굴', 'signupStep': 8, 'taste': {'emotions': ['설렘']}});
    final user = _FakeUser('개굴');
    await saveProfileName(user, '  청개굴 ', repository: UserRepository(firestore: db));
    final data = (await db.doc('users/u1').get()).data()!;
    expect(data['nickname'], '청개굴');
    expect(data['signupStep'], 8);
    expect(data['taste'], {'emotions': ['설렘']});
    expect(data['updatedAt'], isNotNull);
    expect(user.displayName, '청개굴');
    expect(user.updates, 1);
  });

  test('가입 정보와 표시 이름이 이미 같으면 아무것도 바꾸지 않는다', () async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1').set({'nickname': '개굴'});
    final user = _FakeUser('개굴');
    await saveProfileName(user, '개굴', stored: '개굴', repository: UserRepository(firestore: db));
    expect((await db.doc('users/u1').get()).data()!.containsKey('updatedAt'), isFalse);
    expect(user.updates, 0);
  });

  test('표시 이름만 옛 값이어도 가입 정보 닉네임으로 맞춘다', () async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1').set({'nickname': '개굴'});
    final user = _FakeUser('옛이름');
    await saveProfileName(user, '개굴', stored: '개굴', repository: UserRepository(firestore: db));
    expect(user.displayName, '개굴');
    expect(user.updates, 1);
  });
}
