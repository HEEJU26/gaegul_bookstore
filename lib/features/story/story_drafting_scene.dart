import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'story_details.dart';
import '../../core/design/app_colors.dart';
import '../../core/widgets/loading_progress_scene.dart';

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
/// 수정: 2026-12-14 03:10 · 박건준
/// 클래스: StoryDraftingScene
/// 목적: 카드를 만드는 동안 보이는 "정리하는 중" 화면(피그마 이야기 9). 15d
///       부터 막대형 로딩(`LoadingProgressScene`)이다: 가운데 두 줄 제목,
///       서버 단계(`buildStage`)를 따라 차는 막대(모으기 25% → 엮기 55% →
///       확인 80% → 저장 95%), 단계 안내. 단계가 바뀌면 화면 읽기에 알린다.
/// 근거: 기획 — 피그마 수정안 D13, 댓글 #32(캡처 23)
class StoryDraftingScene extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:10 · 박건준
  /// 함수: StoryDraftingScene
  /// 목적: 정리 중 화면을 만든다.
  /// 인자: stage — 지금 진행 단계
  ///       title — 가운데 제목(책 카드는 "다 읽은 이야기를 / 정리하는
  ///       중이에요")
  const StoryDraftingScene({super.key, required this.stage, this.title = dailyDraftingTitle});
  final StoryDraftStage stage;
  final String title;

  /// 작성: 2026-12-14 03:10 · 박건준
  /// 변수: dailyDraftingTitle
  /// 목적: 하루 카드 정리 중 제목(피그마가 존댓말이다).
  static const dailyDraftingTitle = '오늘 나눈 이야기를\n정리하는 중이에요';

  /// 작성: 2026-12-14 03:10 · 박건준
  /// 변수: bookDraftingTitle
  /// 목적: 책 카드 정리 중 제목.
  static const bookDraftingTitle = '다 읽은 이야기를\n정리하는 중이에요';

  /// 작성: 2026-12-14 03:10 · 박건준
  /// 함수: progressOf
  /// 목적: 단계별 막대 채움 값.
  /// 인자: stage — 진행 단계
  static double progressOf(StoryDraftStage stage) => switch (stage) {
    StoryDraftStage.collecting => .25,
    StoryDraftStage.writing => .55,
    StoryDraftStage.checking => .80,
    StoryDraftStage.saving => .95,
  };

  /// 작성: 2026-12-14 03:10 · 박건준
  /// 함수: stepLabel
  /// 목적: 단계 안내(화면 읽기에도 이 글을 알린다).
  /// 인자: stage — 진행 단계
  static String stepLabel(StoryDraftStage stage) => switch (stage) {
    StoryDraftStage.collecting => '대화 내용 모으는 중',
    StoryDraftStage.writing => '이야기로 엮는 중',
    StoryDraftStage.checking => '내가 한 말 그대로인지 확인하는 중',
    StoryDraftStage.saving => '저장하는 중',
  };

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-14 03:10 · 박건준
  /// 함수: build
  /// 목적: 바탕 위 가운데보다 조금 위에 막대형 로딩을 그린다.
  @override Widget build(BuildContext context) => ColoredBox(color: AppColors.background,
    child: Center(child: Padding(padding: const EdgeInsets.only(bottom: 80), child: LoadingProgressScene(
      title: title, value: progressOf(stage), message: '${stepLabel(stage)} · · ·',
      semanticsLabel: stepLabel(stage)))));
}
