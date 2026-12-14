import 'package:flutter/material.dart';
import 'gaegul_tone.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_text.dart';
import '../../core/design/app_shapes.dart';
import '../../core/widgets/app_back_button.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:40 · 박건준
/// 함수: showTonePicker
/// 목적: 개굴이 바꾸기 아래 창(피그마 이야기 10)을 띄운다. 고른 성격을 기기에
///       저장하고 돌려준다. 대화 위 띠의 "바꾸기 ›"에서 부른다(처음 고르기는
///       전체 화면 `TonePickerPage`).
/// 인자: context — 창을 띄울 위치
///       current — 지금 성격. 없으면 기본 개굴이를 골라 둔다
/// 반환: 고른 성격. 고르지 않고 닫으면 null
Future<GaegulTone?> showTonePicker(BuildContext context, {GaegulTone? current}) {
  return showModalBottomSheet<GaegulTone>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    // → 로직 이동: _TonePickerSheet()
    builder: (_) => _TonePickerSheet(initial: current ?? GaegulTone.basic),
  );
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-09 11:40 · 박건준
/// 클래스: _TonePickerSheet
/// 목적: 개굴이 바꾸기 창. "오늘은 어떤 개굴이랑 이야기할래요?", 성격 칸
///       2열 격자, "○ 개굴이와 이야기하기" 버튼.
class _TonePickerSheet extends StatefulWidget {
  /// 처음에 골라 둘 성격
  final GaegulTone initial;

  /// 작성: 기존 개발팀
  /// 함수: _TonePickerSheet
  /// 목적: 고르기 창을 만든다.
  /// 인자: initial — 처음에 골라 둘 성격
  const _TonePickerSheet({required this.initial});

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 고른 성격을 가진 `_TonePickerSheetState`를 만든다.
  @override
  State<_TonePickerSheet> createState() => _TonePickerSheetState();
}

/// 작성: 기존 개발팀
/// 클래스: _TonePickerSheetState
/// 목적: 지금 고른 성격을 관리한다.
class _TonePickerSheetState extends State<_TonePickerSheet> {
  /// 지금 고른 성격
  late GaegulTone _sel = widget.initial;

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 00:05 · 박건준
  /// 함수: build
  /// 목적: 손잡이, 제목·안내, 성격 칸 격자(2열), 시작 버튼을 그린다.
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(context).padding.bottom),
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 창 위 손잡이
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.line, borderRadius: AppShapes.radiusPill),
            ),
          ),
          const SizedBox(height: 18),
          const Text('오늘은 어떤 개굴이랑 이야기할래요?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 4),
          const Text('이야기하며 언제든 다시 바꿀 수 있어요',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: AppColors.grayLight)),
          const SizedBox(height: 16),
          // 성격 칸 격자(2열)
          LayoutBuilder(builder: (context, bounds) {
            final width = (bounds.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final t in GaegulTone.all) SizedBox(width: width, child: _tile(t)),
            ]);
          }),
          const SizedBox(height: 18),
          // 고른 성격으로 시작하는 버튼
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('tone-sheet-start'),
              style: AppShapes.softButton(),
              onPressed: () async {
                // → 로직 이동: GaegulTone.save()
                await GaegulTone.save(_sel);
                // → 로직 이동: showTonePicker()(고른 성격을 돌려주며 닫기)
                if (context.mounted) Navigator.pop(context, _sel);
              },
              child: Text('${_sel.withWa} 이야기하기'),
            ),
          ),
        ],
      )),
    );
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-15 00:05 · 박건준
  /// 함수: _tile
  /// 목적: 성격 칸 하나(왼쪽 이름·소개, 오른쪽 캐릭터 그림)를 그린다. 고른
  ///       칸은 2장 선택 값(#46AF52 7%, 주색 1px)이다.
  /// 인자: t — 성격
  Widget _tile(GaegulTone t) {
    final on = t.id == _sel.id;
    return Semantics(selected: on, button: true, label: t.name, child: GestureDetector(
      key: ValueKey('tone-sheet-${t.id}'),
      onTap: () => setState(() => _sel = t),
      child: Container(
        height: 92,
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
        decoration: BoxDecoration(
          color: on ? AppColors.selectedFill : AppColors.surface,
          borderRadius: AppShapes.radiusMedium,
          border: Border.all(color: on ? AppColors.primary : AppColors.buttonBorder),
        ),
        child: ExcludeSemantics(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.black)),
            const SizedBox(height: 5),
            Expanded(child: Text(t.desc, overflow: TextOverflow.fade,
                style: const TextStyle(fontSize: 10, height: 1.35, fontWeight: FontWeight.w500,
                  color: AppColors.grayLight))),
          ])),
          Align(alignment: Alignment.bottomRight, child: Image.asset(t.image, width: 40, height: 44,
              fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
        ])),
      ),
    ));
  }
}

/// 작성: 2026-12-09 11:42 · 박건준
/// 함수: pickToneIfFirst
/// 목적: 성격을 고른 적이 없으면(처음 대화) 개굴이 고르기 전체 화면을 띄운다.
/// 인자: context — 화면을 띄울 위치
/// 반환: 이미 골랐거나 이번에 골랐으면 true. 고르지 않고 닫으면 false
/// 근거: 기획 — 피그마 수정안 D5 "처음 대화 때 한 번만"
Future<bool> pickToneIfFirst(BuildContext context) async {
  // → 로직 이동: GaegulTone.hasChosen()
  if (await GaegulTone.hasChosen()) return true;
  if (!context.mounted) return false;
  // → 로직 이동: TonePickerPage()
  final picked = await Navigator.push<GaegulTone>(context,
      MaterialPageRoute(builder: (_) => const TonePickerPage()));
  return picked != null;
}

/// 작성: 2026-12-09 11:40 · 박건준
/// 클래스: TonePickerPage
/// 목적: 처음 대화 때 한 번 보는 개굴이 고르기 전체 화면(피그마 이야기 6).
///       "오늘은 어떤 개굴이와 / 이야기 나눌까요?", 세 카드(그림·이름·소개),
///       [선택 완료]. 고른 성격을 기기에 저장하고 돌려준다(뒤로 가면 null).
/// 근거: 기획 — 피그마 수정안 D5
class TonePickerPage extends StatefulWidget {
  /// 작성: 2026-12-09 11:40 · 박건준
  /// 함수: TonePickerPage
  /// 목적: 고르기 화면을 만든다.
  const TonePickerPage({super.key});

  /// 작성: 2026-12-09 11:40 · 박건준
  /// 함수: createState
  /// 목적: 고른 성격을 가진 `_TonePickerPageState`를 만든다.
  @override
  State<TonePickerPage> createState() => _TonePickerPageState();
}

/// 작성: 2026-12-09 11:40 · 박건준
/// 클래스: _TonePickerPageState
/// 목적: 지금 고른 성격을 관리한다. 처음에는 기본 개굴이를 골라 둔다.
class _TonePickerPageState extends State<TonePickerPage> {
  /// 지금 고른 성격
  GaegulTone _sel = GaegulTone.basic;

  /// 작성: 2026-12-09 11:40 · 박건준
  /// 함수: _done
  /// 목적: 고른 성격을 저장하고 돌려주며 닫는다.
  Future<void> _done() async {
    // → 로직 이동: GaegulTone.save()
    await GaegulTone.save(_sel);
    if (mounted) Navigator.pop(context, _sel);
  }

  /// 작성: 2026-12-09 11:40 · 박건준
  /// 수정: 2026-12-15 00:05 · 박건준
  /// 함수: build
  /// 목적: 앱 바("이야기"), 제목·안내, 세 카드, [선택 완료]를 그린다. 바깥
  ///       스크롤 하나로 두고 버튼은 아래에 붙인다.
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
        elevation: 0, scrolledUnderElevation: 0, centerTitle: true, foregroundColor: AppColors.black,
        leading: appBackButton(context),
        title: const Text('이야기', style: AppText.appBarTitle)),
    body: SafeArea(top: false, child: CustomScrollView(slivers: [
      SliverFillRemaining(hasScrollBody: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('오늘은 어떤 개굴이와\n이야기 나눌까요?',
              style: TextStyle(fontSize: 25, height: 1.4, fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 12),
          const Text('원하는 개굴이를 선택해 주세요\n이야기하며 언제든 다시 바꿀 수 있어요',
              style: TextStyle(fontSize: 12, height: 1.5, fontWeight: FontWeight.w500, color: AppColors.grayDeep)),
          const Spacer(),
          const SizedBox(height: 28),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final t in GaegulTone.all) ...[
              if (t != GaegulTone.all.first) const SizedBox(width: 8),
              Expanded(child: _card(t)),
            ],
          ]),
          const Spacer(),
          const SizedBox(height: 28),
          SizedBox(width: double.infinity, child: FilledButton(
            key: const ValueKey('tone-page-done'), style: AppShapes.softButton(), onPressed: _done,
            child: const Text('선택 완료'))),
        ]),
      )),
    ])),
  );

  /// 작성: 2026-12-09 11:40 · 박건준
  /// 수정: 2026-12-15 00:05 · 박건준
  /// 함수: _card
  /// 목적: 성격 카드 하나(위 캐릭터 그림, 아래 이름·소개)를 그린다. 고른
  ///       카드는 2장 선택 값이다.
  /// 인자: t — 성격
  Widget _card(GaegulTone t) {
    final on = t.id == _sel.id;
    return Semantics(selected: on, button: true, label: t.name, child: GestureDetector(
      key: ValueKey('tone-page-${t.id}'),
      onTap: () => setState(() => _sel = t),
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 14, 9, 14),
        decoration: BoxDecoration(
          color: on ? AppColors.selectedFill : AppColors.surface,
          borderRadius: AppShapes.radiusMedium,
          border: Border.all(color: on ? AppColors.primary : AppColors.chipBorder),
          boxShadow: AppShapes.softShadow,
        ),
        child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Image.asset(t.image, height: 74, fit: BoxFit.contain,
              filterQuality: FilterQuality.medium)),
          const SizedBox(height: 18),
          Text(t.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 6),
          Text(t.desc, style: const TextStyle(fontSize: 8, height: 1.4, fontWeight: FontWeight.w500,
            color: AppColors.grayLight)),
        ])),
      ),
    ));
  }
}
