import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 기존 개발팀
/// 변수: signupTopics
/// 목적: 가입 때 고르는 "책은 나에게 어떤 의미인가" 항목 9개.
/// 근거: 미확인 — 항목 구성
const signupTopics = ['상상력', '도전과 성장', '나를 돌아보기', '사람과 관계', '위로와 공감', '즐거움', '호기심', '일상', '새로운 지식'];

/// 작성: 기존 개발팀
/// 변수: signupGenres
/// 목적: 가입 때 고르는 관심 분야 12개.
/// 근거: 미확인 — 항목 구성
const signupGenres = ['소설', '시', '에세이', '인문', '철학', '심리', '추리', '자기계발', '사회과학', '과학', '역사', '경제'];

/// 작성: 기존 개발팀
/// 클래스: SignupPreferences
/// 목적: 가입 때 입력한 닉네임과 취향(의미 항목·관심 분야).
class SignupPreferences {
  /// 작성: 기존 개발팀
  /// 함수: SignupPreferences
  /// 목적: 가입 정보 값을 만든다. 기본은 빈 값·미완료.
  /// 인자: nickname — 닉네임
  ///       topics — 고른 의미 항목(`signupTopics` 중)
  ///       genres — 고른 관심 분야(`signupGenres` 중)
  ///       completed — 가입 절차를 모두 마쳤으면 true
  const SignupPreferences({this.nickname = '', this.topics = const [], this.genres = const [], this.completed = false});
  final String nickname;
  final List<String> topics, genres;
  final bool completed;

  /// 작성: 기존 개발팀
  /// 함수: SignupPreferences.fromMap
  /// 목적: `readingProfiles` 문서를 읽어 값으로 바꾼다. 목록에 없는 항목은
  ///       버린다.
  /// 인자: data — 문서 필드
  /// 반환: 가입 정보
  factory SignupPreferences.fromMap(Map<String, dynamic> data) => SignupPreferences(
    nickname: data['nickname'] is String ? data['nickname'] as String : '',
    topics: (data['topics'] as List? ?? []).whereType<String>().where(signupTopics.contains).toList(),
    genres: (data['genres'] as List? ?? []).whereType<String>().where(signupGenres.contains).toList(),
    completed: data['completed'] == true);

  /// 작성: 기존 개발팀
  /// 함수: searchKeywords
  /// 목적: 가입 취향으로 카카오 책 검색어를 만든다. 관심 분야 앞 2개와 의미
  ///       항목을 바꾼 낱말 앞 2개를 합쳐 최대 3개를 쓴다.
  /// 반환: 중복 없는 검색어 목록(최대 3개)
  /// 근거: 미확인 — 의미 항목을 검색어로 바꾸는 표(`topicsToSearch`)
  List<String> get searchKeywords {
    const topicsToSearch = {'상상력': '판타지', '도전과 성장': '성장', '나를 돌아보기': '자아',
      '사람과 관계': '관계', '위로와 공감': '위로', '즐거움': '유머', '호기심': '과학', '일상': '일상', '새로운 지식': '교양'};
    return {...genres.take(2), ...topics.map((t) => topicsToSearch[t]!).take(2)}.take(3).toList();
  }
}

/// 작성: 기존 개발팀
/// 클래스: SignupPreferenceStore
/// 목적: 가입 정보를 `readingProfiles/{uid}` 문서에 읽고 쓴다.
class SignupPreferenceStore {
  /// 작성: 기존 개발팀
  /// 변수: _newUsers
  /// 목적: 이번 실행에서 새로 가입한 사용자 id. `markNew`가 넣고 완료 때 빼지만
  ///       읽는 곳이 없다.
  static final _newUsers = <String>{};

  /// 작성: 기존 개발팀
  /// 함수: _ref
  /// 목적: 사용자의 가입 정보 문서 위치를 돌려준다.
  /// 인자: uid — 사용자 id
  /// 반환: `readingProfiles/{uid}` 문서
  static DocumentReference<Map<String, dynamic>> _ref(String uid) =>
    FirebaseFirestore.instance.collection('readingProfiles').doc(uid);

  /// 작성: 기존 개발팀
  /// 함수: _owner
  /// 목적: 로그인 계정이 이 사용자인지 확인한다.
  /// 인자: uid — 기대하는 사용자 id
  /// 반환: 없음. 다르면 `StateError`
  static void _owner(String uid) {
    if (FirebaseAuth.instance.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
  }

  /// 작성: 기존 개발팀
  /// 함수: markNew
  /// 목적: 새 가입자라고 기기에 표시한다(`signup_pending_{uid}`). 지금은 부르는
  ///       곳이 없다.
  /// 인자: uid — 사용자 id
  /// 반환: 없음. 기기 저장에 실패하면 `StateError`
  static Future<void> markNew(String uid) async {
    _newUsers.add(uid);
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool('signup_pending_$uid', true)) throw StateError('가입 진행 상태를 저장하지 못했어요. 다시 시도해 주세요.');
  }

  /// 작성: 기존 개발팀
  /// 함수: read
  /// 목적: 서버에서 가입 정보 문서를 읽는다(캐시를 쓰지 않는다).
  /// 인자: uid — 사용자 id
  /// 반환: 가입 정보. 문서가 없으면 null
  static Future<SignupPreferences?> read(String uid) async {
    _owner(uid);
    final snap = await _ref(uid).get(const GetOptions(source: Source.server));
    _owner(uid);
    return snap.exists ? SignupPreferences.fromMap(snap.data()!) : null;
  }

  /// 작성: 기존 개발팀
  /// 함수: pending
  /// 목적: 가입 절차가 남았는지 서버의 완료 기록으로만 판단한다.
  ///       문서가 없으면 트랜잭션으로 빈 문서를 만들어 가입 절차를 시작한다.
  /// 인자: uid — 사용자 id
  /// 반환: 남은 가입 정보. 이미 마쳤으면 null(기기의 가입 진행 값도 지운다)
  static Future<SignupPreferences?> pending(String uid) async {
    _owner(uid);
    final prefs = await SharedPreferences.getInstance();
    final current = await read(uid);
    if (current?.completed == true) {
      _newUsers.remove(uid); await prefs.remove('signup_pending_$uid'); return null;
    }
    if (current != null) return current;
    final stored = await FirebaseFirestore.instance.runTransaction<SignupPreferences>((tx) async {
      _owner(uid);
      final latest = await tx.get(_ref(uid));
      if (latest.exists) return SignupPreferences.fromMap(latest.data()!);
      tx.set(_ref(uid), {'nickname': '', 'topics': <String>[], 'genres': <String>[],
        'completed': false, 'createdAt': FieldValue.serverTimestamp(), 'updatedAt': FieldValue.serverTimestamp()});
      return const SignupPreferences();
    });
    _owner(uid);
    return stored.completed ? null : stored;
  }

  /// 작성: 기존 개발팀
  /// 함수: save
  /// 목적: 가입 정보를 `readingProfiles/{uid}`에 저장한다. 완료 저장이면
  ///       Firebase 사용자 표시 이름도 닉네임으로 바꾼다.
  /// 인자: uid — 사용자 id
  ///       data — 저장할 가입 정보
  ///       complete — 마지막 단계 저장이면 true
  /// 반환: 없음. 닉네임 2~12자, 항목 각 3개 이하가 아니면 `StateError`
  /// 근거: 미확인 — 닉네임 길이와 선택 개수 제한
  static Future<void> save(String uid, SignupPreferences data, {required bool complete}) async {
    _owner(uid);
    final name = data.nickname.trim();
    if (name.length < 2 || name.length > 12 || data.topics.length > 3 || data.genres.length > 3 ||
        data.topics.any((t) => !signupTopics.contains(t)) || data.genres.any((g) => !signupGenres.contains(g))) {
      throw StateError('닉네임은 2~12자, 관심 항목은 각각 최대 3개로 선택해 주세요.');
    }
    if (complete) {
      await FirebaseAuth.instance.currentUser!.updateDisplayName(name);
      _owner(uid);
    }
    await _ref(uid).update({'nickname': name, 'topics': data.topics, 'genres': data.genres,
      'completed': complete, 'updatedAt': FieldValue.serverTimestamp()});
    _owner(uid);
    if (complete) {
      _newUsers.remove(uid);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('signup_pending_$uid');
    }
  }
}
