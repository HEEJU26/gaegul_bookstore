import 'package:flutter/material.dart';

/// 작성: 기존 개발팀
/// 변수: archiveBookColors
/// 목적: 책장의 책등·대체 표지 색 10가지.
const archiveBookColors = <Color>[
  Color(0xFFCCDCE2), Color(0xFFECE5CC), Color(0xFF4D4C85), Color(0xFF7B868A),
  Color(0xFF98B68B), Color(0xFFECDACD), Color(0xFF4E6178), Color(0xFFD8E3C7),
  Color(0xFFC8B4A5), Color(0xFFE5D29A),
];

/// 작성: 기존 개발팀
/// 함수: archiveBookColorIndex
/// 목적: 책 하나의 책등 색 번호를 정한다. 책 등록 때 `ShelfRepository`가 한
///       번 만드는 무작위 `reviewId`로 색을 고르므로, 앱을 다시 켜거나 기기가
///       바뀌거나 트랜잭션을 다시 시도해도 색이 그대로다. `books` 규칙에 필드를
///       더하지 않아도 된다.
/// 인자: bookId — 서재 책 문서 id(`reviewId`가 없을 때 쓴다)
///       reviewId — 책의 처음 이야기 id
/// 반환: `archiveBookColors` 순번
/// 식: djb2 해시(hash = hash × 33 + 글자) % 색 수
int archiveBookColorIndex({required String bookId, String reviewId = ''}) {
  final seed = reviewId.trim().isNotEmpty ? reviewId : bookId;
  var hash = 5381;
  for (final code in seed.codeUnits) {
    hash = (hash * 33 + code) & 0x7fffffff;
  }
  return hash % archiveBookColors.length;
}

/// 작성: 기존 개발팀
/// 함수: archiveBookColor
/// 목적: 책 하나의 책등 색을 돌려준다.
/// 인자: bookId — 서재 책 문서 id
///       reviewId — 책의 처음 이야기 id
Color archiveBookColor({required String bookId, String reviewId = ''}) =>
  archiveBookColors[archiveBookColorIndex(bookId: bookId, reviewId: reviewId)];

/// 작성: 기존 개발팀
/// 수정: 2026-12-02 01:16 · 박건준
/// 클래스: ArchiveBookCover
/// 목적: 기록 보관소의 책 표지. 표지가 없거나 읽는 중·실패하면 책등 색으로
///       칠한 대체 표지를 그린다.
class ArchiveBookCover extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:35 · 박건준
  /// 함수: ArchiveBookCover
  /// 목적: 표지 위젯을 만든다.
  /// 인자: title — 책 제목(화면 읽기 문구)
  ///       color — 대체 표지 색
  ///       url — 표지 주소
  ///       width — 너비. 높이는 너비의 `aspect`배
  ///       showTitle — 대체 표지에 제목 글자를 쓰면 true(홈 내 책장·표지 보기)
  ///       aspect — 높이 ÷ 너비. 기본 1.43(홈 책장은 피그마 90×132로 1.467, 15g)
  ///       radius — 모서리 반경. 기본 3(홈 책장은 피그마 5)
  ///       shadow — 그림자. 없으면 기본(2·3·5·14%)
  const ArchiveBookCover({super.key, required this.title, required this.color,
    this.url = '', this.width = 60, this.showTitle = false, this.aspect = 1.43, this.radius = 3, this.shadow});
  final String title, url;
  final Color color;
  final double width, aspect, radius;
  final List<BoxShadow>? shadow;
  final bool showTitle;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-02 01:16 · 박건준
  /// 함수: _colored
  /// 목적: 색으로 칠한 대체 표지(왼쪽 책등 그림자 포함). `showTitle`이면 제목을
  ///       가운데에 쓴다(어두운 색이면 밝은 글자).
  Widget _colored() => DecoratedBox(decoration: BoxDecoration(color: color,
    border: Border(left: BorderSide(color: Colors.black.withAlpha(31), width: width * .09))),
    child: SizedBox.expand(child: !showTitle ? null : Padding(
      padding: EdgeInsets.fromLTRB(width * .16, 6, width * .08, 6),
      child: Center(child: Text(title, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: (width * .13).clamp(9.0, 13.0), height: 1.25, fontWeight: FontWeight.w600,
          color: color.computeLuminance() < .24 ? const Color(0xFFFFFCF0) : const Color(0xFF413B30)))))));

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 01:35 · 박건준
  /// 함수: build
  /// 목적: `https` 주소면 표지를 읽어 그리고, 아니면 대체 표지를 그린다.
  @override Widget build(BuildContext context) {
    final safeUrl = url.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(safeUrl);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Semantics(label: '$title 책 표지', image: true, child: Container(width: width, height: width * aspect,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow ?? const [BoxShadow(color: Color(0x23000000), blurRadius: 5, offset: Offset(2, 3))]),
      child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: valid
        ? Image.network(safeUrl, fit: BoxFit.cover, excludeFromSemantics: true,
          loadingBuilder: (_, child, progress) => progress == null ? child : _colored(),
          errorBuilder: (_, _, _) => _colored()) : _colored())));
  }
}

/// 작성: 기존 개발팀
/// 클래스: ArchiveBookSpine
/// 목적: 책장에 꽂힌 책등 하나. 제목을 세로로(최대 9글자) 쓰고 누르면 책을
///       연다.
class ArchiveBookSpine extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: ArchiveBookSpine
  /// 목적: 책등 위젯을 만든다.
  /// 인자: title — 책 제목
  ///       color — 책등 색
  ///       width — 너비
  ///       height — 높이
  ///       onTap — 누르면 할 일
  const ArchiveBookSpine({super.key, required this.title, required this.color,
    required this.width, required this.height, required this.onTap});
  final String title;
  final Color color;
  final double width, height;
  final VoidCallback onTap;

  /// 작성: 기존 개발팀
  /// 함수: build
  /// 목적: 색이 어두우면 밝은 글자, 밝으면 어두운 글자로 책등을 그린다.
  @override Widget build(BuildContext context) {
    final ink = color.computeLuminance() < .24 ? const Color(0xFFFFFCF0) : const Color(0xFF413B30);
    final text = title.characters.where((c) => c.trim().isNotEmpty).take(9).join('\n');
    return Semantics(label: '$title, 책 기록 열기', button: true, child: Tooltip(message: title,
      child: Material(color: color, elevation: 2, shadowColor: const Color(0x40000000),
        borderRadius: BorderRadius.circular(2), clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: SizedBox(width: width, height: height,
          child: DecoratedBox(decoration: BoxDecoration(
            border: Border.all(color: const Color(0x77706451), width: .8),
            gradient: LinearGradient(colors: [Colors.black.withAlpha(33), Colors.transparent,
              Colors.white.withAlpha(31)], stops: const [0, .14, 1])),
            child: Padding(padding: const EdgeInsets.fromLTRB(3, 7, 3, 5),
              child: Column(children: [
                Container(height: 1, color: ink.withAlpha(59)), const SizedBox(height: 4),
                Expanded(child: Text(text, textAlign: TextAlign.center, maxLines: 9,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, height: 1.02, color: ink, fontWeight: FontWeight.w500))),
                const SizedBox(height: 3), Container(width: width * .35, height: 2, color: ink.withAlpha(51)),
              ])),
          ))))));
  }
}
