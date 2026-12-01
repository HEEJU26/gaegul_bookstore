/// 작성: 기존 개발팀
/// 클래스: StoryHighlight
/// 목적: 이야기 본문의 형광펜 구간 하나. 위치는 Dart 문자열(UTF-16) 기준이며
///       형광펜은 본문 글을 바꾸지 않는다.
class StoryHighlight {
  /// 작성: 기존 개발팀
  /// 함수: StoryHighlight
  /// 목적: 형광펜 구간을 만든다.
  /// 인자: start — 시작 위치(포함)
  ///       end — 끝 위치(포함 안 함)
  ///       color — 색 번호(0~3: 연두·파랑·분홍·노랑)
  const StoryHighlight(this.start, this.end, this.color);
  final int start, end, color;

  /// 작성: 기존 개발팀
  /// 함수: toMap
  /// 목적: Firestore에 저장할 형태로 바꾼다.
  Map<String, dynamic> toMap() => {'start': start, 'end': end, 'color': color};

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 00:03 · 박건준
  /// 함수: read
  /// 목적: 저장된 형광펜 목록을 검사해 읽는다. 최대 20곳, 위치가 본문 안이고
  ///       글자(서로게이트 쌍)를 자르지 않으며 서로 겹치지 않아야 한다.
  /// 인자: value — 저장된 값. null이면 빈 목록
  ///       body — 본문
  /// 반환: 시작 위치순 목록. 맞지 않으면 `StateError`
  /// 근거: 미확인 — 최대 20곳
  static List<StoryHighlight> read(Object? value, String body) {
    if (value == null) return [];
    if (value is! List || value.length > 20) throw StateError('강조 표시는 20곳까지 저장할 수 있어.');
    final result = <StoryHighlight>[];
    for (final item in value) {
      if (item is! Map || item.length != 3 || item['start'] is! int ||
          item['end'] is! int || item['color'] is! int) {
        throw StateError('강조 표시 정보가 이상해.');
      }
      final s = item['start'] as int, e = item['end'] as int, c = item['color'] as int;
      if (s < 0 || e <= s || e > body.length || c < 0 || c > 3 ||
          !_boundary(body, s) || !_boundary(body, e)) {
        throw StateError('강조 위치가 본문과 맞지 않아요.');
      }
      result.add(StoryHighlight(s, e, c));
    }
    result.sort((a, b) => a.start.compareTo(b.start));
    for (var i = 1; i < result.length; i++) {
      if (result[i].start < result[i - 1].end) throw StateError('강조 영역이 겹쳐 있어.');
    }
    return result;
  }

  /// 작성: 기존 개발팀
  /// 함수: _boundary
  /// 목적: 위치가 이모지 같은 서로게이트 쌍 가운데가 아닌지 본다.
  /// 인자: text — 본문
  ///       i — 위치
  /// 반환: 글자 경계면 true
  static bool _boundary(String text, int i) => i == 0 || i == text.length ||
    !(text.codeUnitAt(i) >= 0xDC00 && text.codeUnitAt(i) <= 0xDFFF &&
      text.codeUnitAt(i - 1) >= 0xD800 && text.codeUnitAt(i - 1) <= 0xDBFF);

  /// 작성: 기존 개발팀
  /// 함수: paint
  /// 목적: 구간에 색을 칠하거나(색 있음) 지운다(색 null). 기존 형광펜 중 겹친
  ///       부분은 잘라 내고, 맞닿은 같은 색 구간은 하나로 합친다.
  /// 인자: old — 기존 형광펜
  ///       body — 본문
  ///       start — 칠할 시작 위치
  ///       end — 칠할 끝 위치
  ///       color — 색 번호. null이면 지우기
  /// 반환: 검사를 마친 새 목록. 제한을 넘으면 `StateError`
  static List<StoryHighlight> paint(List<StoryHighlight> old, String body,
      int start, int end, int? color) {
    final next = <StoryHighlight>[];
    for (final h in old) {
      if (h.end <= start || h.start >= end) { next.add(h); continue; }
      if (h.start < start) next.add(StoryHighlight(h.start, start, h.color));
      if (h.end > end) next.add(StoryHighlight(end, h.end, h.color));
    }
    if (color != null) next.add(StoryHighlight(start, end, color));
    next.sort((a, b) => a.start.compareTo(b.start));
    final merged = <StoryHighlight>[];
    for (final h in next) {
      if (merged.isNotEmpty && merged.last.end == h.start && merged.last.color == h.color) {
        final previous = merged.removeLast();
        merged.add(StoryHighlight(previous.start, h.end, h.color));
      } else { merged.add(h); }
    }
    return read(merged.map((h) => h.toMap()).toList(), body);
  }

  /// 작성: 기존 개발팀
  /// 함수: trimmed
  /// 목적: 저장 전 본문 앞뒤 공백을 지울 때 형광펜 위치도 같이 옮긴다.
  /// 인자: marks — 형광펜
  ///       body — 공백을 지우기 전 본문
  /// 반환: 공백을 지운 본문 기준 목록
  static List<StoryHighlight> trimmed(List<StoryHighlight> marks, String body) {
    final offset = body.length - body.trimLeft().length;
    final clean = body.trim();
    final result = <StoryHighlight>[];
    for (final h in marks) {
      final s = (h.start - offset).clamp(0, clean.length).toInt();
      final e = (h.end - offset).clamp(0, clean.length).toInt();
      if (e > s) result.add(StoryHighlight(s, e, h.color));
    }
    return read(result.map((h) => h.toMap()).toList(), clean);
  }
}
