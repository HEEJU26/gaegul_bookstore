import 'package:flutter/material.dart';

/// 표지가 없거나 네트워크가 끊겨도 제목이 적힌 책 모양을 표시합니다.
class BookCover extends StatelessWidget {
  const BookCover({super.key, required this.title, this.url = '', this.width = 76});
  final String title, url;
  final double width;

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

  @override
  Widget build(BuildContext context) {
    final safe = url.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(safe);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Semantics(label: '$title 책 표지', image: true, child: Container(
      width: width, height: width * 1.43,
      decoration: const BoxDecoration(boxShadow: [
        BoxShadow(color: Color(0x22000000), blurRadius: 5, offset: Offset(2, 4)),
      ]),
      child: ClipRRect(borderRadius: BorderRadius.circular(2), child: valid
        ? Image.network(safe, width: width, height: width * 1.43, fit: BoxFit.cover,
            excludeFromSemantics: true,
            loadingBuilder: (_, child, progress) => progress == null ? child : _paper(),
            errorBuilder: (_, __, ___) => _paper())
        : _paper()),
    ));
  }
}
