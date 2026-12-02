import 'package:flutter/material.dart';
import 'gaegul_tone.dart';
import '../../core/design/app_colors.dart';
import '../../core/design/app_shapes.dart';

/// 작성: 기존 개발팀
/// 함수: showTonePicker
/// 목적: "오늘은 어떤 개굴이랑 이야기할래?" 아래 창을 띄운다. 고른 성격을
///       기기에 저장하고 돌려준다. 대화 화면에서 처음 들어올 때와 메뉴의
///       "개굴이 바꾸기"에서 부른다.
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
/// 클래스: _TonePickerSheet
/// 목적: 성격 고르기 창. 성격 카드를 두 줄로 놓고 고른 성격으로 시작하는
///       버튼을 둔다.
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
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: build
  /// 목적: 손잡이, 제목·안내, 성격 카드 격자, 시작 버튼을 그린다.
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(18, 14, 18, 22 + MediaQuery.of(context).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 창 위 손잡이
          Center(
            child: Container(
              width: 40, height: 5,
              decoration: BoxDecoration(color: const Color(0xFFD9CDB5), borderRadius: AppShapes.radiusPill),
            ),
          ),
          const SizedBox(height: 14),
          const Text('🐸 오늘은 어떤 개굴이랑 이야기할래?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.inkDeep)),
          const SizedBox(height: 4),
          const Text('언제든 ⋮ 메뉴에서 바꿀 수 있어',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF8A8274))),
          const SizedBox(height: 14),
          // 성격 카드 격자(두 줄)
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.45,
            children: [for (final t in GaegulTone.all) _card(t)],
          ),
          const SizedBox(height: 12),
          // 고른 성격으로 시작하는 버튼
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF4E6B3E),
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                // → 로직 이동: GaegulTone.save()
                await GaegulTone.save(_sel);
                // → 로직 이동: showTonePicker()(고른 성격을 돌려주며 닫기)
                if (context.mounted) Navigator.pop(context, _sel);
              },
              child: Text('${_sel.withRang} 이야기하기',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _card
  /// 목적: 성격 카드 하나(그림 글자·이름·소개·해시태그)를 그린다. 고른 카드는
  ///       그 성격의 색으로 칠한다.
  /// 인자: t — 성격
  Widget _card(GaegulTone t) {
    final on = t.id == _sel.id;
    return GestureDetector(
      onTap: () => setState(() => _sel = t),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: on ? t.bg : AppColors.surface,
          borderRadius: AppShapes.radiusMedium,
          border: Border.all(color: on ? t.border : const Color(0xFFE6E2D6), width: on ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text(t.emoji, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t.name,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.inkDeep)),
              ),
            ]),
            const SizedBox(height: 6),
            Expanded(
              child: Text(t.desc,
                  style: const TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF6E6658))),
            ),
            Text(t.tags, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: t.fg)),
          ],
        ),
      ),
    );
  }
}

