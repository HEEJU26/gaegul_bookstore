import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// 작성: 기존 개발팀
/// 클래스: SocialAuth
/// 목적: 소셜 로그인(지금은 Google만)과 탈퇴 전 본인 확인, 로그아웃을 맡는다.
class SocialAuth {
  /// 작성: 기존 개발팀
  /// 변수: googleClientId
  /// 목적: Google 로그인 서버 클라이언트 id. 실행할 때
  ///       `--dart-define`(`GOOGLE_WEB_CLIENT_ID`)으로 넣는다. 비어 있으면
  ///       플러그인 기본 설정을 쓴다.
  static const googleClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// Google 로그인 플러그인 초기화 작업. 한 번만 하고, 실패하면 null로 되돌려
  /// 다음 시도 때 다시 초기화한다
  static Future<void>? _googleReady;

  /// 작성: 기존 개발팀
  /// 함수: initialize
  /// 목적: 본문이 비어 있고 부르는 곳도 없다. 초기화는 `google()`에서
  ///       처음 로그인할 때 한다.
  static Future<void> initialize() async {}

  /// 작성: 기존 개발팀
  /// 함수: google
  /// 목적: Google 계정으로 Firebase에 로그인한다. 웹은 팝업, 앱은 Google
  ///       로그인 화면에서 받은 ID 토큰으로 로그인한다.
  /// 반환: Firebase 로그인 결과. 사용자가 창을 닫으면
  ///       `GoogleSignInException`(canceled), 토큰이 없으면 `StateError`
  static Future<UserCredential> google() async {
    if (kIsWeb) {
      // → 외부 API: Google 로그인(웹 팝업)
      return FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
    }
    _googleReady ??= GoogleSignIn.instance.initialize(
      serverClientId: googleClientId.isEmpty ? null : googleClientId,
    ).catchError((Object error) {
      _googleReady = null;
      throw error;
    });
    await _googleReady;
    // → 외부 API: Google 로그인
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) throw StateError('Google ID token missing');
    // → 외부 API: Firebase Authentication
    return FirebaseAuth.instance.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  /// 작성: 기존 개발팀
  /// 함수: reauthenticateForDeletion
  /// 목적: 탈퇴 전에 지금 로그인한 Firebase 사용자 본인인지 Google로 다시
  ///       확인한다. 새 로그인으로 바꾸지 않는다.
  /// 인자: user — 지금 로그인한 사용자
  /// 반환: 없음. Google 계정이 아니면 `unsupported-provider`, 토큰이 없으면
  ///       `missing-id-token` 예외. 다른 Google 계정을 고르면 Firebase가
  ///       `user-mismatch`로 거절한다
  static Future<void> reauthenticateForDeletion(User user) async {
    if (!user.providerData.any((p) => p.providerId == 'google.com')) {
      throw FirebaseAuthException(code: 'unsupported-provider',
        message: '현재 탈퇴 본인 확인은 구글 로그인 계정을 지원합니다.');
    }
    if (kIsWeb) {
      // → 외부 API: Google 로그인(웹 팝업)
      await user.reauthenticateWithPopup(GoogleAuthProvider());
      return;
    }
    _googleReady ??= GoogleSignIn.instance.initialize(
      serverClientId: googleClientId.isEmpty ? null : googleClientId,
    ).catchError((Object error) {
      _googleReady = null;
      throw error;
    });
    await _googleReady;
    // → 외부 API: Google 로그인
    final account = await GoogleSignIn.instance.authenticate();
    final token = account.authentication.idToken;
    if (token == null) throw FirebaseAuthException(code: 'missing-id-token');
    // → 외부 API: Firebase Authentication(재인증)
    await user.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: token));
  }

  /// 작성: 기존 개발팀
  /// 함수: signOut
  /// 목적: Firebase에서 로그아웃하고, 앱에서 Google 로그인을 쓴 적이 있으면
  ///       Google 쪽도 로그아웃한다. Google 로그아웃 실패는 무시한다.
  static Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
    if (!kIsWeb && _googleReady != null) {
      try { await GoogleSignIn.instance.signOut(); } catch (_) {}
    }
  }
}
