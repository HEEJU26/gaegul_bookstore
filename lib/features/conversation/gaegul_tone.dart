import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 개굴이 타입 4종. id는 저장/프롬프트에 쓰는 값이에요.
class GaegulTone {
  final String id;
  final String emoji;
  final String name;
  final String desc;
  final String tags;
  final Color bg; // 선택됐을 때 카드 배경 · 이름표 배경
  final Color border; // 선택됐을 때 카드 테두리
  final Color fg; // 태그 · 이름표 글자색
  final String preview; // "장미가 너무 이기적이었어"에 대한 미리보기 답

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

  /// '개굴이랑' / '말랑개굴이랑' 처럼 받침에 맞춰 조사를 붙여요.
  String get withRang => name.endsWith('이') ? '$name랑' : '$name이랑';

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

  static const all = [basic, soft, fact, mirror];

  static GaegulTone byId(String? id) =>
      all.firstWhere((t) => t.id == id, orElse: () => basic);

  // ── 저장 / 불러오기 (기기에 저장) ──
  static const _key = 'gaegul_tone';

  static Future<GaegulTone> load() async {
    final prefs = await SharedPreferences.getInstance();
    return byId(prefs.getString(_key));
  }

  static Future<void> save(GaegulTone tone) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, tone.id);
  }

  /// 처음 고른 적이 있는지 (처음이면 대화 시작 전에 시트를 띄워요)
  static Future<bool> hasChosen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_key);
  }
}
