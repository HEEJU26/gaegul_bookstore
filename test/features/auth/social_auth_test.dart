import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/features/auth/social_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// 작성: 2026-12-01 19:52 · 박건준
/// 함수: main
/// 목적: 소셜 로그인 도움 함수(카카오 사용자 판별, 커스텀 토큰 uid 읽기,
///       로그인 취소 판별)를 확인한다.
void main() {
  /// 서명 없는 가짜 JWT(본문만 의미가 있다)
  String jwt(Map<String, Object?> payload) =>
      'e30.${base64Url.encode(utf8.encode(jsonEncode(payload))).replaceAll('=', '')}.sig';

  test('카카오 사용자는 uid가 kakao:로 시작한다', () {
    expect(SocialAuth.isKakaoUser('kakao:1234567'), isTrue);
    expect(SocialAuth.isKakaoUser('google-uid'), isFalse);
  });

  test('커스텀 토큰에서 uid를 읽고, 형식이 틀리면 null이다(재인증 때 다른 계정 막기)', () {
    expect(SocialAuth.customTokenUid(jwt({'uid': 'kakao:1234567'})), 'kakao:1234567');
    expect(SocialAuth.customTokenUid(jwt({'sub': 'x'})), isNull);
    expect(SocialAuth.customTokenUid('not-a-token'), isNull);
    expect(SocialAuth.customTokenUid('a.@@@.c'), isNull);
  });

  test('사용자가 로그인 창을 닫은 오류만 취소로 본다', () {
    expect(SocialAuth.isCanceled(PlatformException(code: 'CANCELED')), isTrue);
    expect(SocialAuth.isCanceled(const GoogleSignInException(code: GoogleSignInExceptionCode.canceled)), isTrue);
    expect(SocialAuth.isCanceled(PlatformException(code: 'UNKNOWN')), isFalse);
    expect(SocialAuth.isCanceled(StateError('x')), isFalse);
  });
}
