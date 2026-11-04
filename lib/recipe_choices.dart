/// 이미지 파일명은 assets/images/recipe/<id>.png 입니다.
class RecipeOption {
  const RecipeOption(this.id, this.label, this.symbol);
  final String id, label, symbol;
  String get asset {
    const artIds = {
      'genre_humanities': 'genre_fantasy',
      'genre_psychology': 'genre_romance',
      'genre_society': 'genre_mystery',
      'genre_science': 'genre_growth',
    };
    return 'assets/images/recipe/${artIds[id] ?? id}.png';
  }
}
class RecipeCategory {
  const RecipeCategory(this.id, this.label, this.question, this.options);
  final String id, label, question;
  final List<RecipeOption> options;
}
const recipeCategories = [
  RecipeCategory('genre', '책 카테고리', '어떤 카테고리의 책을 읽고 싶나요?', [
    RecipeOption('genre_novel', '소설', '▤'),
    RecipeOption('genre_essay', '에세이', '▥'),
    RecipeOption('genre_humanities', '인문·철학', '♜'),
    RecipeOption('genre_psychology', '심리·자기계발', '♡'),
    RecipeOption('genre_society', '사회·역사', '⌕'),
    RecipeOption('genre_science', '과학·기술', '♧'),
  ]),
  RecipeCategory('tone', '원하는 분위기', '어떤 분위기의 책을 원하시나요?', [
    RecipeOption('tone_healing', '힐링', '♧'),
    RecipeOption('tone_warm', '일상', '⌂'),
    RecipeOption('tone_deep', '감성', '▣'),
    RecipeOption('tone_thrilling', '스릴러', '▧'),
    RecipeOption('tone_fun', '유머', '☺'),
    RecipeOption('tone_moving', '감동', '☆'),
  ]),
  RecipeCategory('goal', '독서 목적', '무엇을 위해 책을 읽고 싶으신가요?', [
    RecipeOption('goal_knowledge', '지식 습득', '▤'),
    RecipeOption('goal_hobby', '재미와 흥미', '✿'),
    RecipeOption('goal_comfort', '마음 치유', '♡'),
    RecipeOption('goal_growth', '자기 성장', '♧'),
    RecipeOption('goal_relationship', '시야의 확장', '♙'),
    RecipeOption('goal_rest', '교양 쌓기', '☁'),
  ]),
];

/// 한 단계에 1~2개 선택. 순서는 항상 카테고리 정의 순서로 고정합니다.
class RecipeAnswers {
  RecipeAnswers(Map<String, Set<String>> values)
      : selected = Map.unmodifiable({for (final category in recipeCategories) category.id: Set<String>.unmodifiable(values[category.id] ?? <String>{})});
  final Map<String, Set<String>> selected;
  List<RecipeOption> options(RecipeCategory category) => category.options
      .where((o) => selected[category.id]?.contains(o.id) ?? false).toList();
  bool get complete => recipeCategories.every((c) {
    final actual = options(c).length;
    return actual >= 1 && actual <= 2 && actual == (selected[c.id]?.length ?? 0);
  }) && selected.keys.every((id) => recipeCategories.any((c) => c.id == id));
  Map<String, List<String>> toPrompt() => {
    for (final c in recipeCategories) c.label: options(c).map((o) => o.label).toList(),
  };
  List<String> get ingredientLabels => [
    for (final category in recipeCategories) ...options(category).map((option) => option.label),
  ];

  /// Search only categories the user selected; do not add a hidden extra genre.
  List<String> get searchQueries => options(recipeCategories.firstWhere((category) => category.id == 'genre'))
    .map((option) => switch (option.id) {
      'genre_humanities' => '인문 철학',
      'genre_psychology' => '심리 자기계발',
      'genre_society' => '사회 역사',
      'genre_science' => '과학 기술',
      _ => option.label,
    }).toList();
}
