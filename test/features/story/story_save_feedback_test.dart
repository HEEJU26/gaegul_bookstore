import 'package:flutter_test/flutter_test.dart';
import 'package:gaegul_bookshop/features/story/story_save_feedback.dart';

void main() {
  const request = <String, dynamic>{'action': 'save', 'status': 'completed',
    'requestId': 'request-1', 'revision': 4, 'expectedCreatedAt': 'original-creation'};
  const stored = <String, dynamic>{'status': 'completed', 'lastRequestId': 'request-1',
    'revision': 5, 'createdAt': 'original-creation'};

  test('an acknowledged bookmark and its idempotent retry are recognized', () {
    expect(storyBookmarkAcknowledged(request, stored), isTrue);
    expect(storyBookmarkAcknowledged(Map.of(request), Map.of(stored)), isTrue);
  });
  test('draft, failed, stale, concurrent and recreated records never show save success', () {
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
