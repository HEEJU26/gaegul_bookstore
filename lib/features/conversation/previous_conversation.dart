import 'package:flutter/material.dart';
import '../../core/design/app_colors.dart';
import '../home/story_start_sheet.dart';

/// 작성: 2026-12-15 01:45 · 박건준
/// 변수: _line
/// 목적: 날짜 구분선 색(`#CABFAF`).
const _line = Color(0xFFCABFAF);

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: ConversationDateDivider
/// 목적: 대화 날짜 구분선(피그마 08: "오늘 · 10월 28일의 이야기").
class ConversationDateDivider extends StatelessWidget {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: ConversationDateDivider
  /// 목적: 구분선을 만든다.
  /// 인자: label — 가운데 문구
  const ConversationDateDivider({super.key, required this.label});
  final String label;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-15 01:45 · 박건준
  /// 함수: build
  /// 목적: 양쪽 선(`#CABFAF`, 피그마 배치값 표 "이야기 3", 15g)과 가운데
  ///       문구를 그린다.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(7, 12, 0, 12),
    child: Row(children: [
      const Expanded(child: Divider(color: _line)),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFFAAA08F)))),
      const Expanded(child: Divider(color: _line)),
    ]),
  );
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: PreviousConversation
/// 목적: "어제 이야기 이어서"로 연 대화 위쪽의 이전 대화(피그마 08). 기본은
///       접혀 있고 "이전 대화 이어보기"를 누르면 이전 세션 메시지를 날짜
///       구분선과 함께 편다. 아래에는 오늘 구분선을 둔다. 이전 대화는 읽기
///       전용이며 서버 맥락에는 쓰지 않는다(화면 표시만).
/// 근거: 결정(2026-12-01, 대표) — "대화 화면 날짜 구분(피그마 08)"
class PreviousConversation extends StatefulWidget {
  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: PreviousConversation
  /// 목적: 이전 대화 영역을 만든다.
  /// 인자: previousDate — 이전 대화 날짜(YYYY-MM-DD)
  ///       todayDate — 이번 대화 날짜(YYYY-MM-DD)
  ///       load — 이전 대화 메시지를 읽는 함수(순서대로)
  const PreviousConversation({super.key, required this.previousDate, required this.todayDate, required this.load});
  final String previousDate, todayDate;
  final Future<List<Map<String, dynamic>>> Function() load;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: createState
  /// 목적: 펼침·읽기 상태를 가진 `_PreviousConversationState`를 만든다.
  @override
  State<PreviousConversation> createState() => _PreviousConversationState();
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 클래스: _PreviousConversationState
/// 목적: 펼침 여부와 이전 메시지 읽기를 관리한다.
class _PreviousConversationState extends State<PreviousConversation> {
  /// 이전 메시지 읽기 작업. 펴기 전이면 null
  Future<List<Map<String, dynamic>>>? _messages;

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 함수: _dayLabel
  /// 목적: 구분선 문구("11월 28일의 이야기")를 만든다.
  /// 인자: date — 날짜
  ///       today — 오늘이면 앞에 "오늘 · "을 붙인다
  String _dayLabel(String date, {bool today = false}) {
    final day = storyDayLabel(date);
    final text = day.isEmpty ? '이야기' : '$day의 이야기';
    return today ? '오늘 · $text' : text;
  }

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-15 01:00 · 박건준
  /// 함수: build
  /// 목적: 접혔으면 "이전 대화 이어보기" 버튼, 폈으면 이전 날짜 구분선과
  ///       메시지를 그리고, 끝에 오늘 구분선을 둔다.
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (_messages == null)
      Center(child: OutlinedButton.icon(key: const ValueKey('previous-conversation-open'),
          onPressed: () => setState(() { _messages = widget.load(); }),
          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF766B5A),
              side: const BorderSide(color: AppColors.lineGreen), shape: const StadiumBorder()),
          icon: const Icon(Icons.keyboard_arrow_up, size: 16),
          label: const Text('이전 대화 이어보기', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400))))
    else
      FutureBuilder<List<Map<String, dynamic>>>(future: _messages, builder: (context, snap) {
        if (snap.hasError) {
          return TextButton(onPressed: () => setState(() { _messages = widget.load(); }),
              child: const Text('이전 대화를 불러오지 못했어요. 다시 불러오기'));
        }
        if (!snap.hasData) {
          return const Padding(padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator(color: AppColors.primary)));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ConversationDateDivider(label: _dayLabel(widget.previousDate)),
          for (final m in snap.data!) ..._bubbles(m),
        ]);
      }),
    ConversationDateDivider(label: _dayLabel(widget.todayDate, today: true)),
  ]);

  /// 작성: 2026-12-01 14:30 · 박건준
  /// 수정: 2026-12-09 11:44 · 박건준
  /// 함수: _bubbles
  /// 목적: 이전 메시지 하나를 흐린 말풍선으로 그린다(`previousBubbles`).
  /// 인자: m — 메시지 필드
  List<Widget> _bubbles(Map<String, dynamic> m) => previousBubbles(m);
}

/// 작성: 2026-12-01 14:30 · 박건준
/// 수정: 2026-12-09 11:44 · 박건준
/// 함수: previousBubbles
/// 목적: 지난 메시지 하나를 흐린 말풍선으로 그린다(개굴이 인사·말은 왼쪽,
///       사용자 말은 오른쪽). 위기 안내 같은 다른 종류는 그리지 않는다. 이어
///       온 이전 대화와 "이전 대화 처음부터 보기"가 같이 쓴다.
/// 인자: m — 메시지 필드
List<Widget> previousBubbles(Map<String, dynamic> m) {
  final user = m['role'] == 'user';
  if (!user && m['role'] != 'assistant') return const [];
  final text = [if (!user && m['greeting'] is String) m['greeting'] as String, if (m['content'] is String) m['content'] as String]
      .where((t) => t.trim().isNotEmpty).join('\n');
  if (text.isEmpty) return const [];
  return [Align(alignment: user ? Alignment.centerRight : Alignment.centerLeft, child: Container(
    constraints: const BoxConstraints(maxWidth: 280),
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(color: user ? AppColors.primarySoft : AppColors.surface,
        borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.lineGreen)),
    child: Text(text, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.mutedGreen)),
  ))];
}

/// 작성: 2026-12-09 11:44 · 박건준
/// 클래스: ConversationDay
/// 목적: "이전 대화 처음부터 보기"의 하루치 대화(날짜와 메시지).
class ConversationDay {
  /// 작성: 2026-12-09 11:44 · 박건준
  /// 함수: ConversationDay
  /// 목적: 하루치 대화를 만든다.
  /// 인자: date — 날짜(YYYY-MM-DD)
  ///       messages — 그날 메시지(순서대로)
  const ConversationDay(this.date, this.messages);
  final String date;
  final List<Map<String, dynamic>> messages;
}

/// 작성: 2026-12-09 11:44 · 박건준
/// 수정: 2026-12-14 20:20 · 박건준
/// 함수: showConversationHistory
/// 목적: 이 책으로 나눈 대화를 처음부터 아래 창으로 보여 준다(날짜 구분선과
///       흐린 말풍선). 대화 화면 "이전 대화 처음부터 보기"에서 부른다.
///       이어 온 대화(`carryOver`)가 없어도 이 책의 지난 대화를 모두 본다.
/// 인자: context — 창을 띄울 위치
///       load — 날짜 순 하루치 대화 목록을 읽는 함수
/// 근거: 기획 — 피그마 수정안 D9 "이전 대화 처음부터 보기"(예전 ⋮ 메뉴의
///       "이전 대화 보기")
Future<void> showConversationHistory(BuildContext context, {required Future<List<ConversationDay>> Function() load}) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
        backgroundColor: AppColors.background, builder: (sheet) => SafeArea(child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .7,
          child: FutureBuilder<List<ConversationDay>>(future: load(), builder: (context, snap) {
            if (snap.hasError) {
              return const Center(child: Text('이전 대화를 불러오지 못했어요. 잠시 뒤 다시 열어 주세요.',
                  style: TextStyle(fontSize: 13, color: AppColors.mutedGreen)));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator(color: AppColors.primary));
            }
            final days = snap.data!.where((d) => d.messages.isNotEmpty).toList();
            return ListView(key: const ValueKey('conversation-history-list'),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
              const Text('이전 대화', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.black)),
              for (final day in days) ...[
                ConversationDateDivider(label: storyDayLabel(day.date).isEmpty ? '이야기'
                    : '${storyDayLabel(day.date)}의 이야기'),
                for (final m in day.messages) ...previousBubbles(m),
              ],
            ]);
          }),
        )));
