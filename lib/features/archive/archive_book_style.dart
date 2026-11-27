import 'package:flutter/material.dart';

const archiveBookColors = <Color>[
  Color(0xFFCCDCE2), Color(0xFFECE5CC), Color(0xFF4D4C85), Color(0xFF7B868A),
  Color(0xFF98B68B), Color(0xFFECDACD), Color(0xFF4E6178), Color(0xFFD8E3C7),
  Color(0xFFC8B4A5), Color(0xFFE5D29A),
];

/// ShelfRepository creates a random reviewId once, inside book registration.
/// Deriving its palette choice keeps the random color stable across launches,
/// devices and transaction retries without adding a field to strict books rules.
int archiveBookColorIndex({required String bookId, String reviewId = ''}) {
  final seed = reviewId.trim().isNotEmpty ? reviewId : bookId;
  var hash = 5381;
  for (final code in seed.codeUnits) {
    hash = (hash * 33 + code) & 0x7fffffff;
  }
  return hash % archiveBookColors.length;
}
Color archiveBookColor({required String bookId, String reviewId = ''}) =>
  archiveBookColors[archiveBookColorIndex(bookId: bookId, reviewId: reviewId)];

class ArchiveBookCover extends StatelessWidget {
  const ArchiveBookCover({super.key, required this.title, required this.color,
    this.url = '', this.width = 60});
  final String title, url;
  final Color color;
  final double width;

  Widget _colored() => DecoratedBox(decoration: BoxDecoration(color: color,
    border: Border(left: BorderSide(color: Colors.black.withAlpha(31), width: width * .09))),
    child: const SizedBox.expand());
  @override Widget build(BuildContext context) {
    final safeUrl = url.trim().replaceFirst('http://', 'https://');
    final uri = Uri.tryParse(safeUrl);
    final valid = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Semantics(label: '$title 책 표지', image: true, child: Container(width: width, height: width * 1.43,
      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x23000000), blurRadius: 5, offset: Offset(2, 3))]),
      child: ClipRRect(borderRadius: BorderRadius.circular(3), child: valid
        ? Image.network(safeUrl, fit: BoxFit.cover, excludeFromSemantics: true,
          loadingBuilder: (_, child, progress) => progress == null ? child : _colored(),
          errorBuilder: (_, _, _) => _colored()) : _colored())));
  }
}

class ArchiveBookSpine extends StatelessWidget {
  const ArchiveBookSpine({super.key, required this.title, required this.color,
    required this.width, required this.height, required this.onTap});
  final String title;
  final Color color;
  final double width, height;
  final VoidCallback onTap;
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
