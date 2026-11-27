import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class SocialAuth {
  static const googleClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static Future<void>? _googleReady;

  static Future<void> initialize() async {}

  static Future<UserCredential> google() async {
    if (kIsWeb) {
      return FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
    }
    _googleReady ??= GoogleSignIn.instance.initialize(
      serverClientId: googleClientId.isEmpty ? null : googleClientId,
    ).catchError((Object error) {
      _googleReady = null;
      throw error;
    });
    await _googleReady;
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) throw StateError('Google ID token missing');
    return FirebaseAuth.instance.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  /// 탈퇴 전에 현재 Firebase 사용자 본인을 확인합니다. 새 로그인으로 대체하지 않습니다.
  static Future<void> reauthenticateForDeletion(User user) async {
    if (!user.providerData.any((p) => p.providerId == 'google.com')) {
      throw FirebaseAuthException(code: 'unsupported-provider',
        message: '현재 탈퇴 본인 확인은 구글 로그인 계정을 지원합니다.');
    }
    if (kIsWeb) {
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
    final account = await GoogleSignIn.instance.authenticate();
    final token = account.authentication.idToken;
    if (token == null) throw FirebaseAuthException(code: 'missing-id-token');
    // 다른 구글 계정을 고르면 Firebase가 user-mismatch로 거절합니다.
    await user.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: token));
  }

  static Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
    if (!kIsWeb && _googleReady != null) {
      try { await GoogleSignIn.instance.signOut(); } catch (_) {}
    }
  }
}
