import 'dart:io';

import 'src/dart_source.dart';

/// 작성: 2026-11-27 16:02 · 박건준
/// 변수: _usage
/// 목적: 잘못된 인자를 받았을 때 보여 줄 사용법.
const _usage = '''
사용법: dart run tool/check_comment_only_diff.dart [옵션]

git에 올린(staged) 변경이 주석·공백만 바꿨는지 검사한다(lib/, test/, android/).
주석과 공백을 뺀 코드 조각을 HEAD와 비교해, 다르면 위치를 보여 주고 1로 끝난다.

  --worktree          올린 변경 대신 작업 폴더의 변경을 HEAD와 비교한다
  --base <커밋>       HEAD 대신 이 커밋과 비교한다. 단계 전체를 한 번에 검사할 때
                      쓴다(예: --base stage/01-cleanup)
  --allow-test-names  test(), testWidgets(), group()의 첫 문자열(테스트 이름)
                      변경은 허용한다
  --allow-deleted     파일 삭제를 허용한다
''';

/// 작성: 2026-11-27 16:02 · 박건준
/// 변수: _checkedExtensions
/// 목적: 검사하는 파일 확장자. Dart와 Kotlin은 주석 문법이 같아 한 분석기로
///       나눈다.
const _checkedExtensions = ['.dart', '.kt'];

/// 작성: 2026-11-27 16:02 · 박건준
/// 변수: _checkedFolders
/// 목적: 검사하는 앱 코드 폴더. `tool/` 같은 보조 코드는 검사하지 않는다.
const _checkedFolders = ['lib/', 'test/', 'android/'];

/// 작성: 2026-11-27 16:02 · 박건준
/// 변수: _testCalls
/// 목적: 첫 문자열 인자가 테스트 이름인 함수들.
const _testCalls = {'test', 'testWidgets', 'group'};

/// 작성: 2026-11-27 16:02 · 박건준
/// 수정: 2026-11-27 16:41 · 박건준
/// 함수: main
/// 목적: 변경된 파일마다 주석을 뺀 코드 조각이 HEAD와 같은지 검사한다.
///       1. `git diff --name-status`로 기준 커밋(기본 HEAD) 이후 바뀐 파일을
///          모은다(이름 변경 포함)
///       2. 추가된 파일은 코드 추가로 보고 실패 처리한다
///       3. 삭제는 `--allow-deleted`일 때만 허용한다
///       4. 수정·이름 변경 파일은 조각 목록을 비교해 첫 차이를 출력한다
/// 인자: args — 명령줄 옵션(`_usage` 참고)
/// 반환: 없음. 차이가 있으면 종료 코드 1, 없으면 0으로 끝낸다
void main(List<String> args) {
  const known = {'--worktree', '--allow-test-names', '--allow-deleted'};
  final baseAt = args.indexOf('--base');
  final base = baseAt >= 0 && baseAt + 1 < args.length ? args[baseAt + 1] : 'HEAD';
  final options = [
    for (var i = 0; i < args.length; i++)
      if (i != baseAt && i != baseAt + 1) args[i],
  ];
  if ((baseAt >= 0 && base == 'HEAD') ||
      options.any((arg) => !known.contains(arg))) {
    stderr.write(_usage);
    exit(2);
  }
  final worktree = args.contains('--worktree');
  final allowTestNames = args.contains('--allow-test-names');
  final allowDeleted = args.contains('--allow-deleted');

  final status = runGit([
    'diff', '--name-status', '-M', if (!worktree) '--cached', base,
  ]);
  var checked = 0;
  final problems = <String>[];
  for (final line in status.split('\n').where((l) => l.trim().isNotEmpty)) {
    final parts = line.split('\t');
    final code = parts.first;
    final oldPath = parts[1];
    final newPath = parts.length > 2 ? parts[2] : parts[1];
    final inScope = [oldPath, newPath].any((path) =>
        _checkedExtensions.any(path.endsWith) &&
        _checkedFolders.any(path.startsWith));
    if (!inScope) continue;
    if (code.startsWith('A')) {
      problems.add('$newPath: 새 파일이 추가됐다(코드 추가)');
      continue;
    }
    if (code.startsWith('D')) {
      if (!allowDeleted) problems.add('$oldPath: 파일이 삭제됐다');
      continue;
    }
    checked++;
    final before = runGit(['show', '$base:$oldPath']);
    final after = worktree
        ? File(newPath).readAsStringSync()
        : runGit(['show', ':$newPath']);
    final difference = _firstDifference(before, after, allowTestNames);
    if (difference != null) problems.add('$newPath: $difference');
  }

  if (problems.isEmpty) {
    stdout.writeln('통과: 파일 $checked개에서 주석·공백 외 변경 없음');
    exit(0);
  }
  stdout.writeln('실패: 주석이 아닌 변경 ${problems.length}건');
  for (final problem in problems) {
    stdout.writeln('- $problem');
  }
  exit(1);
}

/// 작성: 2026-11-27 16:02 · 박건준
/// 함수: _codeTokens
/// 목적: 소스에서 주석·공백을 뺀 조각 문자열 목록을 만든다.
///       테스트 이름 허용 시 `test(` 뒤 첫 문자열을 같은 자리표시자로 바꿔
///       이름 변경을 차이로 세지 않는다.
/// 인자: source — 분석한 소스
///       allowTestNames — 테스트 이름 변경 허용 여부
/// 반환: 조각 문자열 목록(소스 순서)
List<String> _codeTokens(DartSource source, bool allowTestNames) {
  final tokens = source.tokens;
  final texts = [for (final token in tokens) token.text];
  if (!allowTestNames) return texts;
  for (var i = 0; i + 2 < tokens.length; i++) {
    if (_testCalls.contains(tokens[i].text) && tokens[i + 1].text == '(' &&
        tokens[i + 2].kind == TokenKind.string) {
      texts[i + 2] = '<테스트 이름>';
    }
  }
  return texts;
}

/// 작성: 2026-11-27 16:02 · 박건준
/// 함수: _firstDifference
/// 목적: 두 소스의 코드 조각을 앞에서부터 비교해 처음 다른 곳을 설명한다.
/// 인자: before — HEAD 쪽 파일 내용
///       after — 비교할 쪽 파일 내용
///       allowTestNames — 테스트 이름 변경 허용 여부
/// 반환: 다르면 "이전 N줄 … / 이후 M줄 …" 설명, 같으면 null
String? _firstDifference(String before, String after, bool allowTestNames) {
  final oldSource = DartSource(before);
  final newSource = DartSource(after);
  final oldTokens = _codeTokens(oldSource, allowTestNames);
  final newTokens = _codeTokens(newSource, allowTestNames);
  final length = oldTokens.length < newTokens.length
      ? oldTokens.length : newTokens.length;
  var index = 0;
  while (index < length && oldTokens[index] == newTokens[index]) {
    index++;
  }
  if (index == length && oldTokens.length == newTokens.length) return null;

  String describe(DartSource source, int i) {
    if (i >= source.tokens.length) return '파일 끝';
    final line = source.lineOf(source.tokens[i].offset);
    return '$line줄 `${source.lineText(line).trim()}`';
  }

  return '이전 ${describe(oldSource, index)} / 이후 ${describe(newSource, index)}';
}
