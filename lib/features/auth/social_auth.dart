import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao_sdk;

import '../../core/data/draft_store.dart';
import '../../core/server/server_api.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 19:49 · 박건준
/// 클래스: SocialAuth
/// 목적: 소셜 로그인(Google·카카오)과 탈퇴 전 본인 확인, 로그아웃을 맡는다.
///       카카오는 SDK로 받은 카카오 토큰을 서버(`kakaoSignIn`)가 확인하고
///       돌려준 Firebase 커스텀 토큰으로 로그인한다(uid `kakao:{회원번호}`).
/// 근거: 기획 — 12단계 결정 "로그인 방식은 Google·카카오", "카카오 로그인 흐름"
class SocialAuth {
  /// 작성: 기존 개발팀
  /// 변수: googleClientId
  /// 목적: Google 로그인 서버 클라이언트 id. 실행할 때
  ///       `--dart-define`(`GOOGLE_WEB_CLIENT_ID`)으로 넣는다. 비어 있으면
  ///       플러그인 기본 설정을 쓴다.
  static const googleClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 변수: kakaoNativeAppKey
  /// 목적: 카카오 네이티브 앱 키. 실행 값(`config/dev.json`의
  ///       `KAKAO_NATIVE_APP_KEY`)으로 넣는다. 비어 있으면 카카오 로그인을
  ///       쓸 수 없다고 안내한다.
  static const kakaoNativeAppKey = String.fromEnvironment('KAKAO_NATIVE_APP_KEY');

  /// Google 로그인 플러그인 초기화 작업. 한 번만 하고, 실패하면 null로 되돌려
  /// 다음 시도 때 다시 초기화한다
  static Future<void>? _googleReady;

  /// 카카오 SDK를 초기화했으면 true
  static bool _kakaoReady = false;

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 함수: initKakao
  /// 목적: 카카오 SDK를 초기화한다. 앱 시작 때 한 번 부른다. 키가 없거나
  ///       웹이면 건너뛰고, 실패해도 앱은 띄운다(카카오 로그인만 안내).
  /// 반환: 없음
  static Future<void> initKakao() async {
    if (kIsWeb || kakaoNativeAppKey.isEmpty || _kakaoReady) return;
    try {
      // → 외부 API: 카카오 SDK 초기화
      await kakao_sdk.KakaoSdk.init(nativeAppKey: kakaoNativeAppKey);
      _kakaoReady = true;
    } catch (error) {
      debugPrint('Kakao SDK init failed: ${error.runtimeType}');
    }
  }

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 함수: isKakaoUser
  /// 목적: 카카오로 가입한 사용자인지 uid(`kakao:` 접두어)로 본다.
  /// 인자: uid — Firebase 사용자 id
  static bool isKakaoUser(String uid) => uid.startsWith('kakao:');

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 함수: isCanceled
  /// 목적: 사용자가 로그인 창을 닫은 오류인지 본다(Google canceled, 카카오
  ///       `CANCELED`·access_denied·선택 창 닫기). 이때는 오류 문구를 보이지
  ///       않는다.
  /// 인자: error — 로그인 중 난 오류
  static bool isCanceled(Object error) =>
      (error is GoogleSignInException && error.code == GoogleSignInExceptionCode.canceled) ||
      (error is PlatformException && error.code == 'CANCELED') ||
      (error is kakao_sdk.KakaoAuthException && error.error == kakao_sdk.AuthErrorCause.accessDenied) ||
      (error is kakao_sdk.KakaoClientException && error.reason == kakao_sdk.ClientErrorCause.cancelled);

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
    final idToken = await _googleIdToken();
    if (idToken == null) throw StateError('Google ID token missing');
    // → 외부 API: Firebase Authentication
    return FirebaseAuth.instance.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 함수: _googleIdToken
  /// 목적: Google 로그인 화면을 띄워 ID 토큰을 받는다(로그인·재인증 공통).
  /// 반환: ID 토큰. 없으면 null
  static Future<String?> _googleIdToken() async {
    _googleReady ??= GoogleSignIn.instance.initialize(
      serverClientId: googleClientId.isEmpty ? null : googleClientId,
    ).catchError((Object error) {
      _googleReady = null;
      throw error;
    });
    await _googleReady;
    // → 외부 API: Google 로그인
    final account = await GoogleSignIn.instance.authenticate();
    return account.authentication.idToken;
  }

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 함수: kakao
  /// 목적: 카카오 계정으로 Firebase에 로그인한다.
  ///       1. 카카오톡이 있으면 카카오톡으로, 없거나 카카오톡 로그인이
  ///          (취소 말고) 실패하면 카카오계정으로 로그인한다
  ///       2. 카카오 액세스 토큰을 서버 `kakaoSignIn`에 보내 커스텀 토큰을 받는다
  ///       3. 커스텀 토큰으로 Firebase에 로그인한다
  /// 반환: Firebase 로그인 결과. 키가 없거나 웹이면 `StateError`, 서버
  ///       실패는 `ServerException`, 취소는 `isCanceled`가 true인 오류
  /// 근거: 표준 — Kakao Developers Flutter "카카오 로그인"(카카오톡 설치 확인
  ///       후 카카오톡, 실패하면 카카오계정)
  static Future<UserCredential> kakao() async {
    final customToken = await _kakaoCustomToken();
    // → 외부 API: Firebase Authentication(커스텀 토큰)
    return FirebaseAuth.instance.signInWithCustomToken(customToken);
  }

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 함수: _kakaoCustomToken
  /// 목적: 카카오 로그인 → 서버 확인 → Firebase 커스텀 토큰(로그인·재인증
  ///       공통).
  /// 반환: 커스텀 토큰
  static Future<String> _kakaoCustomToken() async {
    if (kIsWeb || kakaoNativeAppKey.isEmpty) throw StateError('카카오 로그인 설정이 없어요.');
    await initKakao();
    if (!_kakaoReady) throw StateError('카카오 로그인을 준비하지 못했어요.');
    kakao_sdk.OAuthToken? token;
    // → 외부 API: 카카오 로그인
    if (await kakao_sdk.isKakaoTalkInstalled()) {
      try {
        token = await kakao_sdk.UserApi.instance.loginWithKakaoTalk();
      } catch (error) {
        if (isCanceled(error)) rethrow;
      }
    }
    token ??= await kakao_sdk.UserApi.instance.loginWithKakaoAccount();
    // → 로직 이동: ServerApi.call('kakaoSignIn')
    final result = await ServerApi.call('kakaoSignIn', {'accessToken': token.accessToken});
    final customToken = result['token'];
    if (customToken is! String || customToken.isEmpty) throw StateError('Kakao custom token missing');
    return customToken;
  }

  /// 작성: 2026-12-01 19:49 · 박건준
  /// 함수: customTokenUid
  /// 목적: 커스텀 토큰(JWT)의 uid를 읽는다. 재인증 때 다른 카카오 계정으로
  ///       바뀌지 않았는지 보려고 쓴다(서명 확인은 Firebase가 한다).
  /// 인자: token — 커스텀 토큰
  /// 반환: uid. 읽지 못하면 null
  static String? customTokenUid(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      final uid = payload is Map ? payload['uid'] : null;
      return uid is String ? uid : null;
    } catch (_) {
      return null;
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 19:49 · 박건준
  /// 함수: reauthenticateForDeletion
  /// 목적: 탈퇴 전에 지금 로그인한 사용자 본인인지 다시 확인해 로그인 시각을
  ///       새로 한다(서버는 5분 이내 로그인만 탈퇴를 받는다).
  ///       - Google: Google로 다시 확인(새 로그인으로 바꾸지 않는다)
  ///       - 카카오: 카카오 로그인 → `kakaoSignIn` → 같은 uid의 새 토큰으로
  ///         다시 로그인. 다른 카카오 계정이면 로그인하지 않는다
  /// 인자: user — 지금 로그인한 사용자
  /// 반환: 없음. 다른 계정이면 `user-mismatch`, 지원하지 않는 방식이면
  ///       `unsupported-provider`, 토큰이 없으면 `missing-id-token` 예외
  static Future<void> reauthenticateForDeletion(User user) async {
    if (isKakaoUser(user.uid)) {
      final customToken = await _kakaoCustomToken();
      if (customTokenUid(customToken) != user.uid) {
        throw FirebaseAuthException(code: 'user-mismatch', message: '지금 로그인한 카카오 계정으로 확인해 주세요.');
      }
      // → 외부 API: Firebase Authentication(같은 uid로 다시 로그인)
      await FirebaseAuth.instance.signInWithCustomToken(customToken);
      return;
    }
    if (!user.providerData.any((p) => p.providerId == 'google.com')) {
      throw FirebaseAuthException(code: 'unsupported-provider',
        message: '이 로그인 방식은 본인 확인을 지원하지 않아요.');
    }
    if (kIsWeb) {
      // → 외부 API: Google 로그인(웹 팝업)
      await user.reauthenticateWithPopup(GoogleAuthProvider());
      return;
    }
    final token = await _googleIdToken();
    if (token == null) throw FirebaseAuthException(code: 'missing-id-token');
    // → 외부 API: Firebase Authentication(재인증)
    await user.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: token));
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 19:33 · 박건준
  /// 함수: signOut
  /// 목적: 이 사용자의 임시 글을 지우고 Firebase에서 로그아웃한다. 앱에서
  ///       Google·카카오 로그인을 쓴 적이 있으면 그쪽도 로그아웃한다. 임시 글
  ///       삭제와 Google·카카오 로그아웃 실패는 무시한다.
  static Future<void> signOut() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final wasKakao = isKakaoUser(uid);
    if (uid.isNotEmpty) {
      // → 로직 이동: DraftStore.purgeUser()
      try { await DraftStore().purgeUser(uid); } catch (_) {}
    }
    await FirebaseAuth.instance.signOut();
    if (!kIsWeb && _googleReady != null) {
      try { await GoogleSignIn.instance.signOut(); } catch (_) {}
    }
    if (wasKakao && _kakaoReady) {
      // → 외부 API: 카카오 로그아웃(카카오 토큰 지우기)
      try { await kakao_sdk.UserApi.instance.logout(); } catch (_) {}
    }
  }
}
