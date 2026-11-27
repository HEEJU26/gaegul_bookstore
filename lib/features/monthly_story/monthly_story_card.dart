import 'package:flutter/material.dart';
import '../archive/archive_book_style.dart';
import 'monthly_story_data.dart';
import '../story/story_details.dart';

const monthlyPaper = Color(0xFFF8F6F0);
const monthlyInk = Color(0xFF383329);
const monthlyGreen = Color(0xFF7B8F4C);
const monthlyLine = Color(0xFFE4DECE);
const monthlyFrogAsset = 'assets/images/frog_chat_01.png';
const _muted = Color(0xFF948C7E);
const _cardPaper = Color(0xFFF3F0E6);

String _calledWord(String word) {
  final last = word.runes.last;
  final consonant = last >= 0xAC00 && last <= 0xD7A3 && (last - 0xAC00) % 28 != 0;
  return '‘$word’${consonant ? '이라는' : '라는'}';
}

class MonthlyStoryBanner extends StatelessWidget {
  const MonthlyStoryBanner({super.key, required this.summary, required this.onTap});
  final MonthlyStorySummary summary;
  final VoidCallback onTap;
  @override Widget build(BuildContext context) {
    final top = summary.word(null);
    final title = summary.ready ? '${summary.month.month}월의 이야기가 도착했어'
      : '${summary.month.month}월의 이야기를 모으는 중이야';
    final subtitle = summary.ready
      ? '이야기 ${summary.storyCount}장${top == null ? '' : ' · 이달의 단어 ‘${top.word}’'}'
      : '이야기 ${summary.storyCount}/$monthlyStoryMinimum장 · 세 장이 모이면 펼쳐 볼 수 있어';
    return Material(color: const Color(0xFFF0F3E2), borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(key: const ValueKey('monthly-story-banner'), onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            const Text('📚', style: TextStyle(fontSize: 24)), const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 14, height: 1.35,
                fontWeight: FontWeight.w700, color: monthlyInk)),
              const SizedBox(height: 4),
              Text(subtitle, style: const TextStyle(fontSize: 11, height: 1.45, color: _muted)),
            ])),
            const SizedBox(width: 8), const Icon(Icons.chevron_right, size: 19, color: monthlyGreen),
          ]))));
  }
}

/// Screen and image export use the exact same card. Its height follows the
/// actual words; the outer page handles scrolling and the bottom actions.
class MonthlyStoryCard extends StatelessWidget {
  const MonthlyStoryCard({super.key, required this.summary, this.selectedWord,
    this.onSelectWord, this.onShowEvidence});
  final MonthlyStorySummary summary;
  final String? selectedWord;
  final ValueChanged<String>? onSelectWord;
  final ValueChanged<MonthlyWord>? onShowEvidence;

  @override Widget build(BuildContext context) {
    final selected = summary.word(selectedWord);
    final change = summary.changedThought;
    final selectedQuote = selected?.evidence.first;
    return Padding(padding: const EdgeInsets.only(top: 20), child: Stack(clipBehavior: Clip.none, children: [
      Container(key: const ValueKey('monthly-card-frame'), width: double.infinity,
        padding: const EdgeInsets.fromLTRB(13, 19, 13, 14),
        decoration: BoxDecoration(color: _cardPaper, borderRadius: BorderRadius.circular(25),
          boxShadow: const [BoxShadow(color: Color(0x15000000), blurRadius: 18, offset: Offset(0, 7))]),
        child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF89867A), width: .8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${summary.month.month}월의 이야기', style: const TextStyle(fontSize: 20,
              height: 1.4, fontWeight: FontWeight.w400, color: monthlyInk)),
            const SizedBox(height: 4),
            Text('책 ${summary.books.length}권 · 이야기 카드 ${summary.storyCount}장 · 대화 ${summary.answerCount}번',
              style: const TextStyle(fontSize: 11, height: 1.5, color: _muted)),
            if (summary.books.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end,
                children: [for (final entry in summary.books.take(5)) Tooltip(message: entry.bookTitle,
                  child: ArchiveBookCover(key: ValueKey('monthly-cover-${entry.group.key}'),
                    title: entry.bookTitle, url: entry.group.cover, width: 40,
                    color: archiveBookColor(bookId: entry.group.book?.id ?? entry.group.key,
                      reviewId: entry.group.colorSeed))),
                  if (summary.books.length > 5) Padding(padding: const EdgeInsets.only(bottom: 4),
                    child: Text('+${summary.books.length - 5}',
                      style: const TextStyle(fontSize: 11, color: _muted))),
                ]),
            ],
            const SizedBox(height: 15),
            const Text('▣  이달 내가 가장 많이 한 말 · 눌러 보기',
              style: TextStyle(fontSize: 11, height: 1.4, fontWeight: FontWeight.w700, color: monthlyGreen)),
            const SizedBox(height: 8),
            if (summary.words.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('아직 묶어 볼 단어가 없네.\n다음 이야기에서 네 생각을 조금 더 들려줘.',
                style: TextStyle(fontSize: 12, height: 1.6, color: _muted)))
            else Wrap(spacing: 5, runSpacing: 6, children: [
              for (final word in summary.words) _wordChip(word, word.word == selected?.word),
            ]),
            if (selected != null && selectedQuote != null) ...[
              const SizedBox(height: 8),
              Material(color: const Color(0xFFF6F4EE), borderRadius: BorderRadius.circular(9),
                child: InkWell(key: const ValueKey('monthly-word-evidence'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: onShowEvidence == null ? null : () => onShowEvidence!(selected),
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('“${monthlyWordExcerpt(selectedQuote.text, keyword: selected.word, limit: 80)}” · ${selectedQuote.entry.bookTitle}',
                        style: const TextStyle(fontSize: 12, height: 1.6, color: monthlyInk)),
                      if (onShowEvidence != null) Padding(padding: const EdgeInsets.only(top: 5),
                        child: Text('이 말이 나온 대화 ${selected.evidence.length}개 보기 ›',
                          style: const TextStyle(fontSize: 11, color: monthlyGreen,
                            decoration: TextDecoration.underline, decorationColor: monthlyGreen))),
                    ])))),
            ],
            if (change != null) ...[
              const SizedBox(height: 12),
              Container(width: double.infinity, padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFAF7DF),
                  borderRadius: BorderRadius.circular(11), border: Border.all(color: const Color(0xFFE9DBA0))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('✨ 이달 생각이 바뀐 순간 · ${change.entry.bookTitle}',
                    style: const TextStyle(fontSize: 10, height: 1.5, fontWeight: FontWeight.w600, color: monthlyGreen)),
                  const SizedBox(height: 5),
                  Text('처음엔 ‘${change.before}’ → 지금은 ‘${change.after}’',
                    style: const TextStyle(fontSize: 12, height: 1.6, color: monthlyInk)),
                ])),
            ],
            if (summary.quotes.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('이달의 내 문장', style: TextStyle(fontSize: 11, height: 1.4,
                fontWeight: FontWeight.w700, color: monthlyGreen)),
              const SizedBox(height: 7),
              for (final quote in summary.quotes) Padding(padding: const EdgeInsets.only(bottom: 7),
                child: Container(padding: const EdgeInsets.only(left: 9),
                  decoration: const BoxDecoration(border: Border(left: BorderSide(color: Color(0xFFB88988), width: 2))),
                  child: Text('“${monthlyWordExcerpt(quote.text, limit: 76)}” · ${quote.entry.bookTitle}',
                    style: const TextStyle(fontSize: 12, height: 1.6, color: monthlyInk)))),
            ],
            const SizedBox(height: 9),
            MonthlyFrogNote(text: selected == null
              ? '이번 달에 남긴 이야기 ${summary.storyCount}장을 모았어. 네 생각을 다시 펼쳐 볼까?'
              : '이번 달에는 ${_calledWord(selected.word)} 말을 ${selected.count}번 남겼어. 그 말이 나온 이야기를 다시 펼쳐 볼까?'),
          ]))),
      const Positioned(right: 29, top: -16, child: ExcludeSemantics(
        child: SizedBox(width: 34, height: 34, child: CustomPaint(painter: _MonthlySprout())))),
    ]));
  }

  Widget _wordChip(MonthlyWord word, bool selected) => Semantics(
    label: '${word.word}, ${word.count}번', button: true, selected: selected,
    child: Material(color: selected ? const Color(0xFFFBF5DF) : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: selected ? const Color(0xFFE2CB74) : monthlyLine)),
      child: InkWell(key: ValueKey('monthly-word-${word.word}'), customBorder: const StadiumBorder(),
        onTap: onSelectWord == null ? null : () => onSelectWord!(word.word),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: word.word, style: const TextStyle(fontSize: 14, color: monthlyInk)),
            TextSpan(text: ' ×${word.count}', style: const TextStyle(fontSize: 10, color: _muted)),
          ]))))));
}

class MonthlyFrogNote extends StatelessWidget {
  const MonthlyFrogNote({super.key, required this.text});
  final String text;
  @override Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
    Container(width: 28, height: 28, padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: Color(0xFFE8E8D4), shape: BoxShape.circle),
      child: Image.asset(storyFrogAssets.first, fit: BoxFit.contain, excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const Icon(Icons.spa_outlined, size: 20, color: monthlyGreen))),
    const SizedBox(width: 8),
    Expanded(child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: const Color(0xFFF0EFEA), borderRadius: BorderRadius.circular(14)),
      child: Text(text, style: const TextStyle(fontSize: 11, height: 1.6, color: monthlyInk)))),
  ]);
}

class MonthlyStoryWaitingCard extends StatelessWidget {
  const MonthlyStoryWaitingCard({super.key, required this.summary, required this.currentMonth});
  final MonthlyStorySummary summary;
  final bool currentMonth;
  @override Widget build(BuildContext context) {
    final topWord = summary.word(null)?.word;
    final empty = summary.isEmpty;
    return Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(20, 35, 20, 27),
      decoration: BoxDecoration(color: _cardPaper, borderRadius: BorderRadius.circular(25)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(empty ? '🍃' : '🌱', style: const TextStyle(fontSize: 43)),
        const SizedBox(height: 18),
        Text(empty ? (currentMonth ? '${summary.month.month}월의 이야기를 기다려' : '${summary.month.month}월엔 쉬어 갔어')
          : '${summary.month.month}월의 이야기를 모으는 중이야',
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.5, color: monthlyInk)),
        const SizedBox(height: 12),
        Text(empty ? (currentMonth ? '이번 달엔 아직 저장한 이야기 카드가 없어.\n첫 이야기를 책갈피로 남겨 볼까?'
          : '이 달엔 이야기 카드가 없어서\n${summary.month.month}월의 이야기를 만들지 않았어')
          : '이야기 카드 ${summary.storyCount}/$monthlyStoryMinimum장\n세 장이 모이면 이달의 단어를 정리해 줄게.',
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.7, color: _muted)),
        if (!empty) ...[
          const SizedBox(height: 15),
          ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(
            value: summary.storyCount / monthlyStoryMinimum, minHeight: 6,
            color: monthlyGreen, backgroundColor: const Color(0xFFE5E5D4),
            semanticsLabel: '이야기 카드 ${summary.storyCount}장, 세 장까지 모으는 중')),
          if (topWord != null) Padding(padding: const EdgeInsets.only(top: 12),
            child: Text('지금은 ${_calledWord(topWord)} 말을 모으는 중이야.', textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.6, color: monthlyGreen))),
        ],
        const SizedBox(height: 20),
        MonthlyFrogNote(text: empty
          ? '쉬어 가는 달도 괜찮아. 다시 책 펼치면 개굴이가 기다리고 있을게 🌱'
          : '한 장씩 천천히 모아 보자. 네가 남기는 말이 이달의 이야기가 될 거야 🌱'),
      ]));
  }
}

class _MonthlySprout extends CustomPainter {
  const _MonthlySprout();
  @override void paint(Canvas canvas, Size size) {
    canvas.save(); canvas.scale(size.width / 34, size.height / 34);
    final stem = Paint()..color = const Color(0xFF82935D)..style = PaintingStyle.stroke
      ..strokeWidth = 1.5..strokeCap = StrokeCap.round;
    canvas.drawPath(Path()..moveTo(17, 33)..lineTo(17, 12), stem);
    final left = Path()..moveTo(17, 17)..cubicTo(5, 18, 3, 10, 3, 5)
      ..cubicTo(11, 4, 17, 8, 17, 17)..close();
    final right = Path()..moveTo(17, 18)..cubicTo(17, 8, 23, 4, 31, 5)
      ..cubicTo(31, 13, 25, 18, 17, 18)..close();
    for (final leaf in [left, right]) {
      canvas.drawPath(leaf, Paint()..color = const Color(0xFFAABD83));
      canvas.drawPath(leaf, stem);
    }
    canvas.restore();
  }
  @override bool shouldRepaint(covariant _MonthlySprout oldDelegate) => false;
}
