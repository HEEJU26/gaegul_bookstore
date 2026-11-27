import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 기존 개발팀
/// 클래스: GaegulTone
/// 목적: 개굴이 성격(타입). 지금은 4종(개굴이·말랑개굴·팩트개굴·나라면개굴).
///       `id`는 기기 저장과 대화 프롬프트에 쓰는 값이다.
/// 근거: 기획 — 최종기획서 4-1 "개굴이 성격 3종". 나라면개굴은 최종기획서에서
///       삭제 결정(03단계 제거 예정)
class GaegulTone {
  /// 저장·프롬프트용 값(`basic`, `soft`, `fact`, `mirror`)
  final String id;
  final String emoji;
  final String name;

  /// 고르기 화면의 한 줄 소개
  final String desc;

  /// 고르기 화면의 해시태그
  final String tags;
  final Color bg; // 선택됐을 때 카드 배경·이름표 배경
  final Color border; // 선택됐을 때 카드 테두리
  final Color fg; // 태그 · 이름표 글자색
  final String preview; // "장미가 너무 이기적이었어"에 대한 미리보기 답

  /// 작성: 기존 개발팀
  /// 함수: GaegulTone
  /// 목적: 성격 값을 만든다.
  /// 인자: id — 저장·프롬프트용 값
  ///       emoji — 이름 앞 그림 글자
  ///       name — 이름
  ///       desc — 한 줄 소개
  ///       tags — 해시태그
  ///       bg — 선택된 카드 배경색
  ///       border — 선택된 카드 테두리색
  ///       fg — 태그·이름표 글자색
  ///       preview — 미리보기 답
  const GaegulTone({
    required this.id,
    required this.emoji,
    required this.name,
    required this.desc,
    required this.tags,
    required this.bg,
    required this.border,
    required this.fg,
    required this.preview,
  });

  /// 작성: 기존 개발팀
  /// 함수: withRang
  /// 목적: 이름 끝 받침에 맞춰 '랑'/'이랑'을 붙인다('개굴이랑', '말랑개굴이랑').
  String get withRang => name.endsWith('이') ? '$name랑' : '$name이랑';

  /// 작성: 기존 개발팀
  /// 변수: basic
  /// 목적: 기본 개굴이. 호기심 많은 수다쟁이, "만약에" 연결.
  static const basic = GaegulTone(
    id: 'basic',
    emoji: '🐸',
    name: '개굴이',
    desc: '이야기를 이리저리 굴려 보는 수다쟁이 친구',
    tags: '#만약에 #호기심',
    bg: Color(0xFFF1F6E6),
    border: Color(0xFF9DBB6A),
    fg: Color(0xFF4E6B3E),
    preview: "오 잠깐잠깐! 그럼 장미가 솔직하게 '가지 마'라고 했으면 어땠을까? 나는 그래도 떠났을 것 같은데, 너는?",
  );

  /// 작성: 기존 개발팀
  /// 변수: soft
  /// 목적: 말랑개굴. 공감 위주, 짧게.
  static const soft = GaegulTone(
    id: 'soft',
    emoji: '💗',
    name: '말랑개굴',
    desc: '같이 울고 웃으며 들어 주는 친구',
    tags: '#공감 #짧게 #F개구리',
    bg: Color(0xFFFFF1EE),
    border: Color(0xFFE9A79C),
    fg: Color(0xFFB2554A),
    preview: '흐앙… 장미 너무 짠하지 않아? 혼자 남는 게 무서워서 괜히 가시 세운 것 같아…',
  );

  /// 작성: 기존 개발팀
  /// 변수: fact
  /// 목적: 팩트개굴. 결론부터, 근거 중심.
  static const fact = GaegulTone(
    id: 'fact',
    emoji: '🧊',
    name: '팩트개굴',
    desc: '안경 고쳐 쓰고 정리해 주는 친구',
    tags: '#논리 #결론부터 #T개구리',
    bg: Color(0xFFEDF3FA),
    border: Color(0xFF9BBAD8),
    fg: Color(0xFF3D6488),
    preview: "정리하면 이거야. 행동은 이기적. 근데 마지막에 '사랑해'라고 했지. 이기적인 게 아니라 표현이 서툰 거야. 개굴. 결론.",
  );

  /// 작성: 기존 개발팀
  /// 변수: mirror
  /// 목적: 나라면개굴. 책 이야기를 사용자의 경험으로 이어 준다.
  ///       최종기획서에서 삭제 결정(03단계 제거 예정).
  static const mirror = GaegulTone(
    id: 'mirror',
    emoji: '🪞',
    name: '나라면개굴',
    desc: '책 이야기를 내 이야기로 이어 주는 친구',
    tags: '#나라면 #내경험',
    bg: Color(0xFFF6F0FA),
    border: Color(0xFFC3A9D8),
    fg: Color(0xFF6B4A88),
    preview: '그치, 좀 이기적이었지. 근데 너도 좋아하는 사람한테 괜히 까다롭게 군 적 있어? 대답 안 해도 괜찮아!',
  );

  /// 작성: 기존 개발팀
  /// 변수: all
  /// 목적: 고르기 화면에 보일 성격 목록(순서대로).
  static const all = [basic, soft, fact, mirror];

  /// 작성: 기존 개발팀
  /// 함수: byId
  /// 목적: 저장값으로 성격을 찾는다.
  /// 인자: id — 저장값. null이거나 모르는 값이면 기본 개굴이
  /// 반환: 성격
  static GaegulTone byId(String? id) =>
      all.firstWhere((t) => t.id == id, orElse: () => basic);

  /// 작성: 기존 개발팀
  /// 변수: _key
  /// 목적: 고른 성격을 기기에 저장하는 열쇠. 계정이 아니라 기기 단위로 저장한다.
  static const _key = 'gaegul_tone';

  /// 작성: 기존 개발팀
  /// 함수: load
  /// 목적: 기기에 저장된 성격을 읽는다.
  /// 반환: 성격. 저장값이 없으면 기본 개굴이
  static Future<GaegulTone> load() async {
    final prefs = await SharedPreferences.getInstance();
    return byId(prefs.getString(_key));
  }

  /// 작성: 기존 개발팀
  /// 함수: save
  /// 목적: 고른 성격을 기기에 저장한다.
  /// 인자: tone — 고른 성격
  static Future<void> save(GaegulTone tone) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, tone.id);
  }

  /// 작성: 기존 개발팀
  /// 함수: hasChosen
  /// 목적: 성격을 고른 적이 있는지 알려 준다. 처음이면 대화 시작 전에 고르기
  ///       창을 띄운다.
  /// 반환: 저장값이 있으면 true
  static Future<bool> hasChosen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_key);
  }
}
