import 'package:flutter/material.dart';
import 'gaegul_tone.dart';

/// "오늘은 어떤 개굴이랑 이야기할래?" 바텀시트.
/// 고른 개굴이를 저장하고 돌려줘요. 닫으면 null.
///
/// 사용 예:
///   final tone = await showTonePicker(context, current: _tone);
///   if (tone != null) setState(() => _tone = tone);
Future<GaegulTone?> showTonePicker(BuildContext context, {GaegulTone? current}) {
  return showModalBottomSheet<GaegulTone>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TonePickerSheet(initial: current ?? GaegulTone.basic),
  );
}

class _TonePickerSheet extends StatefulWidget {
  final GaegulTone initial;
  const _TonePickerSheet({required this.initial});

  @override
  State<_TonePickerSheet> createState() => _TonePickerSheetState();
}

class _TonePickerSheetState extends State<_TonePickerSheet> {
  late GaegulTone _sel = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFFFFEFA),
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(18, 14, 18, 22 + MediaQuery.of(context).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40, height: 5,
              decoration: BoxDecoration(color: const Color(0xFFD9CDB5), borderRadius: BorderRadius.circular(999)),
            ),
          ),
          const SizedBox(height: 14),
          const Text('🐸 오늘은 어떤 개굴이랑 이야기할래?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF3A332B))),
          const SizedBox(height: 4),
          const Text('언제든 ⋮ 메뉴에서 바꿀 수 있어',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF8A8274))),
          const SizedBox(height: 14),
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
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF4E6B3E),
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                await GaegulTone.save(_sel);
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

  Widget _card(GaegulTone t) {
    final on = t.id == _sel.id;
    return GestureDetector(
      onTap: () => setState(() => _sel = t),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: on ? t.bg : const Color(0xFFFFFEFA),
          borderRadius: BorderRadius.circular(16),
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
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF3A332B))),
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

/// 개굴이 말풍선 위에 붙일 이름표. (예: 🧊 팩트개굴)
class ToneNameTag extends StatelessWidget {
  final GaegulTone tone;
  const ToneNameTag(this.tone, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(999)),
      child: Text('${tone.emoji} ${tone.name}',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tone.fg)),
    );
  }
}
