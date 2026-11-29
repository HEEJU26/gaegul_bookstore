import 'dart:async';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// 작성: 2026-11-27 15:17 · 박건준
/// 수정: 2026-11-29 16:14 · 박건준
/// 변수: geminiModel
/// 목적: 앱이 Firebase AI Logic으로 부르는 Gemini 모델의 앱 안 기본값.
///       Remote Config 값을 받지 못했거나 비어 있으면 이 값을 쓴다.
/// 근거: 미확인 — 기존 코드 네 곳에 같은 값이 적혀 있었고, 이 모델을 고른
///       이유는 코드·문서에서 찾을 수 없다
const geminiModel = 'gemini-3.5-flash-lite';

/// 작성: 2026-11-29 16:14 · 박건준
/// 클래스: AiModels
/// 목적: 기능별 Gemini 모델 이름을 Remote Config에서 읽는다. 키는 쓰는 곳마다
///       하나씩이고(대화·이야기 초안·AI 도서 레시피·추천 이유), 기본값은 모두
///       `geminiModel`이다. 콘솔에서 값을 바꾸면 앱을 새로 내지 않고 모델을
///       바꿀 수 있다.
/// 근거: 기획 — 04단계 지시 "AI 모델명을 Remote Config로 관리". 키와 기본값은
///       저장소의 `remoteconfig.template.json`과 같아야 한다
abstract final class AiModels {
  /// 작성: 2026-11-29 16:14 · 박건준
  /// 변수: chatKey, draftKey, recipeKey, recommendationKey
  /// 목적: Remote Config 키 이름.
  static const chatKey = 'ai_model_chat'; // 개굴이 대화
  static const draftKey = 'ai_model_draft'; // 이야기 초안
  static const recipeKey = 'ai_model_recipe'; // AI 도서 레시피
  static const recommendationKey = 'ai_model_recommendation'; // 추천 이유

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 변수: defaults
  /// 목적: 앱 안 기본값. 키마다 `geminiModel`.
  static const defaults = <String, Object>{
    chatKey: geminiModel,
    draftKey: geminiModel,
    recipeKey: geminiModel,
    recommendationKey: geminiModel,
  };

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 변수: fetchTimeout
  /// 목적: 시작 때 Remote Config를 가져오는 시간 제한. 넘으면 기본값을 쓴다.
  /// 근거: 미확인 — 화면을 막지 않으려고 짧게 잡은 값
  static const fetchTimeout = Duration(seconds: 5);

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 함수: chat
  /// 목적: 개굴이 대화에 쓸 모델 이름을 돌려준다.
  static String get chat => _value(chatKey);

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 함수: draft
  /// 목적: 이야기 초안에 쓸 모델 이름을 돌려준다.
  static String get draft => _value(draftKey);

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 함수: recipe
  /// 목적: AI 도서 레시피에 쓸 모델 이름을 돌려준다.
  static String get recipe => _value(recipeKey);

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 함수: recommendation
  /// 목적: 추천 이유 작성에 쓸 모델 이름을 돌려준다.
  static String get recommendation => _value(recommendationKey);

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 함수: _value
  /// 목적: Remote Config 값을 읽는다.
  /// 인자: key — Remote Config 키
  /// 반환: 받은 값. 비었거나 Firebase가 준비되지 않았으면(테스트 등)
  ///       `geminiModel`
  static String _value(String key) {
    try {
      final value = FirebaseRemoteConfig.instance.getString(key).trim();
      return value.isEmpty ? geminiModel : value;
    } catch (_) {
      return geminiModel;
    }
  }

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 함수: load
  /// 목적: 기본값을 넣고 Remote Config를 가져와 적용한다. 앱 시작 때 기다리지
  ///       않고 부른다. 실패하거나 `fetchTimeout`을 넘으면 기본값이나 지난번에
  ///       받은 값을 쓴다.
  ///       - 다시 가져오는 간격: 디버그 5분, 출시 1시간
  /// 반환: 없음. 오류를 밖으로 던지지 않는다
  /// 근거: 표준 — Firebase Remote Config 문서의 가져오기 간격 권장값
  static Future<void> load() async {
    try {
      final config = FirebaseRemoteConfig.instance;
      await config.setDefaults(defaults);
      await config.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: fetchTimeout,
        minimumFetchInterval: kDebugMode ? const Duration(minutes: 5) : const Duration(hours: 1),
      ));
      // → 외부 API: Firebase Remote Config
      await config.fetchAndActivate().timeout(fetchTimeout);
    } catch (e) {
      debugPrint('Remote Config를 가져오지 못해 기본 모델을 쓴다: $e');
    }
  }
}
