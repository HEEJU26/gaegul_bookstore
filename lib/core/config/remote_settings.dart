import 'dart:async';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// 작성: 2026-11-29 16:14 · 박건준
/// 수정: 2026-12-01 15:45 · 박건준
/// 클래스: RemoteSettings
/// 목적: Remote Config 읽기. 11단계에서 앱의 AI 직접 호출을 모두 서버로
///       옮겨(대화 07, 이야기 카드 09, 추천·레시피 11) AI 모델 키는 없다.
///       나중에 쓸 앱 설정 값을 위해 Remote Config 연결만 남긴다(예전
///       `AiModels`).
/// 근거: 기획 — 04단계 지시 "Remote Config 연결", 11단계 결정 "AI 키는
///       템플릿·앱 기본값에서 빼고 Remote Config 자체는 남긴다". 키와
///       기본값은 저장소의 `remoteconfig.template.json`과 같아야 한다
abstract final class RemoteSettings {
  /// 작성: 2026-11-29 16:14 · 박건준
  /// 수정: 2026-12-01 15:45 · 박건준
  /// 변수: defaults
  /// 목적: 앱 안 기본값(지금은 키 없음).
  static const defaults = <String, Object>{};

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 변수: fetchTimeout
  /// 목적: 시작 때 Remote Config를 가져오는 시간 제한. 넘으면 기본값을 쓴다.
  /// 근거: 미확인 — 화면을 막지 않으려고 짧게 잡은 값
  static const fetchTimeout = Duration(seconds: 5);

  /// 작성: 2026-11-29 16:14 · 박건준
  /// 수정: 2026-12-01 15:45 · 박건준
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
      debugPrint('Remote Config를 가져오지 못해 기본값을 쓴다: $e');
    }
  }
}
