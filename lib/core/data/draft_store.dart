import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 2026-12-09 19:32 · 박건준
/// 클래스: DraftStore
/// 목적: 쓰다 만 글(임시 글)을 기기에만 저장한다. 대화 입력칸은 세션마다
///       (`draft_{sessionId}`), 하루 카드·책 카드 글 고치기는 카드마다
///       (`draft_daily_{entryId}`, `draft_book_{bookKey}`) 한 개씩 둔다.
///       값은 `{uid, fields, savedAt}` JSON이고, 다른 사용자의 글은 읽지
///       않는다.
/// 근거: 기획 — 13단계 "임시 저장": 보내거나 저장·취소하면 지우고, 7일 지난
///       글은 앱 시작 때, 로그아웃·탈퇴 때는 그 사용자 글을 지운다
class DraftStore {
  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: DraftStore
  /// 목적: 임시 글 저장소를 만든다.
  /// 인자: prefs — 기기 저장소. 테스트에서 바꿔 넣을 때만 넘긴다
  DraftStore({SharedPreferences? prefs}) : _prefs = prefs;
  final SharedPreferences? _prefs;

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 변수: prefix
  /// 목적: 임시 글 키의 공통 앞부분.
  static const prefix = 'draft_';

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 변수: maxAge
  /// 목적: 임시 글을 남겨 두는 기간.
  /// 근거: 기획 — 13단계 "7일 지난 임시 글은 앱 시작 때 지운다"
  static const maxAge = Duration(days: 7);

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: chatKey
  /// 목적: 대화 입력칸 임시 글 키를 만든다.
  /// 인자: sessionId — 대화 세션 id
  /// 반환: `draft_{sessionId}`
  static String chatKey(String sessionId) => '$prefix$sessionId';

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: dailyKey
  /// 목적: 하루 카드 글 고치기 임시 글 키를 만든다.
  /// 인자: entryId — 하루 카드 id
  /// 반환: `draft_daily_{entryId}`
  static String dailyKey(String entryId) => '${prefix}daily_$entryId';

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: bookKey
  /// 목적: 책 카드 글 고치기 임시 글 키를 만든다.
  /// 인자: bookKey — 책 카드 키
  /// 반환: `draft_book_{bookKey}`
  static String bookKey(String bookKey) => '${prefix}book_$bookKey';

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: _store
  /// 목적: 기기 저장소를 연다.
  Future<SharedPreferences> _store() async =>
      _prefs ?? await SharedPreferences.getInstance();

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: save
  /// 목적: 임시 글을 저장한다. 칸이 모두 비었으면 지운다.
  /// 인자: key — 임시 글 키, uid — 쓴 사용자, fields — 칸 이름별 글,
  ///       now — 저장 시각(테스트용)
  Future<void> save(String key, String uid, Map<String, String> fields,
      {DateTime? now}) async {
    final prefs = await _store();
    if (fields.values.every((v) => v.trim().isEmpty)) {
      await prefs.remove(key);
      return;
    }
    await prefs.setString(key, jsonEncode({
      'uid': uid,
      'fields': fields,
      'savedAt': (now ?? DateTime.now()).millisecondsSinceEpoch,
    }));
  }

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: load
  /// 목적: 이 사용자의 임시 글을 읽는다.
  /// 인자: key — 임시 글 키, uid — 지금 사용자
  /// 반환: 칸 이름별 글. 없거나 다른 사용자 글이거나 7일이 지났으면 null
  Future<Map<String, String>?> load(String key, String uid,
      {DateTime? now}) async {
    final prefs = await _store();
    final draft = _decode(prefs.getString(key));
    if (draft == null || draft.uid != uid) return null;
    if (_expired(draft.savedAt, now ?? DateTime.now())) {
      await prefs.remove(key);
      return null;
    }
    return draft.fields;
  }

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: remove
  /// 목적: 임시 글을 지운다(보냈거나 저장·취소했을 때).
  /// 인자: key — 임시 글 키
  Future<void> remove(String key) async => (await _store()).remove(key);

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: purgeExpired
  /// 목적: 7일 지난 임시 글과 읽을 수 없는 값을 모두 지운다(앱 시작 때).
  /// 인자: now — 지금 시각(테스트용)
  /// 반환: 지운 개수
  Future<int> purgeExpired({DateTime? now}) async {
    final prefs = await _store();
    final at = now ?? DateTime.now();
    var removed = 0;
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      final raw = prefs.get(key);
      final draft = raw is String ? _decode(raw) : null;
      if (draft == null || _expired(draft.savedAt, at)) {
        await prefs.remove(key);
        removed++;
      }
    }
    return removed;
  }

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: purgeUser
  /// 목적: 이 사용자의 임시 글을 모두 지운다(로그아웃·탈퇴 때).
  /// 인자: uid — 사용자 id
  /// 반환: 지운 개수
  Future<int> purgeUser(String uid) async {
    final prefs = await _store();
    var removed = 0;
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      final raw = prefs.get(key);
      final draft = raw is String ? _decode(raw) : null;
      if (draft == null || draft.uid == uid) {
        await prefs.remove(key);
        removed++;
      }
    }
    return removed;
  }

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: _expired
  /// 목적: 저장 시각이 7일을 넘었는지 본다.
  static bool _expired(int savedAt, DateTime now) =>
      now.difference(DateTime.fromMillisecondsSinceEpoch(savedAt)) > maxAge;

  /// 작성: 2026-12-09 19:32 · 박건준
  /// 함수: _decode
  /// 목적: 저장된 JSON을 읽는다. 모양이 틀리면 null.
  static ({String uid, Map<String, String> fields, int savedAt})? _decode(
      String? raw) {
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final uid = map['uid'], fields = map['fields'], savedAt = map['savedAt'];
      if (uid is! String || fields is! Map || savedAt is! int) return null;
      return (
        uid: uid,
        fields: {
          for (final e in fields.entries)
            if (e.value is String) '${e.key}': e.value as String,
        },
        savedAt: savedAt,
      );
    } catch (_) {
      return null;
    }
  }
}
