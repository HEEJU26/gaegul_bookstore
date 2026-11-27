import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/widgets/book_cover.dart';

String conversationLastTalkLabel(DateTime? lastTalkAt, {DateTime? now}) {
  if (lastTalkAt == null) return '';
  final today = (now ?? DateTime.now()).toLocal();
  final last = lastTalkAt.toLocal();
  // Compare calendar dates, not elapsed 24-hour blocks or DST offsets.
  final days = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(last.year, last.month, last.day)).inDays;
  if (days < 0) return '';
  if (days == 0) return '오늘 이야기함';
  if (days == 1) return '어제 이야기함';
  if (days < 7) return '$days일 전 이야기함';
  final year = last.year == today.year ? '' : '${last.year}년 ';
  return '$year${last.month}월 ${last.day}일 이야기함';
}

/// A separate visual step before creating the chat widget. The caller owns
/// navigation and data; this view cannot send a message or create a review.
class ConversationEntry extends StatelessWidget {
  const ConversationEntry({super.key, required this.bookTitle, required this.onEnter,
    this.coverUrl = '', this.readingStatus = '', this.lastTalkAt, this.blocked = false});
  final String bookTitle, coverUrl, readingStatus;
  final DateTime? lastTalkAt;
  final bool blocked;
  final VoidCallback onEnter;

  @override Widget build(BuildContext context) {
    final reading = readingStatus == 'completed' ? '다 읽음'
        : readingStatus == 'reading' ? '읽는 중' : '함께 이야기할 책';
    final last = conversationLastTalkLabel(lastTalkAt);
    final status = [reading, if (last.isNotEmpty) last].join(' · ');
    return LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      key: const ValueKey('conversation-entry-scroll'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      child: ConstrainedBox(constraints: BoxConstraints(
        minHeight: math.max(0.0, bounds.maxHeight - 48)),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(key: const ValueKey('conversation-entry-book'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white,
                border: Border.all(color: const Color(0xFFECE8E0)),
                borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                BookCover(title: bookTitle, url: coverUrl, width: 48),
                const SizedBox(width: 14),
                Expanded(child: Column(mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(bookTitle, maxLines: 3, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, height: 1.4,
                        fontWeight: FontWeight.w700, color: Color(0xFF30352A))),
                    const SizedBox(height: 6),
                    Text('🌱 $status', style: const TextStyle(fontSize: 12, height: 1.5,
                      color: Color(0xFF879575))),
                  ])),
              ])),
            const SizedBox(height: 13),
            ConstrainedBox(constraints: const BoxConstraints(minHeight: 48),
              child: FilledButton(key: const ValueKey('conversation-enter-chat'),
                onPressed: blocked ? null : onEnter,
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF667D4C),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                child: Text(blocked ? '대화를 준비하고 있어…' : '🐸 개굴이랑 이야기하러 가기',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w700)))),
          ]))),
      ),
    ));
  }
}
