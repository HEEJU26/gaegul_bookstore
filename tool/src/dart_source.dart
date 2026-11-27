import 'dart:convert';
import 'dart:io';

/// 작성: 2026-11-27 16:02 · 박건준
/// 클래스: TokenKind
/// 목적: 주석을 뺀 소스 조각의 종류. 코드 비교와 선언 찾기에 쓴다.
enum TokenKind { word, punct, string }

/// 작성: 2026-11-27 16:02 · 박건준
/// 클래스: Token
/// 목적: 주석·공백을 뺀 소스 조각 하나. 문자열 리터럴은 보간까지 포함해
///       통째로 한 조각이다.
class Token {
  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: Token
  /// 목적: 조각 하나를 만든다.
  /// 인자: text — 원문 그대로의 조각
  ///       offset — 소스 안에서 조각이 시작하는 위치(0부터)
  ///       kind — 조각 종류
  const Token(this.text, this.offset, this.kind);

  final String text;
  final int offset;
  final TokenKind kind;
}

/// 작성: 2026-11-27 16:02 · 박건준
/// 클래스: Comment
/// 목적: 소스 안의 주석 하나(`//`, `///`, `/* */`)의 위치와 종류.
class Comment {
  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: Comment
  /// 목적: 주석 하나를 만든다.
  /// 인자: start — 주석이 시작하는 위치(0부터)
  ///       end — 주석이 끝난 다음 위치
  ///       doc — `///` 문서 주석이면 true
  const Comment(this.start, this.end, {required this.doc});

  final int start;
  final int end;
  final bool doc;
}

/// 작성: 2026-11-27 16:02 · 박건준
/// 클래스: DartSource
/// 목적: Dart(와 Kotlin) 소스를 조각과 주석으로 나눈다.
///       문자열 안의 `//`나 보간 `${...}`는 주석으로 보지 않는다.
class DartSource {
  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: DartSource
  /// 목적: 소스 전체를 한 번 훑어 조각·주석 목록과 줄 시작 위치를 만든다.
  /// 인자: text — 파일 내용 전체
  DartSource(this.text) {
    _lineStarts.add(0);
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 10) _lineStarts.add(i + 1);
    }
    _scan();
  }

  final String text;
  final List<Token> tokens = [];
  final List<Comment> comments = [];

  /// 각 줄이 시작하는 위치. `lineOf` 계산에 쓴다
  final List<int> _lineStarts = [];

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: lineOf
  /// 목적: 소스 위치가 몇 번째 줄인지 돌려준다.
  /// 인자: offset — 소스 안 위치(0부터)
  /// 반환: 1부터 세는 줄 번호
  int lineOf(int offset) {
    var low = 0, high = _lineStarts.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_lineStarts[mid] <= offset) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low + 1;
  }

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: lineText
  /// 목적: 줄 번호에 해당하는 줄 내용(줄바꿈 제외)을 돌려준다.
  /// 인자: line — 1부터 세는 줄 번호
  /// 반환: 줄 내용. `\r`은 뺀다
  String lineText(int line) {
    final start = _lineStarts[line - 1];
    final end = line < _lineStarts.length ? _lineStarts[line] - 1 : text.length;
    return text.substring(start, end).replaceAll('\r', '');
  }

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: _isWordChar
  /// 목적: 식별자·숫자를 이루는 글자인지 판단한다.
  /// 인자: c — 글자 코드
  /// 반환: 영문자·숫자·`_`·`$`이면 true
  static bool _isWordChar(int c) =>
      (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) ||
      c == 95 || c == 36;

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: _isQuote
  /// 목적: 작은따옴표·큰따옴표인지 판단한다.
  /// 인자: c — 글자 코드
  /// 반환: 따옴표면 true
  static bool _isQuote(int c) => c == 39 || c == 34;

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: _startsString
  /// 목적: 이 위치에서 문자열 리터럴(`'`, `"`, `r'`, `r"`)이 시작하는지 본다.
  /// 인자: i — 소스 안 위치
  /// 반환: 문자열이 시작하면 true
  bool _startsString(int i) {
    final c = text.codeUnitAt(i);
    if (_isQuote(c)) return true;
    if ((c == 114 || c == 82) && i + 1 < text.length &&
        _isQuote(text.codeUnitAt(i + 1))) {
      return i == 0 || !_isWordChar(text.codeUnitAt(i - 1));
    }
    return false;
  }

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: _scanString
  /// 목적: 문자열 리터럴 하나의 끝을 찾는다. 세 따옴표, raw 문자열,
  ///       `${...}` 보간 안의 중첩 문자열을 처리한다.
  /// 인자: start — 리터럴이 시작하는 위치(`r` 접두사 포함)
  /// 반환: 리터럴이 끝난 다음 위치
  int _scanString(int start) {
    var i = start;
    final raw = text[i] == 'r' || text[i] == 'R';
    if (raw) i++;
    final quote = text[i];
    final triple = text.startsWith(quote * 3, i);
    final close = triple ? quote * 3 : quote;
    i += close.length;
    while (i < text.length) {
      if (text.startsWith(close, i)) return i + close.length;
      final c = text[i];
      if (!raw && c == r'\') {
        i += 2;
        continue;
      }
      if (!raw && c == r'$' && i + 1 < text.length && text[i + 1] == '{') {
        i = _scanInterpolation(i + 2);
        continue;
      }
      if (!triple && c == '\n') return i;
      i++;
    }
    return i;
  }

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: _scanInterpolation
  /// 목적: `${` 다음부터 짝이 맞는 `}`까지 건너뛴다.
  /// 인자: start — `${` 바로 다음 위치
  /// 반환: 닫는 `}` 다음 위치
  int _scanInterpolation(int start) {
    var depth = 1;
    var i = start;
    while (i < text.length) {
      if (_startsString(i)) {
        i = _scanString(i);
        continue;
      }
      final c = text[i];
      if (c == '{') depth++;
      if (c == '}') {
        depth--;
        if (depth == 0) return i + 1;
      }
      i++;
    }
    return i;
  }

  /// 작성: 2026-11-27 16:02 · 박건준
  /// 함수: _scan
  /// 목적: 소스 전체를 조각과 주석으로 나눠 `tokens`, `comments`를 채운다.
  ///       `/* */`는 Dart처럼 중첩을 허용한다.
  void _scan() {
    var i = 0;
    while (i < text.length) {
      final c = text.codeUnitAt(i);
      if (c == 32 || c == 9 || c == 10 || c == 13) {
        i++;
        continue;
      }
      if (text.startsWith('//', i)) {
        var end = text.indexOf('\n', i);
        if (end < 0) end = text.length;
        final doc = text.startsWith('///', i) && !text.startsWith('////', i);
        comments.add(Comment(i, end, doc: doc));
        i = end;
        continue;
      }
      if (text.startsWith('/*', i)) {
        var depth = 0;
        var j = i;
        while (j < text.length) {
          if (text.startsWith('/*', j)) {
            depth++;
            j += 2;
          } else if (text.startsWith('*/', j)) {
            depth--;
            j += 2;
            if (depth == 0) break;
          } else {
            j++;
          }
        }
        comments.add(Comment(i, j, doc: text.startsWith('/**', i)));
        i = j;
        continue;
      }
      if (_startsString(i)) {
        final end = _scanString(i);
        tokens.add(Token(text.substring(i, end), i, TokenKind.string));
        i = end;
        continue;
      }
      if (_isWordChar(c)) {
        var j = i;
        while (j < text.length && _isWordChar(text.codeUnitAt(j))) {
          j++;
        }
        tokens.add(Token(text.substring(i, j), i, TokenKind.word));
        i = j;
        continue;
      }
      tokens.add(Token(text[i], i, TokenKind.punct));
      i++;
    }
  }
}

/// 작성: 2026-11-27 16:02 · 박건준
/// 함수: runGit
/// 목적: git 명령을 실행해 표준 출력을 UTF-8 문자열로 돌려준다.
/// 인자: args — git 뒤에 붙일 인자 목록
/// 반환: 표준 출력. 실패하면 `ProcessException`을 던진다
String runGit(List<String> args) {
  final result = Process.runSync('git', args,
      stdoutEncoding: utf8, stderrEncoding: utf8);
  if (result.exitCode != 0) {
    throw ProcessException('git', args, '${result.stderr}', result.exitCode);
  }
  return result.stdout as String;
}
