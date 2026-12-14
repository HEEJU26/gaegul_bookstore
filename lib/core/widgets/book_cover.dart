import 'package:flutter/material.dart';
import '../design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-15 02:40 · 박건준
/// 클래스: BookCover
/// 목적: 책 표지. 표지 주소가 없거나 네트워크가 끊겨도 제목이 적힌 책 모양을
///       대신 보여 준다.
class BookCover extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 02:40 · 박건준
  /// 함수: BookCover
  /// 목적: 표지 위젯을 만든다.
  /// 인자: title — 책 제목(대체 그림과 화면 읽기 문구에 쓴다)
  ///       url — 표지 주소. 비어 있으면 대체 그림
  ///       width — 표지 너비(논리 픽셀). 높이는 너비의 `aspect`배
  ///       shadow — 표지 그림자. 없으면 기본 그림자(2·4·6·20%, `AppShapes.coverShadow`)
  ///       radius — 모서리 반경. 기본 3(피그마 표지)
  ///       aspect — 높이 ÷ 너비. 기본 1.49(피그마 표지 73×109·85×127, 15g)
  const BookCover({super.key, required this.title, this.url = '', this.width = 76, this.shadow,
    this.radius = 3, this.aspect = 1.49});
  final String title, url;
  final double width, radius, aspect;
  final List<BoxShadow>? shadow;

  /// 작성: 기존 개발팀
  /// 함수: _paper
  /// 목적: 표지가 없을 때 그리는 책 모양(책등 줄·아이콘·제목).
  /// 반환: 대체 표지 위젯
  Widget _paper() => Container(
    decoration: BoxDecoration(color: const Color(0xFFE5E9D7),
      border: Border(left: BorderSide(color: const Color(0xFF9DAA81), width: width * .08))),
    padding: EdgeInsets.all(width * .10),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.menu_book_outlined, size: width * .28, color: const Color(0xFF748459)),
      const SizedBox(height: 7),
      Flexible(child: Text(title, maxLines: 4, overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center, style: TextStyle(fontSize: width < 60 ? 9 : 11, color: const Color(0xFF596146)))),
    ]),
  );

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 02:40 · 박건준
  /// 함수: build
  /// 목적: 표지를 그린다. `http` 주소는 `https`로 바꿔 쓰고, 주소가 올바르지
  ///       않거나 읽는 중·실패하면 대체 표지를 보여 준다. 그림자는 `shadow`.
  @override
  Widget build(BuildContext context) {
    final safe = url.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(safe);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Semantics(label: '$title 책 표지', image: true, child: Container(
      width: width, height: width * aspect,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow ?? AppShapes.coverShadow),
      child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: valid
        ? Image.network(safe, width: width, height: width * aspect, fit: BoxFit.cover,
            excludeFromSemantics: true,
            loadingBuilder: (_, child, progress) => progress == null ? child : _paper(),
            errorBuilder: (_, _, _) => _paper())
        : _paper()),
    ));
  }
}
