/// Offsets use Dart/Flutter UTF-16 indices. Highlights never alter story text.
class StoryHighlight {
  const StoryHighlight(this.start, this.end, this.color);
  final int start, end, color;
  Map<String, dynamic> toMap() => {'start': start, 'end': end, 'color': color};

  static List<StoryHighlight> read(Object? value, String body) {
    if (value == null) return [];
    if (value is! List || value.length > 20) throw StateError('강조 표시는 최대 20곳까지 저장할 수 있어요.');
    final result = <StoryHighlight>[];
    for (final item in value) {
      if (item is! Map || item.length != 3 || item['start'] is! int ||
          item['end'] is! int || item['color'] is! int) {
        throw StateError('강조 표시 정보를 확인해 주세요.');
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
      if (result[i].start < result[i - 1].end) throw StateError('강조 영역이 겹쳐 있어요.');
    }
    return result;
  }
  static bool _boundary(String text, int i) => i == 0 || i == text.length ||
    !(text.codeUnitAt(i) >= 0xDC00 && text.codeUnitAt(i) <= 0xDFFF &&
      text.codeUnitAt(i - 1) >= 0xD800 && text.codeUnitAt(i - 1) <= 0xDBFF);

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
