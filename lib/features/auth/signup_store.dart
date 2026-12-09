import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import '../../core/data/firestore_paths.dart';
import 'signup_taste.dart';

/// 작성: 2026-12-01 19:54 · 박건준
/// 수정: 2026-12-09 19:12 · 박건준
/// 변수: consentVersions
/// 목적: 지금 약관 버전(문서 시행일). 바뀌면 가입을 마친 사용자도 약관 동의를
///       다시 받는다(저장한 버전과 비교). 문서는 정책 사이트(`PolicyLinks`)에
///       있다. research는 서버 `RESEARCH_CONSENT_VERSION`과 같아야 한다(서버
///       테스트가 확인한다). 옛 버전 연구 보관 동의는 보관에 쓰지 않는다.
/// 근거: 기획 — 12단계 결정 "약관 버전이 바뀌면 다시 동의를 받는 구조",
///       14단계 지시 "시행일로 버전 올리기"
const consentVersions = {
  'terms': '2026-12-09', // 서비스 이용약관
  'privacy': '2026-12-09', // 개인정보 수집·이용
  'age14': '2026-12-01', // 만 14세 이상 확인
  'research': '2026-12-09', // 연구 보관(선택)
};

/// 작성: 2026-12-01 19:54 · 박건준
/// 변수: requiredConsents
/// 목적: 필수 동의 3개(이 순서로 화면에 보인다).
const requiredConsents = ['terms', 'privacy', 'age14'];

/// 작성: 2026-12-01 19:54 · 박건준
/// 수정: 2026-12-08 23:58 · 박건준
/// 클래스: SignupStep
/// 목적: 가입 단계 번호(1~8, 형식 2). 저장한 `signupStep`은 다시 열 때 시작할
///       단계다. 환영은 닉네임 다음이고, 첫 책 꽂기 단계는 없다(가입은 취향
///       결과에서 끝난다).
/// 근거: 기획 — 피그마 수정안 D2(환영 화면을 닉네임 뒤로)·D3(첫 책 튜토리얼
///       삭제)
abstract final class SignupStep {
  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:58 · 박건준
  /// 변수: terms, research, nickname, welcome, emotions, interests, profile,
  ///       result
  /// 목적: 단계 번호.
  static const terms = 1; // 약관 동의
  static const research = 2; // 연구 보관 동의
  static const nickname = 3; // 닉네임
  static const welcome = 4; // 환영
  static const emotions = 5; // 요즘 감정
  static const interests = 6; // 관심 분야
  static const profile = 7; // 성별·연령대
  static const result = 8; // 취향 결과·추천 4권

  /// 작성: 2026-12-08 23:58 · 박건준
  /// 변수: format
  /// 목적: 지금 단계 번호의 형식. 저장할 때 `signupStepVersion`에 함께 쓴다.
  ///       이 필드가 없는 문서는 옛 번호(1 시작 ~ 9 첫 책 꽂기)다.
  static const format = 2;
}

/// 작성: 2026-12-08 23:58 · 박건준
/// 함수: migrateSignupStep
/// 목적: 저장한 `signupStep`을 지금 단계 번호로 바꾼다. 형식 표시
///       (`signupStepVersion`)가 2면 그대로 쓰고, 없으면 옛 번호로 보고
///       아래 표대로 옮긴다.
///       - 옛 1(시작)·2(약관) → 약관
///       - 옛 3(연구 보관) → 연구 보관, 옛 4(닉네임) → 닉네임
///       - 옛 5~8(감정·관심 분야·성별·결과) → 같은 화면(번호도 같다)
///       - 옛 9(첫 책 꽂기) → 가입 완료(null)
/// 인자: step — 저장한 단계 번호(없으면 0)
///       format — 저장한 형식(없으면 null)
/// 반환: 지금 단계 번호(0이면 저장한 단계 없음). 가입을 마친 것으로 볼
///       단계면 null
/// 근거: 기획 — 12e "옛 번호를 새 번호로 바꾸는 함수를 하나 두고 읽을 때
///       쓴다"
int? migrateSignupStep(int step, int? format) {
  if (format == SignupStep.format) return step.clamp(0, SignupStep.result);
  return switch (step) {
    1 || 2 => SignupStep.terms,
    3 => SignupStep.research,
    4 => SignupStep.nickname,
    >= 5 && <= 8 => step,
    9 => null,
    _ => 0,
  };
}

/// 작성: 2026-12-01 19:54 · 박건준
/// 함수: nicknameError
/// 목적: 닉네임 규칙(2~12자, 줄바꿈·제어 문자 없음)을 검사한다.
/// 인자: name — 입력한 닉네임
/// 반환: 틀리면 안내 문구, 맞으면 null
/// 근거: 미확인 — 예전 가입 화면의 2~12자 규칙을 그대로 쓴다. 금칙어 목록은
///       아직 없다
String? nicknameError(String name) {
  final text = name.trim();
  if (text.characters.length < 2 || text.characters.length > 12) return '닉네임을 2~12자로 입력해 주세요.';
  if (RegExp(r'[\u0000-\u001F\u007F]').hasMatch(text)) return '닉네임에 쓸 수 없는 글자가 있어요.';
  return null;
}

/// 작성: 2026-12-01 19:54 · 박건준
/// 수정: 2026-12-08 23:58 · 박건준
/// 클래스: SignupState
/// 목적: `users/{uid}` 문서의 가입 정보.
///       - 동의(`consents`): 필수 3개는 버전·동의 시각, 연구 보관은 동의
///         여부·버전·시각
///       - 닉네임, 취향(`taste`: 감정·관심 분야·결과 문장), 성별·연령대
///         (`profile`)
///       - 다시 열 때 시작할 단계(`signupStep`, 읽을 때 지금 번호로 바꾼다),
///         가입 완료 시각
/// 근거: 기획 — 12단계 결정 "가입 절차와 저장" 표
class SignupState {
  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: SignupState
  /// 목적: 가입 정보 값을 만든다. 기본은 아무것도 하지 않은 새 사용자다.
  const SignupState({this.consentVersionsSaved = const {}, this.research, this.nickname = '',
    this.emotions = const [], this.interests = const [], this.summary = '', this.gender, this.ageBand,
    this.savedStep = 0, this.completed = false, this.exists = false, this.legacyFinished = false});

  /// 동의 항목별 저장한 버전(terms·privacy·age14·research)
  final Map<String, String> consentVersionsSaved;

  /// 연구 보관 동의 여부. 아직 고르지 않았으면 null
  final bool? research;

  /// `nickname`: 닉네임. `summary`: 취향 결과 문장
  final String nickname, summary;

  /// `emotions`: 요즘 감정. `interests`: 관심 분야
  final List<String> emotions, interests;

  /// `gender`·`ageBand`: 성별·연령대. 건너뛰었으면 null
  final String? gender, ageBand;

  /// 저장한 다시 시작 단계(지금 번호, 0이면 없음)
  final int savedStep;

  /// 옛 첫 책 꽂기 단계(옛 9)까지 왔는데 가입 완료 시각이 없으면 true.
  /// `SignupStore.load`가 가입 완료를 써서 앱으로 보낸다
  final bool legacyFinished;

  /// `completed`: `signupCompletedAt`이 있으면 true. `exists`: 문서가 있으면 true
  final bool completed, exists;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:58 · 박건준
  /// 함수: SignupState.fromMap
  /// 목적: `users/{uid}` 문서를 읽는다. 목록에 없는 선택지는 버리고, 옛
  ///       단계 번호는 `migrateSignupStep`으로 바꾼다.
  /// 인자: data — 문서 필드
  factory SignupState.fromMap(Map<String, dynamic> data) {
    Map<String, dynamic> map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};
    List<String> pick(Object? v, List<String> options) =>
        (v is List ? v : const []).whereType<String>().where(options.contains).toList();
    String? option(Object? v, List<String> options) => v is String && options.contains(v) ? v : null;
    final consents = map(data['consents']);
    final taste = map(data['taste']);
    final profile = map(data['profile']);
    final raw = data['signupStep'];
    final format = data['signupStepVersion'];
    // 지금 단계 번호. null이면 옛 9(첫 책 꽂기)
    final step = migrateSignupStep(raw is int ? raw : 0, format is int ? format : null);
    final completed = data['signupCompletedAt'] != null;
    return SignupState(
      consentVersionsSaved: {
        for (final key in consentVersions.keys)
          if (map(consents[key])['version'] is String) key: map(consents[key])['version'] as String,
      },
      research: map(consents['research'])['agreed'] is bool ? map(consents['research'])['agreed'] as bool : null,
      nickname: data['nickname'] is String ? (data['nickname'] as String).trim() : '',
      emotions: pick(taste['emotions'], signupEmotions),
      interests: pick(taste['interests'], signupInterests),
      summary: taste['summary'] is String ? taste['summary'] as String : '',
      gender: option(profile['gender'], signupGenders),
      ageBand: option(profile['ageBand'], signupAgeBands),
      savedStep: step ?? SignupStep.result,
      completed: completed,
      exists: true,
      legacyFinished: step == null && !completed);
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: consentsCurrent
  /// 목적: 필수 동의 3개를 지금 버전으로 받았는지 본다.
  bool get consentsCurrent => requiredConsents.every((k) => consentVersionsSaved[k] == consentVersions[k]);

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: isComplete
  /// 목적: 가입을 마쳤는지 본다(필수 동의·닉네임·가입 완료 시각이 모두
  ///       있어야 한다). 아니면 `SignupGate`가 가입 화면으로 보낸다.
  bool get isComplete => consentsCurrent && nicknameError(nickname) == null && completed;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: reconsentOnly
  /// 목적: 가입은 마쳤는데 약관 버전만 바뀌었는지 본다. 이때는 약관 동의
  ///       화면만 보이고 바로 앱으로 간다.
  bool get reconsentOnly => completed && nicknameError(nickname) == null && !consentsCurrent;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:58 · 박건준
  /// 함수: resumeStep
  /// 목적: 다시 열 때 시작할 단계. 앞 단계에서 꼭 필요한 값이 빠졌으면 그
  ///       단계로 돌아간다.
  ///       - 처음이거나 필수 동의가 지금 버전이 아니면 약관
  ///       - 연구 보관을 고르지 않았으면 연구 보관, 닉네임이 없으면 닉네임
  ///       - 나머지는 저장한 단계(환영~취향 결과)
  int get resumeStep {
    if (!consentsCurrent) return SignupStep.terms;
    if (research == null) return SignupStep.research;
    if (nicknameError(nickname) != null) return SignupStep.nickname;
    return savedStep.clamp(SignupStep.welcome, SignupStep.result);
  }
}

/// 작성: 2026-12-01 19:54 · 박건준
/// 클래스: SignupStore
/// 목적: 가입 정보를 `users/{uid}`에 읽고 쓴다. 단계마다 그 단계 값과 다음
///       시작 단계(`signupStep`)를 함께 합쳐 쓴다(중간에 닫아도 이어서).
class SignupStore {
  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: SignupStore
  /// 목적: 저장소를 만든다.
  /// 인자: firestore — Firestore. 테스트에서 바꿔 넣을 때만 넘긴다
  SignupStore({FirebaseFirestore? firestore}) : _db = firestore;
  final FirebaseFirestore? _db;

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: _ref
  /// 목적: 사용자 문서 위치.
  /// 인자: uid — 사용자 id
  DocumentReference<Map<String, dynamic>> _ref(String uid) => FirestorePaths.user(uid, _db);

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:58 · 박건준
  /// 함수: load
  /// 목적: 가입 정보를 읽는다(캐시보다 서버를 먼저 본다). 옛 첫 책 꽂기
  ///       단계에 멈춘 사용자(`legacyFinished`)는 첫 책 단계가 없어졌으므로
  ///       가입 완료를 쓰고 다시 읽는다.
  /// 인자: uid — 사용자 id
  /// 반환: 가입 정보. 문서가 없으면 빈 값
  Future<SignupState> load(String uid) async {
    final snap = await _ref(uid).get();
    final data = snap.data();
    if (data == null) return const SignupState();
    final state = SignupState.fromMap(data);
    if (!state.legacyFinished) return state;
    await complete(uid);
    return SignupState.fromMap((await _ref(uid).get()).data() ?? data);
  }

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:58 · 박건준
  /// 함수: save
  /// 목적: 한 단계 값을 합쳐 쓴다. 단계 번호 형식(`signupStepVersion`)을
  ///       함께 쓰고, 처음 쓰는 문서면 `createdAt`도 쓴다.
  /// 인자: uid — 사용자 id
  ///       nextStep — 다음에 시작할 단계
  ///       fields — 쓸 값(중첩 맵은 합쳐진다)
  ///       first — 문서가 아직 없으면 true
  Future<void> save(String uid, int nextStep, Map<String, Object?> fields, {bool first = false}) =>
      _ref(uid).set({...fields, 'signupStep': nextStep, 'signupStepVersion': SignupStep.format,
        'updatedAt': FieldValue.serverTimestamp(),
        if (first) 'createdAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: saveConsents
  /// 목적: 필수 동의 3개를 지금 버전과 동의 시각으로 쓴다.
  /// 인자: uid — 사용자 id
  ///       nextStep — 다음에 시작할 단계
  ///       first — 문서가 아직 없으면 true
  Future<void> saveConsents(String uid, int nextStep, {bool first = false}) => save(uid, nextStep, {
    'consents': {for (final key in requiredConsents)
      key: {'version': consentVersions[key], 'agreedAt': FieldValue.serverTimestamp()}},
  }, first: first);

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 함수: saveResearch
  /// 목적: 연구 보관 동의(선택)를 쓴다. 동의하지 않아도 그 선택과 버전을 남긴다.
  /// 인자: uid — 사용자 id
  ///       agreed — 동의했으면 true
  Future<void> saveResearch(String uid, bool agreed) => save(uid, SignupStep.nickname, {
    'consents': {'research': {'agreed': agreed, 'version': consentVersions['research'],
      'at': FieldValue.serverTimestamp()}},
  });

  /// 작성: 2026-12-01 19:54 · 박건준
  /// 수정: 2026-12-08 23:58 · 박건준
  /// 함수: complete
  /// 목적: 가입 완료 시각을 쓴다(마지막 단계는 취향 결과).
  /// 인자: uid — 사용자 id
  Future<void> complete(String uid) =>
      save(uid, SignupStep.result, {'signupCompletedAt': FieldValue.serverTimestamp()});
}
