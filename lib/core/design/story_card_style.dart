/// Persisted independently of body text; changing presentation never moves marks.
class StoryCardStyle {
  const StoryCardStyle({this.background = 0, this.showChangedThought = true,
    this.showFrogComment = true});
  final int background;
  final bool showChangedThought, showFrogComment;

  StoryCardStyle copyWith({int? background, bool? showChangedThought,
    bool? showFrogComment}) => StoryCardStyle(
      background: background ?? this.background,
      showChangedThought: showChangedThought ?? this.showChangedThought,
      showFrogComment: showFrogComment ?? this.showFrogComment);

  Map<String, dynamic> toMap() => {'version': 1, 'background': background,
    'showChangedThought': showChangedThought, 'showFrogComment': showFrogComment};

  static StoryCardStyle read(Object? value) {
    if (value == null) return const StoryCardStyle();
    if (value is! Map || value.length != 4 || value['version'] is! int || value['version'] != 1 ||
        value['background'] is! int || (value['background'] as int) < 0 ||
        (value['background'] as int) > 2 || value['showChangedThought'] is! bool ||
        value['showFrogComment'] is! bool) {
      throw const FormatException('이야기 카드 설정을 확인해 주세요.');
    }
    return StoryCardStyle(background: value['background'] as int,
      showChangedThought: value['showChangedThought'] as bool,
      showFrogComment: value['showFrogComment'] as bool);
  }
}
