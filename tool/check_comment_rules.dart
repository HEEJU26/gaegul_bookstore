import 'dart:io';

import 'src/dart_source.dart';

/// 작성: 2026-11-27 16:10 · 박건준
/// 변수: _usage
/// 목적: 잘못된 인자를 받았을 때 보여 줄 사용법.
const _usage = '''
사용법: dart run tool/check_comment_rules.dart [--summary] [경로 ...]

docs/dev/주석_규칙.md 중 기계로 확인할 수 있는 항목을 검사한다.
경로를 주지 않으면 lib/와 test/ 전체를 본다.

  - 주석이 들어 있는 줄이 80자를 넘는가
  - 해요체·합쇼체(~요, ~니다) 주석, 영어 서술 주석
  - 날짜·담당 없는 TODO
  - 파일 머리(첫 import 앞) 주석
  - 함수·클래스·생성자·상수·최상위 변수에 라벨 블록이 있는가
    (작성 → 수정 → 함수/클래스/변수 → 목적 순서, 인스턴스 필드에 변수: 금지)

  --summary  위반을 하나씩 보여 주지 않고 파일별 개수만 보여 준다
''';

/// 작성: 2026-11-27 16:10 · 박건준
/// 변수: excludedPaths
/// 목적: 검사하지 않는 파일·폴더.
/// 근거: 기획 — 02_주석정리.md "하지 말 것". 자동 생성 파일과 03단계에서
///       지울 이달의 이야기는 주석을 달지 않는다
const excludedPaths = [
  'lib/firebase_options.dart',
  'lib/features/monthly_story/',
  'test/features/monthly_story/',
];

/// 작성: 2026-11-27 16:10 · 박건준
/// 변수: _labelOrder
/// 목적: 선언 주석 라벨의 정해진 순서. 함수·클래스·변수는 같은 자리다.
/// 근거: 기획 — 주석_규칙.md 2장
const _labelOrder = {
  '작성': 0, '수정': 1, '함수': 2, '클래스': 2, '변수': 2,
  '목적': 3, '인자': 4, '반환': 5, '식': 6, '근거': 7, '미구현': 8,
};

/// 작성: 2026-11-27 16:10 · 박건준
/// 변수: _classKeywords
/// 목적: 이 낱말이 나오면 클래스 꼴 선언(본문 안에 멤버가 있음)으로 본다.
const _classKeywords = {'class', 'enum', 'mixin', 'extension'};

/// 작성: 2026-11-27 16:10 · 박건준
/// 변수: _politeEnding
/// 목적: 해요체·합쇼체 문장 끝을 찾는다. `필요`, `강요`처럼 `요`로 끝나는
///       낱말과 평서형 `아니다`는 앞 글자로 걸러 낸다.
final _politeEnding = RegExp(
    r'(?<![필중주개불소수강])요(?=[.!?…)\]]*(\s|$))|(?<!아)니다(?=[.!?…)\]]*(\s|$))');

/// 작성: 2026-11-27 16:10 · 박건준
/// 변수: _englishSentence
/// 목적: 영어 낱말이 세 개 이상 이어지고 그중 둘 이상이 소문자로 시작하면
///       영어 서술로 본다. `Firebase AI Logic` 같은 고유명사는 넘어간다.
///       백틱 안의 코드는 미리 지우고 검사한다.
final _englishWords = RegExp(r"[A-Za-z][A-Za-z']+(?:[,.]? [A-Za-z][A-Za-z']+){2,}");

/// 작성: 2026-11-27 16:10 · 박건준
/// 변수: _todoFormat
/// 목적: 허용하는 할 일 주석 형식(담당·날짜 포함). 예는 주석_규칙.md 8장.
final _todoFormat = RegExp(r'TODO\([^,()]+, \d{4}-\d{2}-\d{2}\): \S');

/// 작성: 2026-11-27 16:10 · 박건준
/// 클래스: Violation
/// 목적: 규칙 위반 하나(파일·줄·설명).
class Violation {
  /// 작성: 2026-11-27 16:10 · 박건준
  /// 함수: Violation
  /// 목적: 위반 하나를 만든다.
  /// 인자: path — 파일 경로
  ///       line — 1부터 세는 줄 번호
  ///       message — 어떤 규칙을 어겼는지
  const Violation(this.path, this.line, this.message);

  final String path;
  final int line;
  final String message;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: main
/// 목적: 경로 아래 Dart 파일을 모아 주석 형식과 라벨 블록을 검사하고 결과를
///       출력한다.
/// 인자: args — `--summary`와 검사할 경로 목록
/// 반환: 없음. 위반이 있으면 종료 코드 1, 없으면 0으로 끝낸다
void main(List<String> args) {
  final summary = args.contains('--summary');
  final paths = args.where((arg) => !arg.startsWith('--')).toList();
  if (args.any((arg) => arg.startsWith('--') && arg != '--summary')) {
    stderr.write(_usage);
    exit(2);
  }
  final files = _collect(paths.isEmpty ? ['lib', 'test'] : paths);
  final violations = <Violation>[];
  for (final path in files) {
    final source = DartSource(File(path).readAsStringSync());
    violations
      ..addAll(_checkCommentText(path, source))
      ..addAll(_checkFileHead(path, source))
      ..addAll(_checkDeclarations(path, source));
  }
  if (violations.isEmpty) {
    stdout.writeln('통과: 파일 ${files.length}개');
    exit(0);
  }
  if (summary) {
    final counts = <String, int>{};
    for (final violation in violations) {
      counts[violation.path] = (counts[violation.path] ?? 0) + 1;
    }
    for (final entry in counts.entries) {
      stdout.writeln('${entry.value.toString().padLeft(4)}  ${entry.key}');
    }
  } else {
    for (final violation in violations) {
      stdout.writeln('${violation.path}:${violation.line}: ${violation.message}');
    }
  }
  stdout.writeln('위반 ${violations.length}건 (파일 ${files.length}개 검사)');
  exit(1);
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _collect
/// 목적: 경로(파일 또는 폴더) 아래 Dart 파일을 모으고 제외 목록을 뺀다.
/// 인자: paths — 파일·폴더 경로 목록
/// 반환: `/`로 구분한 파일 경로 목록(정렬됨)
List<String> _collect(List<String> paths) {
  final found = <String>{};
  for (final path in paths) {
    final type = FileSystemEntity.typeSync(path);
    if (type == FileSystemEntityType.file) {
      found.add(path.replaceAll(r'\', '/'));
    } else if (type == FileSystemEntityType.directory) {
      for (final entity in Directory(path).listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          found.add(entity.path.replaceAll(r'\', '/'));
        }
      }
    }
  }
  return found
      .where((path) => !excludedPaths.any(path.startsWith))
      .toList()
    ..sort();
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _commentLines
/// 목적: 주석 하나를 줄 단위로 나눠 (줄 번호, 주석 글) 쌍으로 돌려준다.
/// 인자: source — 분석한 소스
///       comment — 나눌 주석
/// 반환: 주석이 걸친 줄마다 하나씩. 글에서 `//`, `///`, `/*`, `*`는 뺀다
Iterable<(int, String)> _commentLines(DartSource source, Comment comment) sync* {
  final raw = source.text.substring(comment.start, comment.end);
  final first = source.lineOf(comment.start);
  final lines = raw.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final text = lines[i]
        .replaceAll('\r', '')
        .replaceFirst(RegExp(r'^\s*(///?|/\*\*?|\*/?)'), '')
        .replaceFirst(RegExp(r'\*/\s*$'), '')
        .trim();
    yield (first + i, text);
  }
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _checkCommentText
/// 목적: 주석마다 길이·말투·영어·TODO 형식을 검사한다.
/// 인자: path — 파일 경로(보고용)
///       source — 분석한 소스
/// 반환: 위반 목록
List<Violation> _checkCommentText(String path, DartSource source) {
  final found = <Violation>[];
  final longLines = <int>{};
  for (final comment in source.comments) {
    for (final (line, text) in _commentLines(source, comment)) {
      final full = source.lineText(line);
      if (full.runes.length > 80 && longLines.add(line)) {
        found.add(Violation(path, line, '주석이 있는 줄이 80자를 넘는다(${full.runes.length}자)'));
      }
      final plain = text.replaceAll(RegExp(r'`[^`]*`'), '').replaceAll(RegExp(r'https?://\S+'), '');
      if (_politeEnding.hasMatch(plain)) {
        found.add(Violation(path, line, '해요체·합쇼체 주석: $text'));
      }
      final nameLabel = RegExp(r'^(함수|클래스|변수): ').hasMatch(plain);
      if (!nameLabel && _isEnglishSentence(plain)) {
        found.add(Violation(path, line, '영어 서술 주석: $text'));
      }
      if (plain.startsWith('TODO') && !_todoFormat.hasMatch(plain)) {
        found.add(Violation(path, line, '형식 없는 TODO: $text'));
      }
    }
  }
  return found;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _isEnglishSentence
/// 목적: 주석 글에 영어 서술이 있는지 판단한다(`_englishWords` 참고).
/// 인자: text — 백틱 코드를 지운 주석 글
/// 반환: 소문자로 시작하는 낱말이 둘 이상인 영어 낱말 묶음이 있으면 true
bool _isEnglishSentence(String text) {
  for (final match in _englishWords.allMatches(text)) {
    final words = match.group(0)!.split(RegExp(r'[,.]? '));
    final lower = words.where((w) => w.codeUnitAt(0) >= 97).length;
    if (lower >= 2) return true;
  }
  return false;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _checkFileHead
/// 목적: 파일이 지시문(import 등)으로 시작할 때 그 앞에 주석이 있으면 파일
///       머리 주석으로 보고한다. 선언으로 시작하면 그 주석은 선언 주석이다.
/// 인자: path — 파일 경로(보고용)
///       source — 분석한 소스
/// 반환: 위반 목록(최대 1건)
/// 근거: 기획 — 주석_규칙.md 1장, 파일 머리에는 아무것도 두지 않는다
List<Violation> _checkFileHead(String path, DartSource source) {
  if (source.tokens.isEmpty || source.comments.isEmpty) return const [];
  const directives = {'import', 'export', 'library', 'part'};
  if (!directives.contains(source.tokens.first.text)) return const [];
  final first = source.comments.first;
  if (first.start < source.tokens.first.offset) {
    return [Violation(path, source.lineOf(first.start), '파일 머리 주석')];
  }
  return const [];
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 클래스: _Declaration
/// 목적: 라벨 블록 검사 대상인 선언 하나.
class _Declaration {
  /// 작성: 2026-11-27 16:10 · 박건준
  /// 함수: _Declaration
  /// 목적: 선언 하나를 만든다.
  /// 인자: start — 선언 첫 조각의 순번(어노테이션 포함)
  ///       end — 선언 마지막 조각의 순번
  ///       kind — `함수`·`클래스`·`변수`·`필드` 중 하나
  ///       name — 선언 이름(생성자는 `Foo.named`)
  ///       needsLabel — 라벨 블록이 반드시 있어야 하면 true
  const _Declaration(this.start, this.end, this.kind, this.name,
      {required this.needsLabel});

  final int start;
  final int end;
  final String kind;
  final String name;
  final bool needsLabel;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _checkDeclarations
/// 목적: 최상위 선언과 클래스 멤버마다 바로 위 문서 주석을 검사한다.
///       - 함수·클래스·생성자·최상위 변수·`static const`는 라벨 블록 필수
///       - 상수 묶음은 첫 항목의 라벨 블록 뒤로 한 줄 주석만 단 항목을 허용
///       - 인스턴스 필드에 `변수:` 라벨이 있으면 위반
///       - 라벨 순서, 첫 라벨, `목적:` 누락을 확인한다
/// 인자: path — 파일 경로(보고용)
///       source — 분석한 소스
/// 반환: 위반 목록
List<Violation> _checkDeclarations(String path, DartSource source) {
  final found = <Violation>[];
  final declarations = <_Declaration>[];
  _splitDeclarations(source.tokens, 0, source.tokens.length, false, declarations);
  // 바로 앞 선언이 라벨 블록을 가진 변수(또는 그 묶음 항목)였는가
  var inVariableGroup = false;
  for (final declaration in declarations) {
    final previousEnd = declaration.start == 0
        ? 0
        : source.tokens[declaration.start - 1].offset +
            source.tokens[declaration.start - 1].text.length;
    final startOffset = source.tokens[declaration.start].offset;
    final docs = source.comments
        .where((c) => c.doc && c.start >= previousEnd && c.end <= startOffset);
    final labels = <String>[];
    for (final comment in docs) {
      for (final (_, text) in _commentLines(source, comment)) {
        final match = RegExp(r'^([가-힣]+):').firstMatch(text);
        if (match != null && _labelOrder.containsKey(match.group(1))) {
          labels.add(match.group(1)!);
        }
      }
    }
    final line = source.lineOf(startOffset);
    final where = '${declaration.kind} `${declaration.name}`';
    if (declaration.kind != '변수') inVariableGroup = false;
    if (declaration.kind == '필드') {
      if (labels.isNotEmpty) found.add(Violation(path, line, '$where: 인스턴스 필드에 라벨'));
      continue;
    }
    if (labels.isEmpty) {
      // 규칙 3-1: 상수 묶음의 항목은 같은 줄이나 바로 윗줄의 한 줄 주석으로 충분하다
      final groupItem = declaration.kind == '변수' && inVariableGroup &&
          source.comments.any((c) {
            final commentLine = source.lineOf(c.start);
            return !c.doc && (commentLine == line || commentLine == line - 1);
          });
      if (declaration.needsLabel && !groupItem) {
        found.add(Violation(path, line, '$where: 라벨 블록 없음'));
      }
      inVariableGroup = groupItem;
      continue;
    }
    inVariableGroup = declaration.kind == '변수';
    if (labels.first != '작성') {
      found.add(Violation(path, line, '$where: 첫 줄이 작성:이 아니다'));
    }
    if (!labels.any((label) => _labelOrder[label] == 2)) {
      found.add(Violation(path, line, '$where: 함수/클래스/변수 라벨 없음'));
    }
    if (!labels.contains('목적')) {
      found.add(Violation(path, line, '$where: 목적: 없음'));
    }
    for (var i = 1; i < labels.length; i++) {
      if (_labelOrder[labels[i]]! < _labelOrder[labels[i - 1]]!) {
        found.add(Violation(path, line, '$where: 라벨 순서가 틀렸다(${labels.join('→')})'));
        break;
      }
    }
  }
  return found;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _splitDeclarations
/// 목적: 조각 범위를 선언 단위로 나눠 `out`에 담는다. 클래스 꼴 선언은 본문을
///       다시 나눠 멤버까지 담는다.
///       - 괄호 깊이 0에서 `;`이나 깊이 0으로 돌아오는 `}`가 선언 끝이다
///       - enum 본문은 첫 `;` 앞의 값 목록을 건너뛴다
/// 인자: tokens — 파일 전체 조각
///       from — 범위 시작 순번
///       to — 범위 끝 순번(포함 안 함)
///       inClass — 클래스 본문 안이면 true
///       out — 찾은 선언을 담을 목록
void _splitDeclarations(List<Token> tokens, int from, int to, bool inClass,
    List<_Declaration> out) {
  var start = from;
  var depth = 0;
  for (var i = from; i < to; i++) {
    final text = tokens[i].text;
    if (text == '{' || text == '(' || text == '[') depth++;
    if (text == '}' || text == ')' || text == ']') depth--;
    final ends = depth == 0 && (text == ';' || text == '}');
    if (!ends) continue;
    if (i >= start && !(i == start && text == ';')) {
      _classify(tokens, start, i, inClass, out);
    }
    start = i + 1;
  }
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _classify
/// 목적: 선언 하나의 종류·이름을 판단해 `out`에 담는다.
///       import·export·part·library 지시문과 빈 선언은 건너뛴다.
/// 인자: tokens — 파일 전체 조각
///       start — 선언 첫 조각 순번
///       end — 선언 마지막 조각 순번(포함)
///       inClass — 클래스 본문 안이면 true
///       out — 찾은 선언을 담을 목록
void _classify(List<Token> tokens, int start, int end, bool inClass,
    List<_Declaration> out) {
  var i = start;
  // 어노테이션(@override, @Deprecated('...'))은 선언 이름 판단에서 뺀다
  while (i <= end && tokens[i].text == '@') {
    i += 2;
    while (i <= end && tokens[i].text == '.') {
      i += 2;
    }
    if (i <= end && tokens[i].text == '(') i = _skipGroup(tokens, i) + 1;
  }
  if (i > end) return;
  const directives = {'import', 'export', 'part', 'library'};
  if (directives.contains(tokens[i].text)) return;

  final classAt = _indexWhere(tokens, i, end, (t) => _classKeywords.contains(t.text));
  final braceAt = _indexWhere(tokens, i, end, (t) => t.text == '{');
  final equalsAt = _indexWhere(tokens, i, end, (t) => t.text == '=');
  final isClass = classAt >= 0 && (braceAt < 0 || classAt < braceAt) &&
      (equalsAt < 0 || classAt < equalsAt);
  if (isClass) {
    final keyword = tokens[classAt].text;
    var name = classAt + 1 <= end ? tokens[classAt + 1].text : '';
    if (keyword == 'extension' && (name == 'on' || name == 'type')) {
      name = name == 'type' ? tokens[classAt + 2].text : '(이름 없는 extension)';
    }
    out.add(_Declaration(start, end, '클래스', name, needsLabel: true));
    if (braceAt >= 0) {
      var bodyStart = braceAt + 1;
      if (keyword == 'enum') {
        final semicolon = _indexAtDepth(tokens, bodyStart, end, ';');
        if (semicolon < 0) return;
        bodyStart = semicolon + 1;
      }
      _splitDeclarations(tokens, bodyStart, end, true, out);
    }
    return;
  }
  if (tokens[i].text == 'typedef') {
    out.add(_Declaration(start, end, '클래스', tokens[i + 1].text, needsLabel: true));
    return;
  }

  // 함수인지 변수인지: 이름 뒤에 `(`나 get/set/operator가 먼저 오면 함수다
  var isStatic = false, isConst = false;
  for (var k = i; k <= end; k++) {
    final text = tokens[k].text;
    if (text == '<') {
      k = _skipAngles(tokens, k, end);
      continue;
    }
    if (text == 'static') isStatic = true;
    if (text == 'const') isConst = true;
    if (text == 'get' || text == 'set' || text == 'operator') {
      final name = k + 1 <= end ? tokens[k + 1].text : text;
      out.add(_Declaration(start, end, '함수', name, needsLabel: true));
      return;
    }
    if (text == '(') {
      // 레코드 타입 필드(`({String a, int b})? _x;`)의 괄호는 타입이다
      if (k == i || (k > i && tokens[k - 1].text == 'Function')) {
        k = _skipGroup(tokens, k);
        continue;
      }
      out.add(_Declaration(start, end, '함수', _nameBefore(tokens, i, k), needsLabel: true));
      return;
    }
    final arrow = text == '=' && k + 1 <= end && tokens[k + 1].text == '>';
    if (arrow || text == '{') {
      out.add(_Declaration(start, end, '함수', _nameBefore(tokens, i, k), needsLabel: true));
      return;
    }
    if (text == '=' || text == ';' || text == ',' || k == end) {
      final name = _nameBefore(tokens, i, text == ';' || text == '=' || text == ',' ? k : k + 1);
      if (!inClass) {
        out.add(_Declaration(start, end, '변수', name, needsLabel: true));
      } else if (isStatic && isConst) {
        out.add(_Declaration(start, end, '변수', name, needsLabel: true));
      } else {
        out.add(_Declaration(start, end, isStatic ? '변수' : '필드', name,
            needsLabel: false));
      }
      return;
    }
  }
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _nameBefore
/// 목적: 위치 바로 앞의 이름을 돌려준다. `Foo.named(`처럼 점으로 이어진
///       생성자 이름은 합친다.
/// 인자: tokens — 파일 전체 조각
///       floor — 더 앞으로 가지 않을 순번
///       at — 이름 바로 뒤 조각 순번
/// 반환: 선언 이름. 찾지 못하면 `?`
String _nameBefore(List<Token> tokens, int floor, int at) {
  var k = at - 1;
  if (k < floor) return '?';
  var name = tokens[k].text;
  while (k - 2 >= floor && tokens[k - 1].text == '.') {
    name = '${tokens[k - 2].text}.$name';
    k -= 2;
  }
  return name;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _skipGroup
/// 목적: 여는 괄호에서 짝이 맞는 닫는 괄호 위치를 찾는다.
/// 인자: tokens — 파일 전체 조각
///       open — 여는 괄호 순번
/// 반환: 닫는 괄호 순번
int _skipGroup(List<Token> tokens, int open) {
  var depth = 0;
  for (var k = open; k < tokens.length; k++) {
    final text = tokens[k].text;
    if (text == '(' || text == '[' || text == '{') depth++;
    if (text == ')' || text == ']' || text == '}') {
      depth--;
      if (depth == 0) return k;
    }
  }
  return tokens.length - 1;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _skipAngles
/// 목적: 타입 인자 `<...>`를 건너뛴다. 중첩(`Map<String, List<int>>`)을 센다.
/// 인자: tokens — 파일 전체 조각
///       open — `<` 순번
///       end — 더 가지 않을 순번
/// 반환: 짝이 맞는 `>` 순번. 못 찾으면 `open`
int _skipAngles(List<Token> tokens, int open, int end) {
  var depth = 0;
  for (var k = open; k <= end; k++) {
    final text = tokens[k].text;
    if (text == '<') depth++;
    if (text == '>') {
      depth--;
      if (depth == 0) return k;
    }
    if (text == ';' || text == '{' || text == '=') return open;
  }
  return open;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _indexWhere
/// 목적: 범위 안에서 조건에 맞는 첫 조각 순번을 찾는다(괄호 깊이 무시).
/// 인자: tokens — 파일 전체 조각
///       from — 시작 순번
///       to — 끝 순번(포함)
///       test — 조건
/// 반환: 찾은 순번, 없으면 -1
int _indexWhere(List<Token> tokens, int from, int to, bool Function(Token) test) {
  for (var k = from; k <= to; k++) {
    if (test(tokens[k])) return k;
  }
  return -1;
}

/// 작성: 2026-11-27 16:10 · 박건준
/// 함수: _indexAtDepth
/// 목적: 범위 안에서 괄호 깊이 0에 있는 특정 조각을 찾는다.
/// 인자: tokens — 파일 전체 조각
///       from — 시작 순번
///       to — 끝 순번(포함 안 함)
///       text — 찾을 조각
/// 반환: 찾은 순번, 없으면 -1
int _indexAtDepth(List<Token> tokens, int from, int to, String text) {
  var depth = 0;
  for (var k = from; k < to; k++) {
    final t = tokens[k].text;
    if (t == '{' || t == '(' || t == '[') depth++;
    if (t == '}' || t == ')' || t == ']') depth--;
    if (depth == 0 && t == text) return k;
  }
  return -1;
}
