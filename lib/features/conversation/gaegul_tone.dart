import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:38 · 박건준
/// 클래스: GaegulTone
/// 목적: 개굴이 성격(타입) 3종(개굴이·F 개굴이·T 개굴이). `id`는 기기 저장과
///       대화 프롬프트에 쓰는 값이다(12f에서 이름을 바꿨지만 값 `basic`·
///       `soft`·`fact`는 그대로).
/// 근거: 기획 — 최종기획서 4-1 "개굴이 성격 3종", 피그마 수정안 D5·D6
class GaegulTone {
  /// 저장·프롬프트용 값(`basic`, `soft`, `fact`)
  final String id;
  final String name;

  /// 고르기 화면의 소개
  final String desc;

  /// 캐릭터 그림(피그마 4배 그림)
  final String image;
  final Color bg; // 대화 위 띠 배경
  final Color fg; // 대화 위 띠 글자색

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:38 · 박건준
  /// 함수: GaegulTone
  /// 목적: 성격 값을 만든다.
  /// 인자: id — 저장·프롬프트용 값
  ///       name — 이름
  ///       desc — 소개
  ///       image — 캐릭터 그림 경로
  ///       bg — 대화 위 띠 배경색
  ///       fg — 대화 위 띠 글자색
  const GaegulTone({
    required this.id,
    required this.name,
    required this.desc,
    required this.image,
    required this.bg,
    required this.fg,
  });

  /// 작성: 2026-12-09 11:38 · 박건준
  /// 함수: withWa
  /// 목적: 이름에 '와'를 붙인다('개굴이와', 'F 개굴이와'). 세 이름 모두
  ///       받침 없는 '이'로 끝난다.
  String get withWa => '$name와';

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:38 · 박건준
  /// 변수: basic
  /// 목적: 기본 개굴이. 호기심 많은 수다쟁이, "만약에" 연결.
  static const basic = GaegulTone(
    id: 'basic',
    name: '개굴이',
    desc: '편안하고 자연스럽게 이야기를 나누는 개굴이',
    image: 'assets/images/figma_2026-12/tone_basic@4x.png',
    bg: Color(0xFFEFF3E4),
    fg: Color(0xFF4E6B3E),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:38 · 박건준
  /// 변수: soft
  /// 목적: F 개굴이(옛 말랑개굴). 공감 위주, 짧게.
  static const soft = GaegulTone(
    id: 'soft',
    name: 'F 개굴이',
    desc: '따뜻한 공감과 다정한 위로를 건네는 개굴이',
    image: 'assets/images/figma_2026-12/tone_soft_f@4x.png',
    bg: Color(0xFFFBEFEC),
    fg: Color(0xFFB2554A),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:38 · 박건준
  /// 변수: fact
  /// 목적: T 개굴이(옛 팩트개굴). 결론부터, 근거 중심.
  static const fact = GaegulTone(
    id: 'fact',
    name: 'T 개굴이',
    desc: '논리적이고 현실적인 조언을 해주는 개굴이',
    image: 'assets/images/figma_2026-12/tone_fact_t@4x.png',
    bg: Color(0xFFEAEFF6),
    fg: Color(0xFF3D6488),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-27 21:27 · 박건준
  /// 변수: all
  /// 목적: 고르기 화면에 보일 성격 목록(순서대로).
  static const all = [basic, soft, fact];

  /// 작성: 기존 개발팀
  /// 함수: byId
  /// 목적: 저장값으로 성격을 찾는다.
  /// 인자: id — 저장값. null이거나 모르는 값(지운 `mirror` 포함)이면 기본
  ///       개굴이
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
  /// 목적: 성격을 고른 적이 있는지 알려 준다. 처음이면 책 화면 다음에 고르기
  ///       화면(`TonePickerPage`)을 띄운다.
  /// 반환: 저장값이 있으면 true
  static Future<bool> hasChosen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_key);
  }
}
