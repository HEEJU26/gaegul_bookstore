import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../../core/analytics/app_events.dart';
import '../../core/data/firestore_paths.dart';
import '../../core/data/session_repository.dart';
import '../../core/server/server_api.dart';
import 'gaegul_tone.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:24 · 박건준
/// 클래스: ReadingApi
/// 목적: 대화·이야기 카드 요청 처리. 모두 서버를 거친다(앱의 AI 직접 호출 없음).
///       - start: 서버 `startSession`으로 대화 세션을 연다(id는 앱이 만든다)
///       - chat: 서버 `chatTurn`이 위기 판정·답 생성·저장을 한다
///       - endSession: 서버가 여운 질문을 남기고 하루 카드를 자동으로 만든다
///       - buildCard: 서버 `buildCard`가 하루 카드·책 카드를 만든다
///       대화 메시지는 세션(`users/{uid}/sessions`)에 있고, `loadConversation`이
///       세션 필드와 메시지를 합쳐 화면에 준다.
/// 근거: 기획 — 최종기획서 3장 "AI 호출: 서버 경유", 07·09단계 결정
class ReadingApi {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 16:22 · 박건준
  /// 함수: id
  /// 목적: Firestore 자동 id 하나를 만든다(문서는 만들지 않는다). 새 대화
  ///       세션 id로 쓴다.
  /// 인자: uid — 사용자 id
  static String id(String uid) => FirestorePaths.newId(uid);

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-02 00:03 · 박건준
  /// 함수: _uid
  /// 목적: 로그인한 사용자 id를 돌려준다.
  /// 반환: 사용자 id. 로그인하지 않았으면 `StateError`
  static String _uid() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('로그인하고 다시 해 줘.');
    return uid;
  }

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: loadConversation
  /// 목적: 서버에서 세션 문서와 메시지를 읽어 하나로 합친다.
  ///       - 세션 필드(`bookId`, `bookTitle`, `author`, `mode`, `entryId`,
  ///         `bookKey`, `status`, `preview` 등)
  ///       - `messages`: 세션 메시지(순서대로)
  ///       - `crisisLocked`: 위기 안내로 대화가 잠겼으면 true
  /// 인자: uid — 사용자 id
  ///       sessionId — 세션 id
  /// 반환: 합친 맵. 세션이 없으면 null
  static Future<Map<String, dynamic>?> loadConversation(String uid, String sessionId) async {
    final session = await SessionRepository().read(uid, sessionId);
    if (session.data == null) return null;
    return {...session.data!, 'messages': session.messages, 'crisisLocked': session.locked};
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-01 14:30 · 박건준
  /// 함수: start
  /// 목적: 대화 세션을 연다(서버 `startSession`). 같은 id로 다시 부르면 서버가
  ///       있는 세션을 그대로 돌려준다.
  /// 인자: sessionId — 세션 id(`id`로 만든다)
  ///       bookId — 서재 책 문서 id
  ///       mode — daily(읽는 동안) 또는 completion(다 읽은 뒤 마무리 대화)
  ///       continueFrom — 어제 이야기 이어서: 이전 세션 id
  ///       todayResume — 오늘 기록 이어서 하기면 true
  /// 반환: 열 세션 id. 오늘 기록을 다시 열면 보낸 id와 다를 수 있다
  static Future<String> start({required String sessionId, required String bookId, String mode = 'daily',
      String? continueFrom, bool todayResume = false}) async {
    _uid();
    final tone = await GaegulTone.load(); // 사용자가 고른 개굴이 성격(기기 저장)
    try {
      // → 외부 API: 서버 startSession
      final result = await ServerApi.call('startSession', {'sessionId': sessionId, 'bookId': bookId, 'tone': tone.id,
        'mode': mode, 'continueFrom': ?continueFrom, if (todayResume) 'todayResume': true});
      AppEvents.storyStarted();
      final opened = result['sessionId'];
      return opened is String && opened.isNotEmpty ? opened : sessionId;
    } catch (e) {
      _logFailure(e, 'start');
      rethrow;
    }
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 수정: 2026-12-02 08:46 · 박건준
  /// 함수: chat
  /// 목적: 대화 한 턴을 보낸다(서버 `chatTurn`). 다시 보낼 때는 같은
  ///       requestId를 써서 서버가 한 번만 처리한다.
  /// 인자: sessionId — 세션 id
  ///       message — 사용자 말(1~1,500자)
  ///       choiceIndex — 선택지를 눌렀으면 그 순번
  ///       requestId — 요청 id(UUID)
  ///       locked — 위기 안내로 잠긴 대화면 true(보내지 않는다)
  /// 근거: 기획 — 12d 생각 모델·긴 설명 답. 서버 chatTurn 시간 제한 150초보다
  ///       조금 길게 기다린다(160초)
  static Future<void> chat({required String sessionId, required String message, int? choiceIndex,
      required String requestId, bool locked = false}) async {
    _uid();
    if (locked) throw StateError('오늘 대화는 여기서 멈췄어. 대화 마치기를 눌러 줘.');
    final text = message.trim();
    if (text.isEmpty || text.length > 1500) throw StateError('답은 1~1500자로 써 줘.');
    final tone = await GaegulTone.load();
    try {
      // → 외부 API: 서버 chatTurn
      await ServerApi.call('chatTurn', {'sessionId': sessionId, 'message': text, 'choiceIndex': ?choiceIndex,
        'tone': tone.id}, requestId: requestId, timeout: const Duration(seconds: 160));
      AppEvents.chatTurnCompleted();
    } catch (e) {
      _logFailure(e, 'chat');
      rethrow;
    }
  }

  /// 작성: 2026-11-30 19:21 · 박건준
  /// 수정: 2026-12-02 08:46 · 박건준
  /// 함수: endSession
  /// 목적: 대화 세션을 마친다(서버가 여운 질문·최종 요약을 저장하고, 실제
  ///       감상이 있으면 하루 카드를 자동으로 만든다). 대화 화면을 떠날 때
  ///       부른다. 실패해도 화면 흐름을 막지 않도록 오류를 밖으로 던지지 않는다.
  /// 인자: sessionId — 세션 id
  static Future<void> endSession(String sessionId) async {
    try {
      // → 외부 API: 서버 endSession
      await ServerApi.call('endSession', {'sessionId': sessionId}, timeout: const Duration(seconds: 130));
    } catch (e) {
      if (kDebugMode) debugPrint('[READING_AI] endSession 실패 ${e.runtimeType}');
    }
  }

  /// 작성: 2026-12-09 19:28 · 박건준
  /// 함수: reportReply
  /// 목적: 개굴이 말을 신고한다(서버 `reportReply`). 서버가 본인 세션의 개굴이
  ///       말인지 확인하고 답 사본·사유·메모만 남긴다(사용자 말은 보내지
  ///       않는다). 같은 말을 두 번 신고해도 한 번만 남는다.
  /// 인자: sessionId — 세션 id
  ///       order — 메시지 순서
  ///       reason — 사유(inappropriate·incorrect·dangerous·other)
  ///       note — 메모(선택, 200자)
  /// 반환: 없음. 실패하면 예외
  static Future<void> reportReply({required String sessionId, required int order, required String reason,
      String note = ''}) async {
    // → 외부 API: 서버 reportReply
    await ServerApi.call('reportReply', {'sessionId': sessionId, 'order': order, 'reason': reason, 'note': note},
        timeout: const Duration(seconds: 40));
  }

  /// 작성: 2026-12-01 02:24 · 박건준
  /// 함수: buildCard
  /// 목적: 이야기 카드를 만들거나 갱신한다(서버 `buildCard`). 서버가 카드
  ///       문서의 단계(`buildStage`)를 바꾸므로 화면은 문서를 구독해 진행을
  ///       보여 준다.
  /// 인자: kind — daily(하루 카드) 또는 book(책 카드)
  ///       id — 하루 카드 id 또는 책 카드 키
  ///       apply — 하루 카드: 보류한 새 대화 내용을 반영하면 true
  ///       edit — 책 카드: 사용자가 고친 제목·요약·본문(새 판)
  ///       requestId — 같은 요청을 다시 보낼 때의 요청 id
  /// 반환: 서버 결과(`status`: ready·pending·building·skipped·failed)
  static Future<Map<String, dynamic>> buildCard({required String kind, required String id, bool apply = false,
      Map<String, String>? edit, String? requestId}) async {
    _uid();
    try {
      // → 외부 API: 서버 buildCard
      final result = await ServerApi.call('buildCard', {'kind': kind, 'id': id, if (apply) 'apply': true,
        'edit': ?edit}, requestId: requestId, timeout: const Duration(seconds: 120));
      if (result['status'] == 'ready') AppEvents.cardCreated();
      return result;
    } catch (e) {
      _logFailure(e, 'buildCard');
      rethrow;
    }
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:24 · 박건준
  /// 함수: _logFailure
  /// 목적: 개발 빌드에서 실패 종류를 기록한다. 사용자 말·카드 내용·키는 남기지
  ///       않는다(오류 종류와 요청 이름만).
  /// 인자: error — 받은 오류
  ///       action — 요청 이름
  static void _logFailure(Object error, String action) {
    if (!kDebugMode) return;
    final code = error is ServerException ? error.code : error is FirebaseException ? error.code : '';
    debugPrint('[READING_AI] FAILED action=$action type=${error.runtimeType} code=$code');
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-30 20:29 · 박건준
  /// 함수: canRetry
  /// 목적: 같은 요청을 다시 보내면 해결될 수 있는 오류인지 판단한다. 입력·기록
  ///       충돌(`StateError`)은 다시 보내도 같으므로 입력 잠금을 푼다.
  /// 인자: e — 받은 오류
  /// 반환: 다시 보낼 만하면 true
  static bool canRetry(Object e) => e is! StateError && !(e is ServerException &&
      const ['invalid-argument', 'failed-precondition', 'not-found', 'unauthenticated'].contains(e.code));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 00:05 · 박건준
  /// 함수: conversationError
  /// 목적: 대화 중 오류를 개굴이 말투(반말) 안내로 바꾼다. 다시 보내면 될 수
  ///       있는 오류면 사용자가 쓴 말은 화면에 남아 있다고 알린다.
  /// 인자: e — 받은 오류
  /// 반환: 안내 문구
  static String conversationError(Object e) {
    if (e is ServerException) {
      // 다시 보내면 될 수 있는 오류(연결·시간 초과·서버·쉬는 중)는 쓴 말이 남아 있다고 덧붙인다
      const transient = ['unavailable', 'deadline-exceeded', 'internal', 'resource-exhausted', 'aborted'];
      return transient.contains(e.code) ? '${e.message} 네 말은 이 화면에 그대로 있어.' : e.message;
    }
    if (e is StateError) {
      if (e.message == 'signed out') return '로그인이 바뀌었어. 홈에서 다시 열어 줘.';
      if (e.message == 'missing') return '이 대화를 찾지 못했어. 홈에서 다시 열어 줄래?';
      return e.message.toString();
    }
    if (e is TimeoutException) return '답이 늦어서 잠깐 멈췄어. 네 말은 이 화면에 그대로 있어.';
    if (e is FirebaseException && e.code == 'permission-denied') {
      return '대화를 저장할 수 없었어. 네 말은 이 화면에 그대로 있어.';
    }
    return '앗, 연결이 잠깐 끊겼어. 네 말은 이 화면에 그대로 있어.';
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 00:03 · 박건준
  /// 함수: error
  /// 목적: 요청 오류를 화면 안내 문구로 바꾼다(서버 안내, 입력·상태, 시간 초과,
  ///       로그인·권한·연결).
  /// 인자: e — 받은 오류
  /// 반환: 안내 문구
  static String error(Object e) {
    if (e is ServerException) return e.message;
    if (e is StateError) {
      if (e.message == 'signed out') return '로그인 계정이 바뀌었어. 홈에서 다시 로그인해 줘.';
      if (e.message == 'missing') return '대화 기록을 찾지 못했어. 홈에서 책을 다시 열어 줘.';
      return e.message.toString();
    }
    if (e is TimeoutException) return '답이 늦어지고 있어. 잠시 뒤에 다시 해 줘.';
    if (e is FirebaseException) {
      if (e.code == 'unauthenticated') return '로그인이 끝났어. 다시 로그인해 줘.';
      if (e.code == 'permission-denied') return '기록을 읽거나 저장할 권한이 없어. 다시 로그인해 줘.';
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        return '연결하지 못했어. 인터넷 연결을 확인하고 다시 해 줘.';
      }
    }
    if (kDebugMode) return '요청에 실패했어. Run 콘솔의 READING_AI 기록을 확인해 줘. (${e.runtimeType})';
    return '연결하지 못했어. 인터넷 연결을 확인하고 다시 해 줘.';
  }
}
