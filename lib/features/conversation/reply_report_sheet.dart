import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 2026-12-09 19:28 · 박건준
/// 변수: replyReportReasons
/// 목적: 신고 사유(서버 `REPORT_REASONS`와 같은 값)와 화면 이름.
/// 근거: 기획 — 13단계 지시 "부적절하거나 불쾌함 / 사실과 다름 / 위험한 내용
///       / 기타"
const replyReportReasons = <(String, String)>[
  ('inappropriate', '부적절하거나 불쾌함'),
  ('incorrect', '사실과 다름'),
  ('dangerous', '위험한 내용'),
  ('other', '기타'),
];

/// 작성: 2026-12-09 19:28 · 박건준
/// 수정: 2026-12-14 20:25 · 박건준
/// 변수: replyReportThanks
/// 목적: 신고를 마친 뒤 보이는 안내.
const replyReportThanks = '알려 주셔서 고마워요. 더 조심할게요.';

/// 작성: 2026-12-09 19:28 · 박건준
/// 클래스: ReplyReportSubmit
/// 목적: 신고를 보내는 함수(사유 값, 메모). 실패하면 예외를 던진다.
typedef ReplyReportSubmit = Future<void> Function(String reason, String note);

/// 작성: 2026-12-09 19:28 · 박건준
/// 수정: 2026-12-14 20:20 · 박건준
/// 함수: showReplyActions
/// 목적: 개굴이 말풍선을 길게 누르면 [신고하기] [복사하기] 메뉴를 띄운다.
///       복사하기는 답 전체를 복사하고, 신고하기는 신고 시트를 연다. 신고를
///       마치면 고맙다는 안내를 띄운다.
/// 인자: context — 화면 위치
///       text — 개굴이 답 전체
///       submit — 신고 보내기. null이면 신고하기 줄을 숨긴다
Future<void> showReplyActions(BuildContext context, {required String text, ReplyReportSubmit? submit}) async {
  final messenger = ScaffoldMessenger.of(context);
  final action = await showModalBottomSheet<String>(context: context, backgroundColor: AppColors.background,
    showDragHandle: true,
    builder: (sheet) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (submit != null) ListTile(key: const ValueKey('reply-action-report'),
        leading: const Icon(Icons.flag_outlined, color: AppColors.ink), title: const Text('신고하기'),
        onTap: () => Navigator.pop(sheet, 'report')),
      ListTile(key: const ValueKey('reply-action-copy'),
        leading: const Icon(Icons.copy_outlined, color: AppColors.ink), title: const Text('복사하기'),
        onTap: () => Navigator.pop(sheet, 'copy')),
      const SizedBox(height: 8),
    ])));
  if (action == 'copy') {
    // → 외부 API: 기기 클립보드
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(const SnackBar(content: Text('개굴이 말을 복사했어요.')));
  } else if (action == 'report' && submit != null && context.mounted) {
    final done = await showModalBottomSheet<bool>(context: context, isScrollControlled: true,
      backgroundColor: AppColors.background, showDragHandle: true,
      builder: (_) => ReplyReportSheet(submit: submit));
    if (done == true) messenger.showSnackBar(const SnackBar(content: Text(replyReportThanks)));
  }
}

/// 작성: 2026-12-09 19:28 · 박건준
/// 클래스: ReplyReportSheet
/// 목적: 신고 시트. 사유 하나를 고르고 메모(선택, 200자)를 적어 보낸다.
///       보내는 중에는 버튼을 막고, 실패하면 시트 안에 안내를 보인다.
///       성공하면 true로 닫힌다.
class ReplyReportSheet extends StatefulWidget {
  /// 작성: 2026-12-09 19:28 · 박건준
  /// 함수: ReplyReportSheet
  /// 목적: 신고 시트를 만든다.
  /// 인자: submit — 신고 보내기
  const ReplyReportSheet({super.key, required this.submit});
  final ReplyReportSubmit submit;

  /// 작성: 2026-12-09 19:28 · 박건준
  /// 함수: createState
  /// 목적: `_ReplyReportSheetState`를 만든다.
  @override
  State<ReplyReportSheet> createState() => _ReplyReportSheetState();
}

/// 작성: 2026-12-09 19:28 · 박건준
/// 클래스: _ReplyReportSheetState
/// 목적: 고른 사유, 메모, 보내는 중·실패 상태를 둔다.
class _ReplyReportSheetState extends State<ReplyReportSheet> {
  /// 고른 사유 값. 아직 안 골랐으면 null
  String? _reason;

  /// 메모 입력
  final _note = TextEditingController();

  /// 보내는 중이면 true
  bool _busy = false;

  /// 실패 안내. 없으면 null
  String? _error;

  /// 작성: 2026-12-09 19:28 · 박건준
  /// 함수: dispose
  /// 목적: 메모 입력을 정리한다.
  @override
  void dispose() { _note.dispose(); super.dispose(); }

  /// 작성: 2026-12-09 19:28 · 박건준
  /// 수정: 2026-12-14 20:20 · 박건준
  /// 함수: _send
  /// 목적: 신고를 보낸다. 성공하면 시트를 true로 닫는다.
  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      // → 로직 이동: ReadingApi.reportReply()
      await widget.submit(reason, _note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { _busy = false; _error = '신고를 보내지 못했어요. 연결을 확인하고 다시 해 주세요.'; });
    }
  }

  /// 작성: 2026-12-09 19:28 · 박건준
  /// 수정: 2026-12-14 20:25 · 박건준
  /// 함수: build
  /// 목적: 제목, 사유 네 줄, 메모 칸, 보내기 버튼을 그린다. 키보드가 올라오면
  ///       그만큼 위로 올린다.
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('개굴이 말 신고하기', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
      const SizedBox(height: 6),
      const Text('어떤 점이 문제였는지 골라 주세요. 이 답과 고른 이유만 보내고, 직접 쓴 말은 보내지 않아요.',
        style: TextStyle(fontSize: 12, height: 1.5, color: AppColors.muted)),
      const SizedBox(height: 8),
      RadioGroup<String>(groupValue: _reason, onChanged: (v) { if (!_busy) setState(() => _reason = v); },
        child: Column(children: [
          for (final (value, label) in replyReportReasons)
            RadioListTile<String>(key: ValueKey('report-reason-$value'), value: value,
              contentPadding: EdgeInsets.zero, dense: true, activeColor: AppColors.primary,
              title: Text(label, style: const TextStyle(fontSize: 14, color: AppColors.ink))),
        ])),
      TextField(key: const ValueKey('report-note'), controller: _note, enabled: !_busy, maxLength: 200,
        maxLines: 3, minLines: 2,
        decoration: InputDecoration(hintText: '더 적고 싶은 내용이 있으면 적어 주세요(선택)', filled: true,
          fillColor: Colors.white, hintStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
          border: OutlineInputBorder(borderRadius: AppShapes.r10, borderSide: const BorderSide(color: AppColors.line)))),
      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8),
        child: Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.danger))),
      FilledButton(key: const ValueKey('report-submit'), onPressed: _reason == null || _busy ? null : _send,
        style: FilledButton.styleFrom(backgroundColor: AppColors.primary, minimumSize: const Size.fromHeight(48)),
        child: Text(_busy ? '보내는 중…' : '신고하기')),
    ])));
}
