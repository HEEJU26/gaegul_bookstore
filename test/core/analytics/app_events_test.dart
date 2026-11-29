import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/analytics/app_events.dart';

/// 작성: 2026-11-29 16:17 · 박건준
/// 함수: main
/// 목적: Analytics 핵심 이벤트 이름과 보내기 실패 처리를 확인한다.
void main() {
  test('핵심 이벤트는 4개이고 이름이 겹치지 않는다', () {
    const names = [AppEvents.signUp, AppEvents.storyStart, AppEvents.chatTurn,
      AppEvents.cardCreate];
    expect(names.toSet().length, 4);
    expect(names, ['sign_up', 'story_start', 'chat_turn', 'card_create']);
  });

  test('Firebase가 준비되지 않아도 이벤트 기록은 예외를 던지지 않는다', () {
    expect(() {
      AppEvents.signUpCompleted();
      AppEvents.storyStarted();
      AppEvents.chatTurnCompleted();
      AppEvents.cardCreated();
    }, returnsNormally);
  });
}
