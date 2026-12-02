import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/widgets/book_cover.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 함수: conversationLastTalkLabel
/// 목적: 마지막으로 이야기한 날을 "오늘·어제·N일 전·M월 D일 이야기함"으로
///       바꾼다.
/// 인자: lastTalkAt — 마지막 대화 시각. 없으면 빈 문자열
///       now — 기준 시각. 테스트에서만 넘긴다
/// 반환: 날짜 문구. 미래 시각이면 빈 문자열
String conversationLastTalkLabel(DateTime? lastTalkAt, {DateTime? now}) {
  if (lastTalkAt == null) return '';
  final today = (now ?? DateTime.now()).toLocal();
  final last = lastTalkAt.toLocal();
  // 24시간 단위나 서머타임 차이가 아니라 달력 날짜로 비교한다
  final days = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(last.year, last.month, last.day)).inDays;
  if (days < 0) return '';
  if (days == 0) return '오늘 이야기함';
  if (days == 1) return '어제 이야기함';
  if (days < 7) return '$days일 전 이야기함';
  final year = last.year == today.year ? '' : '${last.year}년 ';
  return '$year${last.month}월 ${last.day}일 이야기함';
}

/// 작성: 기존 개발팀
/// 클래스: ConversationEntry
/// 목적: 대화 화면을 만들기 전 따로 보여 주는 책 이야기 입구. 책 표지·제목,
///       읽음 상태와 마지막 대화 날, "개굴이랑 이야기하러 가기" 버튼을
///       보여 준다. 화면 이동과 데이터는 부르는 쪽이 맡고, 이 화면은 메시지를
///       보내거나 이야기를 만들지 않는다.
class ConversationEntry extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 함수: ConversationEntry
  /// 목적: 입구 화면을 만든다.
  /// 인자: bookTitle — 책 제목
  ///       onEnter — 버튼을 누르면 부른다
  ///       coverUrl — 표지 주소
  ///       readingStatus — 서재 책 상태(`reading`, `completed`). 모르면 빈 문자열
  ///       lastTalkAt — 마지막 대화 시각. 없으면 null
  ///       blocked — 준비 중이면 true(버튼을 막는다)
  const ConversationEntry({super.key, required this.bookTitle, required this.onEnter,
    this.coverUrl = '', this.readingStatus = '', this.lastTalkAt, this.blocked = false});
  final String bookTitle, coverUrl, readingStatus;
  final DateTime? lastTalkAt;
  final bool blocked;
  final VoidCallback onEnter;

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 책 카드와 입장 버튼을 화면 가운데(최대 너비 480)에 그린다.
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
            // 책 카드: 표지, 제목, 읽음 상태·마지막 대화 날
            Container(key: const ValueKey('conversation-entry-book'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white,
                border: Border.all(color: const Color(0xFFECE8E0)),
                borderRadius: AppShapes.radiusCard),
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
            // 대화로 들어가는 버튼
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
