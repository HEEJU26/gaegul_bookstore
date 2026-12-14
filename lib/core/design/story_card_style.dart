import 'package:flutter/painting.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-15 01:46 · 박건준
/// 변수: storyFrameColors
/// 목적: 카드 배경 세 가지 색(크림·연두·분홍). `StoryCardStyle.background`가
///       이 목록의 번호다.
///       크림은 화면 바탕과 같은 `#FAF6EF`이고 연두 `#EBEFDE`, 분홍
///       `#E4D6E9`다(피그마 배치값 표 "이야기 8" 도구 띠, 15g).
/// 근거: 기존 `story_card.dart`에 있던 값을 디자인 기초 폴더로 옮겼다
const storyFrameColors = [Color(0xFFFAF6EF), Color(0xFFEBEFDE), Color(0xFFE4D6E9)];

/// 작성: 기존 개발팀
/// 클래스: StoryCardStyle
/// 목적: 이야기 카드의 보기 설정(배경, 달라진 생각·개굴이 한마디 표시 여부).
///       본문과 따로 저장하므로 보기를 바꿔도 형광펜 위치가 움직이지 않는다.
class StoryCardStyle {
  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:04 · 박건준
  /// 함수: StoryCardStyle
  /// 목적: 보기 설정을 만든다. 기본은 첫 배경, 두 섹션 모두 표시.
  /// 인자: background — 배경 번호(`storyFrameColors`의 번호, 0~2)
  ///       showChangedThought — 달라진 생각 섹션을 보이면 true
  ///       showFrogComment — 개굴이 한마디를 보이면 true
  const StoryCardStyle({this.background = 0, this.showChangedThought = true,
    this.showFrogComment = true});
  final int background;
  final bool showChangedThought, showFrogComment;

  /// 작성: 기존 개발팀
  /// 함수: copyWith
  /// 목적: 일부 값만 바꾼 새 설정을 만든다.
  /// 인자: background — 새 배경 번호. null이면 그대로
  ///       showChangedThought — null이면 그대로
  ///       showFrogComment — null이면 그대로
  /// 반환: 새 설정
  StoryCardStyle copyWith({int? background, bool? showChangedThought,
    bool? showFrogComment}) => StoryCardStyle(
      background: background ?? this.background,
      showChangedThought: showChangedThought ?? this.showChangedThought,
      showFrogComment: showFrogComment ?? this.showFrogComment);

  /// 작성: 기존 개발팀
  /// 함수: toMap
  /// 목적: Firestore에 저장할 형태(버전 1)로 바꾼다.
  /// 반환: `version`, `background`, `showChangedThought`, `showFrogComment`
  Map<String, dynamic> toMap() => {'version': 1, 'background': background,
    'showChangedThought': showChangedThought, 'showFrogComment': showFrogComment};

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: read
  /// 목적: 저장된 값을 읽어 설정으로 바꾼다. 값이 없거나 빈 맵(서버가 새 카드에
  ///       넣는 처음 값)이면 기본 설정이다.
  /// 인자: value — 문서의 카드 설정 값
  /// 반환: 설정. 키 수·버전·타입·배경 범위가 맞지 않으면 `FormatException`
  static StoryCardStyle read(Object? value) {
    if (value == null || value is Map && value.isEmpty) return const StoryCardStyle();
    if (value is! Map || value.length != 4 || value['version'] is! int || value['version'] != 1 ||
        value['background'] is! int || (value['background'] as int) < 0 ||
        (value['background'] as int) >= storyFrameColors.length || value['showChangedThought'] is! bool ||
        value['showFrogComment'] is! bool) {
      throw const FormatException('이야기 카드 설정이 이상해요. 다시 골라 주세요.');
    }
    return StoryCardStyle(background: value['background'] as int,
      showChangedThought: value['showChangedThought'] as bool,
      showFrogComment: value['showFrogComment'] as bool);
  }
}
