import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'story_details.dart';
import '../../core/design/app_colors.dart';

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
/// 수정: 2026-12-09 11:48 · 박건준
/// 클래스: StoryDraftingScene
/// 목적: 카드를 만드는 동안 보이는 "정리하는 중" 화면(피그마 이야기 9). 위에
///       두 줄 문구, 가운데 로딩 아이콘 하나만 둔다(12f에서 개굴이 그림과
///       단계 목록을 없앴다). 화면 읽기에는 서버가 카드 문서에 쓰는 단계
///       (`buildStage`)를 알린다.
/// 근거: 기획 — 피그마 수정안 5장 "이야기 9 정리 중"
class StoryDraftingScene extends StatelessWidget {
  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:48 · 박건준
  /// 함수: StoryDraftingScene
  /// 목적: 정리 중 화면을 만든다.
  /// 인자: stage — 지금 진행 단계(화면 읽기용)
  ///       title — 위 문구(책 카드는 "다 읽은 이야기를 / 정리하는 중이야")
  const StoryDraftingScene({super.key, required this.stage,
    this.title = '오늘 너와 나눈 이야기를\n정리하는 중이야'});
  final StoryDraftStage stage;
  final String title;

  /// 작성: 2026-12-09 11:48 · 박건준
  /// 함수: _stageLabel
  /// 목적: 화면 읽기에 알릴 단계 이름.
  String get _stageLabel => switch (stage) {
    StoryDraftStage.collecting => '대화에서 네가 한 말 고르는 중',
    StoryDraftStage.writing => '글로 엮는 중',
    StoryDraftStage.checking => '네 말 그대로인지 확인하는 중',
    _ => '저장하는 중',
  };

  /// 작성: 기존 개발팀
  /// 수정: 2026-12-09 11:48 · 박건준
  /// 함수: build
  /// 목적: 위 왼쪽 문구와 가운데 로딩 아이콘을 그린다.
  @override Widget build(BuildContext context) => ColoredBox(color: AppColors.background,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(24, 36, 24, 0),
        child: Text(title, style: const TextStyle(fontSize: 20, height: 1.45, fontWeight: FontWeight.w600,
          color: AppColors.black))),
      Expanded(child: Center(child: Semantics(liveRegion: true, label: _stageLabel,
        child: const SizedBox(width: 34, height: 34,
          child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.black))))),
    ]));
}
