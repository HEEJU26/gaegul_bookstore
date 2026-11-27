import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

const signupTopics = ['상상력', '도전과 성장', '나를 돌아보기', '사람과 관계', '위로와 공감', '즐거움', '호기심', '일상', '새로운 지식'];
const signupGenres = ['소설', '시', '에세이', '인문', '철학', '심리', '추리', '자기계발', '사회과학', '과학', '역사', '경제'];

class SignupPreferences {
  const SignupPreferences({this.nickname = '', this.topics = const [], this.genres = const [], this.completed = false});
  final String nickname;
  final List<String> topics, genres;
  final bool completed;
  factory SignupPreferences.fromMap(Map<String, dynamic> data) => SignupPreferences(
    nickname: data['nickname'] is String ? data['nickname'] as String : '',
    topics: (data['topics'] as List? ?? []).whereType<String>().where(signupTopics.contains).toList(),
    genres: (data['genres'] as List? ?? []).whereType<String>().where(signupGenres.contains).toList(),
    completed: data['completed'] == true);
  List<String> get searchKeywords {
    const topicsToSearch = {'상상력': '판타지', '도전과 성장': '성장', '나를 돌아보기': '자아',
      '사람과 관계': '관계', '위로와 공감': '위로', '즐거움': '유머', '호기심': '과학', '일상': '일상', '새로운 지식': '교양'};
    return {...genres.take(2), ...topics.map((t) => topicsToSearch[t]!).take(2)}.take(3).toList();
  }
}

class SignupPreferenceStore {
  static final _newUsers = <String>{};
  static DocumentReference<Map<String, dynamic>> _ref(String uid) =>
    FirebaseFirestore.instance.collection('readingProfiles').doc(uid);
  static void _owner(String uid) {
    if (FirebaseAuth.instance.currentUser?.uid != uid) throw StateError('로그인 계정이 바뀌었어요. 다시 로그인해 주세요.');
  }
  static Future<void> markNew(String uid) async {
    _newUsers.add(uid);
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool('signup_pending_$uid', true)) throw StateError('가입 진행 상태를 저장하지 못했어요. 다시 시도해 주세요.');
  }
  static Future<SignupPreferences?> read(String uid) async {
    _owner(uid);
    final snap = await _ref(uid).get(const GetOptions(source: Source.server));
    _owner(uid);
    return snap.exists ? SignupPreferences.fromMap(snap.data()!) : null;
  }
  /// 서버의 완료 기록만 기준으로 판단합니다. 기록이 없으면 가입 설정을 시작합니다.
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
