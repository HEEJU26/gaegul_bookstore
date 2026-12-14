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
  /// 수정: 2026-12-15 01:43 · 박건준
  /// 함수: build
  /// 목적: 손잡이, 제목·안내, 성격 칸 격자(2열), 시작 버튼을 그린다.
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(21.5, 12, 21.5, 20 + MediaQuery.of(context).padding.bottom),
      child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 창 위 손잡이
          Center(
            child: Container(
              width: 70, height: 4,
              decoration: BoxDecoration(color: AppColors.sheetHandle, borderRadius: AppShapes.radiusPill),
            ),
          ),
          const SizedBox(height: 36),
          const Padding(padding: EdgeInsets.only(left: 4.5), child: Text('오늘은 어떤 개굴이랑 이야기할래요?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: AppColors.black))),
          const SizedBox(height: 2),
          const Padding(padding: EdgeInsets.only(left: 4.5), child: Text('이야기하며 언제든 다시 바꿀 수 있어요',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: AppColors.grayLight))),
          const SizedBox(height: 14),
          // 성격 칸 격자(2열, 칸 사이 9·줄 사이 12)
          LayoutBuilder(builder: (context, bounds) {
            final width = (bounds.maxWidth - 9) / 2;
            return Wrap(spacing: 9, runSpacing: 12, children: [
              for (final t in GaegulTone.all) SizedBox(width: width, child: _tile(t)),
            ]);
          }),
          const SizedBox(height: 30),
          // 고른 성격으로 시작하는 버튼
          Container(
            width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 5.5),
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
  /// 수정: 2026-12-15 01:43 · 박건준
  /// 함수: _tile
  /// 목적: 성격 칸 하나(왼쪽 이름·소개, 오른쪽 캐릭터 그림)를 그린다. 고른
  ///       칸은 2장 선택 값(#46AF52 7%, 주색 1px)이고 고르지 않은 칸은 흰
  ///       바탕에 `#C7C7C7` 테두리, 175×98 r14.5다(피그마 배치값 표
  ///       "이야기 10", 15g).
  /// 인자: t — 성격
  Widget _tile(GaegulTone t) {
    final on = t.id == _sel.id;
    return Semantics(selected: on, button: true, label: t.name, child: GestureDetector(
      key: ValueKey('tone-sheet-${t.id}'),
      onTap: () => setState(() => _sel = t),
      child: Container(
        height: 98,
        padding: const EdgeInsets.fromLTRB(15.5, 24, 6.5, 14.5),
        decoration: BoxDecoration(
          color: on ? AppColors.selectedFill : Colors.white,
          borderRadius: AppShapes.tileRadius,
          border: Border.all(color: on ? AppColors.primary : AppColors.tileBorder),
        ),
        child: ExcludeSemantics(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.black)),
            const SizedBox(height: 5),
            Expanded(child: Text(t.desc, overflow: TextOverflow.fade,
                style: const TextStyle(fontSize: 10, height: 1.35, fontWeight: FontWeight.w500,
                  color: AppColors.grayLight))),
          ])),
          Align(alignment: Alignment.bottomRight, child: Image.asset(t.image, width: 48, height: 48,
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
  /// 수정: 2026-12-15 08:46 · 박건준
  /// 함수: build
  /// 목적: 앱 바("이야기"), 제목·안내, 세 카드, [선택 완료]를 그린다. 바깥
  ///       스크롤 하나로 두고 버튼은 아래에 붙인다. 카드는 피그마 y 405.5에
  ///       오도록 안내 아래 간격을 고정한다(15h).
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(backgroundColor: AppColors.background, surfaceTintColor: Colors.transparent,
        elevation: 0, scrolledUnderElevation: 0, centerTitle: true, foregroundColor: AppColors.black,
        leading: appBackButton(context),
        title: const Text('이야기', style: AppText.appBarTitle)),
    body: SafeArea(top: false, child: CustomScrollView(slivers: [
      SliverFillRemaining(hasScrollBody: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(22.5, 60, 22.5, 14),
        // 위 묶음(제목·안내·카드)과 아래 버튼. 버튼은 늘 아래에 붙는다
        child: Column(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(left: 2.5), child: Text('오늘은 어떤 개굴이와\n이야기 나눌까요?',
              style: TextStyle(fontSize: 25, height: 1.2, fontWeight: FontWeight.w500, color: AppColors.black))),
          const SizedBox(height: 17.5),
          const Padding(padding: EdgeInsets.only(left: 2.5), child: Text('원하는 개굴이를 선택해 주세요\n이야기하며 언제든 다시 바꿀 수 있어요',
              style: TextStyle(fontSize: 12, height: 1.25, fontWeight: FontWeight.w500, color: AppColors.grayDeep))),
          // 카드 위 간격 130.5. 화면이 낮으면 이 간격만 줄인다(고유 높이 0이라
          // 낮은 화면에서 버튼을 밀어내지 않는다)
          Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 130.5),
              child: const SizedBox.expand())),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final t in GaegulTone.all) ...[
              if (t != GaegulTone.all.first) const SizedBox(width: 11),
              Expanded(child: _card(t)),
            ],
          ]),
        ])),
          const SizedBox(height: 28),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 4.5), child: SizedBox(width: double.infinity,
            child: FilledButton(
            key: const ValueKey('tone-page-done'), style: AppShapes.softButton(), onPressed: _done,
            child: const Text('선택 완료')))),
        ]),
      )),
    ])),
  );

  /// 작성: 2026-12-09 11:40 · 박건준
  /// 수정: 2026-12-15 08:34 · 박건준
  /// 함수: _card
  /// 목적: 성격 카드 하나(위 캐릭터 그림, 아래 이름·소개)를 그린다. 고른
  ///       카드는 2장 선택 값이다. 카드는 112×212 r14.5 `#FEFBF7`, 테두리
  ///       `#B9AC99`, 그림 82×80(피그마 배치값 표 "이야기 6", 15g). 이름은
  ///       카드 위에서 156, 소개는 낱말 단위로 줄을 바꾼다(15h).
  /// 인자: t — 성격
  Widget _card(GaegulTone t) {
    final on = t.id == _sel.id;
    return Semantics(selected: on, button: true, label: t.name, child: GestureDetector(
      key: ValueKey('tone-page-${t.id}'),
      onTap: () => setState(() => _sel = t),
      child: Container(
        constraints: const BoxConstraints(minHeight: 212),
        padding: const EdgeInsets.fromLTRB(11.5, 50, 8, 14),
        decoration: BoxDecoration(
          // 반투명 선택 색 아래로 그림자가 비치지 않게 바탕에 섞어 칠한다
          color: on ? Color.alphaBlend(AppColors.selectedFill, AppColors.surface) : AppColors.surface,
          borderRadius: AppShapes.tileRadius,
          border: Border.all(color: on ? AppColors.primary : AppColors.bubbleLine),
          boxShadow: AppShapes.toneCardShadow,
        ),
        child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Image.asset(t.image, width: 82, height: 80, fit: BoxFit.contain,
              filterQuality: FilterQuality.medium)),
          const SizedBox(height: 19),
          Text(t.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.black)),
          const SizedBox(height: 9),
          // 낱말 안 글자 사이에 줄바꿈 막기(U+2060)를 넣어 띄어쓰기에서만 줄을 바꾼다
          Text(t.desc.split(' ').map((w) => w.characters.join('\u2060')).join(' '),
            style: const TextStyle(fontSize: 8, height: 1.4, fontWeight: FontWeight.w500,
            color: AppColors.grayLight)),
        ])),
      ),
    ));
  }
}
