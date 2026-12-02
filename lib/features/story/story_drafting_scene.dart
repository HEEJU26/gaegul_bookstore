import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'story_details.dart';
import '../../core/design/app_colors.dart';

/// 작성: 기존 개발팀
/// 수정: 2026-11-29 15:02 · 박건준
/// 변수: _green
/// 목적: 초안 만드는 연출 화면 색.
const _green = Color(0xFF7E9262); // 강조(완료 표시)

/// 작성: 2026-12-02 00:02 · 박건준
/// 변수: cardBuildStaleAfter
/// 목적: 카드 문서가 "만드는 중"인 채로 이 시간이 지나면 멈춘 것으로 본다
///       (서버 함수가 시간 초과로 끝나 실패를 쓰지 못한 경우). 서버는 3분이
///       지나면 다시 만들기를 받으므로 그보다 조금 길게 잡는다.
/// 근거: 서버 `functions/src/cards/build.ts`의 `BUILD_STALE_MS`(3분)
const cardBuildStaleAfter = Duration(seconds: 200);

/// 작성: 2026-12-02 00:02 · 박건준
/// 함수: cardBuildTimeLeft
/// 목적: 카드 문서가 만드는 중일 때 멈춘 것으로 볼 때까지 남은 시간.
/// 인자: data — 카드 문서. null이면 null
///       now — 지금 시각
/// 반환: 만드는 중이 아니면 null, 멈춘 것으로 보면 0, 아니면 남은 시간.
///       시작 시각(`buildStartedAt`)이 없으면 0
Duration? cardBuildTimeLeft(Map<String, dynamic>? data, DateTime now) {
  if (data == null || data['status'] != 'building') return null;
  final started = data['buildStartedAt'];
  if (started is! Timestamp) return Duration.zero;
  final left = cardBuildStaleAfter - now.difference(started.toDate());
  return left.isNegative ? Duration.zero : left;
}

/// 작성: 2026-12-02 00:02 · 박건준
/// 클래스: CardBuildWatch
/// 목적: 만드는 중인 카드가 멈춘 것으로 볼 시각에 화면을 다시 그리게 한다
///       (문서가 바뀌지 않아도 실패 안내로 넘어가게).
class CardBuildWatch {
  /// 다시 그릴 때까지 기다리는 타이머
  Timer? _timer;

  /// 작성: 2026-12-02 00:02 · 박건준
  /// 함수: watch
  /// 목적: 남은 시간 뒤에 한 번 `onStale`을 부른다. 이미 기다리는 중이면 그대로 둔다.
  /// 인자: left — 남은 시간(null이나 0이면 기다리지 않는다)
  ///       onStale — 그 시각에 부를 일(보통 setState)
  void watch(Duration? left, VoidCallback onStale) {
    if (left == null || left == Duration.zero || (_timer?.isActive ?? false)) return;
    _timer = Timer(left + const Duration(seconds: 1), onStale);
  }

  /// 작성: 2026-12-02 00:02 · 박건준
  /// 함수: dispose
  /// 목적: 타이머를 멈춘다.
  void dispose() => _timer?.cancel();
}

/// 작성: 기존 개발팀
/// 수정: 2026-12-01 02:16 · 박건준
/// 클래스: StoryDraftingScene
/// 목적: 카드를 만드는 동안 보이는 "이야기 쓰는 중" 화면. 흔들리는 개굴이와
///       네 단계(대화에서 네가 한 말 고르기·글로 엮기·확인하기·저장) 진행을
///       보여 준다. 서버가 카드 문서에 쓰는 단계(`buildStage`)를 따르며, 가짜
///       완료 시계로 먼저 넘어가지 않는다.
/// 근거: 기획 — 09단계 결정 "'이야기 쓰는 중' 단계", 피그마 07a
class StoryDraftingScene extends StatefulWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:16 · 박건준
  /// 함수: StoryDraftingScene
  /// 목적: 연출 화면을 만든다.
  /// 인자: stage — 지금 진행 단계
  ///       title — 가운데 문구(책 카드는 "다 읽은 이야기를 쓰는 중이야")
  const StoryDraftingScene({super.key, required this.stage,
    this.title = '오늘 네가 한 말로\n이야기를 쓰는 중이야'});
  final StoryDraftStage stage;
  final String title;

  /// 작성: 기존 개발팀
  /// 함수: createState
  /// 목적: 흔들림 움직임을 가진 `_StoryDraftingSceneState`를 만든다.
  @override State<StoryDraftingScene> createState() => _StoryDraftingSceneState();
}

/// 작성: 기존 개발팀
/// 클래스: _StoryDraftingSceneState
/// 목적: 개굴이 흔들림 움직임을 관리한다.
class _StoryDraftingSceneState extends State<StoryDraftingScene> with SingleTickerProviderStateMixin {
  /// 1.5초 주기로 오르내리는 움직임
  late final AnimationController _motion = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1500));

  /// 움직임 줄이기 설정이면 true(흔들지 않는다)
  bool _reduced = false;

  /// 작성: 기존 개발팀
  /// 함수: didChangeDependencies
  /// 목적: 움직임 줄이기 설정에 따라 흔들림을 멈추거나 시작한다.
  @override void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) { _motion.stop(); _motion.value = 0; }
    else if (!_motion.isAnimating) { _motion.repeat(reverse: true); }
  }

  /// 작성: 기존 개발팀
  /// 함수: dispose
  /// 목적: 움직임을 정리한다.
  @override void dispose() { _motion.dispose(); super.dispose(); }

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-01 02:16 · 박건준
  /// 함수: build
  /// 목적: 개굴이, 안내 문구, 단계 목록을 가운데(최대 너비 420)에 그린다.
  @override Widget build(BuildContext context) => ColoredBox(color: AppColors.background,
    child: LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: math.max(0.0, bounds.maxHeight - 52)),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // 위아래로 살짝 흔들리는 개굴이
            AnimatedBuilder(animation: _motion,
              child: Image.asset('assets/images/frog_reading.png', width: 210, height: 226,
                fit: BoxFit.contain, excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox(width: 210, height: 226,
                  child: Icon(Icons.auto_stories, size: 100, color: _green))),
              builder: (context, frog) {
                final value = _reduced ? 0.0 : Curves.easeInOut.transform(_motion.value);
                return Transform.translate(offset: Offset(0, -7 * value),
                  child: Transform.rotate(angle: _reduced ? 0 : .025 * math.sin(value * math.pi * 2), child: frog));
              }),
            const SizedBox(height: 24),
            Text(widget.title, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 23, height: 1.6, color: AppColors.inkGreen)),
            const SizedBox(height: 24),
            // 진행 단계 목록
            Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
                border: Border.all(color: const Color(0xFFCCCBC4))),
              child: Column(children: [
                _step(StoryDraftStage.collecting, '대화에서 네가 한 말 고르기'),
                const SizedBox(height: 15),
                _step(StoryDraftStage.writing, '글로 엮기'),
                const SizedBox(height: 15),
                _step(StoryDraftStage.checking, '네 말 그대로인지 확인하기'),
                const SizedBox(height: 15),
                _step(StoryDraftStage.saving, '저장하기'),
              ])),
          ]))),
      ),
    )));

  /// 작성: 기존 개발팀
  /// 수정: 2026-11-29 15:02 · 박건준
  /// 함수: _step
  /// 목적: 단계 한 줄(완료 체크·진행 표시·대기 원과 이름)을 그린다. 화면
  ///       읽기에는 단계 이름과 상태를 알린다.
  /// 인자: stage — 이 줄의 단계
  ///       text — 단계 이름
  Widget _step(StoryDraftStage stage, String text) {
    final active = stage == widget.stage;
    final complete = stage.index < widget.stage.index;
    return Semantics(liveRegion: active, label: '$text, ${complete ? '완료' : active ? '진행 중' : '대기'}',
      child: ExcludeSemantics(child: Row(children: [
        SizedBox(width: 18, height: 18, child: complete
          ? const Icon(Icons.check_circle_rounded, size: 18, color: _green)
          : active ? _reduced ? const Icon(Icons.more_horiz, size: 18, color: _green)
            : const CircularProgressIndicator(strokeWidth: 2, color: _green)
          : const Icon(Icons.radio_button_unchecked, size: 18, color: Color(0xFFCECEC3))),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.5,
          color: active || complete ? AppColors.inkGreen : const Color(0xFF9B9D92),
          fontWeight: active ? FontWeight.w600 : FontWeight.w400))),
      ])));
  }
}
