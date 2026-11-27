import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/story/story_save_feedback.dart';

/// 작성: 기존 개발팀
/// 함수: main
/// 목적: 책갈피 저장 확인 판단을 확인한다.
void main() {
  // 저장 요청과 그 요청이 저장된 문서
  const request = <String, dynamic>{'action': 'save', 'status': 'completed',
    'requestId': 'request-1', 'revision': 4, 'expectedCreatedAt': 'original-creation'};
  const stored = <String, dynamic>{'status': 'completed', 'lastRequestId': 'request-1',
    'revision': 5, 'createdAt': 'original-creation'};

  test('확인된 책갈피 저장과 같은 요청의 다시 시도를 저장 성공으로 알아본다', () {
    expect(storyBookmarkAcknowledged(request, stored), isTrue);
    expect(storyBookmarkAcknowledged(Map.of(request), Map.of(stored)), isTrue);
  });
  test('초안·실패·지난·동시·다시 만든 기록은 저장 성공으로 보이지 않는다', () {
    expect(storyBookmarkAcknowledged(null, stored), isFalse);
    expect(storyBookmarkAcknowledged(request, null), isFalse);
    for (final invalid in [
      {...stored, 'status': 'draft'},
      {...stored, 'lastRequestId': 'another-request'},
      {...stored, 'revision': 4},
      {...stored, 'revision': 6},
      {...stored, 'revision': 5.0},
      {...stored, 'createdAt': 'recreated-record'},
    ]) {
      expect(storyBookmarkAcknowledged(request, invalid), isFalse);
    }
    expect(storyBookmarkAcknowledged({...request, 'status': 'draft'}, stored), isFalse);
    expect(storyBookmarkAcknowledged({...request, 'action': 'chat'}, stored), isFalse);
  });
}
