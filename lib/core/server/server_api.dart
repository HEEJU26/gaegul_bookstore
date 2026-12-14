import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:uuid/uuid.dart';

/// 작성: 2026-11-29 17:06 · 박건준
/// 클래스: ServerException
/// 목적: 서버 함수 호출 실패. 화면에 그대로 보여 줄 안내 문구와 서버 오류
///       코드를 담는다.
class ServerException implements Exception {
  /// 작성: 2026-11-29 17:06 · 박건준
  /// 함수: ServerException
  /// 목적: 예외를 만든다.
  /// 인자: code — 서버 오류 코드(`unavailable`, `resource-exhausted` 등)
  ///       message — 화면에 보여 줄 안내 문구
  const ServerException(this.code, this.message);
  final String code, message;

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 함수: needsLogin
  /// 목적: 다시 로그인해야 하는 오류인지 알려 준다. 부르는 화면이 로그인
  ///       화면으로 보낼 때 쓴다.
  bool get needsLogin => code == 'unauthenticated';

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 함수: toString
  /// 목적: 예외를 문자열로 바꾸면 안내 문구가 나오게 한다.
  @override
  String toString() => message;
}

/// 작성: 2026-11-29 17:06 · 박건준
/// 클래스: ServerApi
/// 목적: 서버 함수(Cloud Functions, 서울 리전) 호출을 한곳에서 맡는다. 앱의
///       모든 서버 호출은 이 클래스를 거친다.
///       - 요청마다 `requestId`(UUID v4)를 넣는다. 서버는 이 값으로 같은
///         요청을 한 번만 처리한다
///       - 서버 오류를 `ServerException`(안내 문구)으로 바꾼다
/// 근거: 기획 — 05단계 결정 "앱에 돌려주는 오류" 표, 서버의
///       `functions/src/core/guarded_call.ts`
abstract final class ServerApi {
  /// 작성: 2026-11-29 17:06 · 박건준
  /// 변수: region
  /// 목적: 서버 함수 리전. 서버의 `REGION`과 같아야 한다.
  static const region = 'asia-northeast3';

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 변수: messages
  /// 목적: 서버 오류 코드별 기본 안내 문구(존댓말, 15f). 서버가 한국어
  ///       문구를 보내면 그 문구를 먼저 쓴다. kill switch("개굴이가 잠깐
  ///       쉬는 중이야…")와 함수별 입력 오류는 서버 문구로 온다. 기기가 인터넷에 연결되지 않아도
  ///       `unavailable`이 오므로 그 기본 문구는 연결 안내다.
  static const messages = <String, String>{
    'unavailable': '서버에 연결하지 못했어요. 인터넷 연결을 확인해 주세요.',
    'resource-exhausted': '조금 천천히! 잠시 뒤에 다시 해 주세요.',
    'unauthenticated': '로그인이 필요해요. 다시 로그인해 주세요.',
    'invalid-argument': '요청 정보가 이상해요. 화면을 닫았다가 다시 해 주세요.',
    'deadline-exceeded': '답이 늦어지고 있어요. 잠시 뒤에 다시 해 주세요.',
    'aborted': '같은 요청을 처리하고 있어요. 잠시 뒤에 다시 해 주세요.',
    'internal': '개굴이가 잠깐 헤맸어요. 잠시 뒤에 다시 해 주세요.',
  };

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 변수: fallbackMessage
  /// 목적: 표에 없는 오류의 안내 문구.
  static const fallbackMessage = '서버에 연결하지 못했어요. 잠시 뒤에 다시 해 주세요.';

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 함수: newRequestId
  /// 목적: 새 요청 id(UUID v4)를 만든다.
  static String newRequestId() => const Uuid().v4();

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 함수: describe
  /// 목적: 서버 오류 코드와 문구를 화면 안내 문구로 바꾼다. 서버가 보낸 문구에
  ///       한글이 있으면 그 문구를, 없으면(연결 실패 등 영어 문구) 코드별 기본
  ///       문구를 쓴다.
  /// 인자: code — 오류 코드
  ///       message — 서버나 SDK가 준 문구. 없으면 null
  /// 반환: 화면 안내 문구를 담은 예외
  static ServerException describe(String code, String? message) {
    final serverText = message?.trim() ?? '';
    final korean = RegExp(r'[가-힣]').hasMatch(serverText);
    return ServerException(code, korean ? serverText : messages[code] ?? fallbackMessage);
  }

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 함수: call
  /// 목적: 서버 callable 함수를 부른다.
  /// 인자: name — 함수 이름
  ///       data — 보낼 값(`requestId`는 넣지 않아도 된다)
  ///       timeout — 응답 대기 시간
  ///       requestId — 같은 요청을 다시 보낼 때 쓸 id. 없으면 새로 만든다
  /// 반환: 서버 결과(JSON 맵)
  ///       실패하면 `ServerException`. 시간 초과도 `deadline-exceeded`로
  ///       바꾼다
  static Future<Map<String, dynamic>> call(String name, Map<String, dynamic> data,
      {Duration timeout = const Duration(seconds: 20), String? requestId}) async {
    final payload = {...data, 'requestId': requestId ?? newRequestId()};
    try {
      final callable = FirebaseFunctions.instanceFor(region: region)
          .httpsCallable(name, options: HttpsCallableOptions(timeout: timeout));
      // → 외부 API: Cloud Functions
      final result = await callable.call<Object?>(payload).timeout(timeout + const Duration(seconds: 2));
      final value = jsonValue(result.data);
      if (value is! Map<String, dynamic>) throw describe('internal', null);
      return value;
    } on FirebaseFunctionsException catch (e) {
      throw describe(e.code, e.message);
    } on TimeoutException {
      throw describe('deadline-exceeded', null);
    }
  }

  /// 작성: 2026-11-29 17:06 · 박건준
  /// 함수: jsonValue
  /// 목적: 플러그인이 돌려준 값(`Map<Object?, Object?>` 등)을 JSON 모양
  ///       (`Map<String, dynamic>`, `List<dynamic>`)으로 바꾼다.
  /// 인자: value — 받은 값
  /// 반환: 바꾼 값
  static Object? jsonValue(Object? value) {
    if (value is Map) {
      return {for (final entry in value.entries) '${entry.key}': jsonValue(entry.value)};
    }
    if (value is List) return [for (final item in value) jsonValue(item)];
    return value;
  }
}
