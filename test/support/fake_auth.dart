import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';

// 플랫폼 인터페이스는 firebase_auth·firebase_core가 함께 가져온다(가짜 로그인용)
// ignore_for_file: depend_on_referenced_packages

/// 작성: 2026-12-15 10:34 · 박건준
/// 함수: installFakeAuth
/// 목적: 테스트에서 Firebase를 가짜로 띄우고 늘 u1로 로그인한 상태로 둔다.
///       앱 셸·대화 화면이 `FirebaseAuth.instance`로 로그인 사용자를 읽을 때
///       쓴다(15j). `setUpAll`에서 한 번 부른다.
Future<void> installFakeAuth() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  await Firebase.initializeApp();
  FirebaseAuthPlatform.instance = FakeAuthPlatform();
}

/// 작성: 2026-12-15 10:34 · 박건준
/// 클래스: FakeAuthPlatform
/// 목적: 가짜 로그인 플랫폼. 늘 u1로 로그인한 상태다.
class FakeAuthPlatform extends FirebaseAuthPlatform {
  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: FakeAuthPlatform
  /// 목적: 가짜 로그인 플랫폼을 만든다.
  FakeAuthPlatform() : super();

  /// 로그인한 사용자(u1)
  late final UserPlatform _user = _FakeUser(this);

  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: delegateFor
  /// 목적: 앱마다 같은 가짜 플랫폼을 준다.
  /// 인자: app — Firebase 앱
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: setInitialValues
  /// 목적: 처음 값은 받지 않는다.
  /// 인자: currentUser — 쓰지 않는다
  ///       languageCode — 쓰지 않는다
  @override
  FirebaseAuthPlatform setInitialValues({InternalUserDetails? currentUser, String? languageCode}) => this;

  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: currentUser
  /// 목적: 지금 사용자(u1).
  @override
  UserPlatform? get currentUser => _user;

  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: currentUser
  /// 목적: 사용자는 바꾸지 않는다.
  /// 인자: userPlatform — 쓰지 않는다
  @override
  set currentUser(UserPlatform? userPlatform) {}

  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: authStateChanges
  /// 목적: 로그인 상태(늘 u1).
  @override
  Stream<UserPlatform?> authStateChanges() => Stream.value(_user);
}

/// 작성: 2026-12-15 10:34 · 박건준
/// 클래스: _FakeUser
/// 목적: 가짜 로그인 사용자(u1).
class _FakeUser extends UserPlatform {
  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: _FakeUser
  /// 목적: u1 사용자 값을 만든다.
  /// 인자: auth — 가짜 로그인 플랫폼
  _FakeUser(FirebaseAuthPlatform auth) : super(auth, _FakeMultiFactor(auth), InternalUserDetails(
    userInfo: InternalUserInfo(uid: 'u1', isAnonymous: false, isEmailVerified: true),
    providerData: const []));
}

/// 작성: 2026-12-15 10:34 · 박건준
/// 클래스: _FakeMultiFactor
/// 목적: 가짜 다단계 인증(쓰지 않는다).
class _FakeMultiFactor extends MultiFactorPlatform {
  /// 작성: 2026-12-15 10:34 · 박건준
  /// 함수: _FakeMultiFactor
  /// 목적: 가짜 다단계 인증을 만든다.
  /// 인자: auth — 가짜 로그인 플랫폼
  _FakeMultiFactor(super.auth);
}
