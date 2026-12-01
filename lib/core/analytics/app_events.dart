import 'dart:async';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// 작성: 2026-11-29 16:17 · 박건준
/// 클래스: AppEvents
/// 목적: Firebase Analytics 핵심 이벤트를 한곳에서 정한다. 화면·서비스 코드는
///       이 클래스의 함수만 부른다.
///       - 이벤트에는 사용자의 말·책 제목 같은 내용을 넣지 않는다
///       - 보내기 실패는 무시한다(앱 동작을 막지 않는다)
/// 근거: 기획 — 04단계 지시 "핵심 이벤트 4개(가입 완료, 오늘의 이야기 시작,
///       대화 턴, 카드 생성)"
abstract final class AppEvents {
  /// 작성: 2026-11-29 16:17 · 박건준
  /// 변수: signUp, storyStart, chatTurn, cardCreate
  /// 목적: 이벤트 이름. `sign_up`은 Analytics 권장 이벤트 이름이다.
  static const signUp = 'sign_up'; // 가입 완료
  static const storyStart = 'story_start'; // 오늘의 이야기 시작
  static const chatTurn = 'chat_turn'; // 대화 턴(사용자 말 한 번과 개굴이 답)
  static const cardCreate = 'card_create'; // 이야기 카드 생성(초안 완성)

  /// 작성: 2026-11-29 16:17 · 박건준
  /// 함수: signUpCompleted
  /// 목적: 가입 절차(약관·닉네임·취향·첫 책)를 마쳤을 때 기록한다.
  /// 인자: method — 로그인 방식(google·kakao)
  static void signUpCompleted({String method = 'google'}) =>
      _log(signUp, {'method': method});

  /// 작성: 2026-11-29 16:17 · 박건준
  /// 함수: storyStarted
  /// 목적: 새 이야기(대화) 문서를 만들었을 때 기록한다.
  static void storyStarted() => _log(storyStart);

  /// 작성: 2026-11-29 16:17 · 박건준
  /// 함수: chatTurnCompleted
  /// 목적: 사용자 말을 보내고 개굴이 답까지 저장했을 때 기록한다.
  static void chatTurnCompleted() => _log(chatTurn);

  /// 작성: 2026-11-29 16:17 · 박건준
  /// 함수: cardCreated
  /// 목적: 대화로 이야기 카드 초안을 만들었을 때 기록한다.
  static void cardCreated() => _log(cardCreate);

  /// 작성: 2026-11-29 16:17 · 박건준
  /// 함수: _log
  /// 목적: 이벤트를 기다리지 않고 보낸다. Firebase가 준비되지 않았거나(테스트 등)
  ///       보내기에 실패하면 디버그 콘솔에만 남긴다.
  /// 인자: name — 이벤트 이름
  ///       parameters — 이벤트 값. 없으면 null
  static void _log(String name, [Map<String, Object>? parameters]) {
    try {
      // → 외부 API: Firebase Analytics
      unawaited(FirebaseAnalytics.instance
          .logEvent(name: name, parameters: parameters)
          .catchError((Object e) => debugPrint('Analytics 이벤트 $name 실패: $e')));
    } catch (e) {
      debugPrint('Analytics 이벤트 $name 실패: $e');
    }
  }
}
