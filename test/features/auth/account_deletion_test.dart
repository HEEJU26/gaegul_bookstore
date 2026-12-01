import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/server/server_api.dart';
import 'package:gaegulbook/features/auth/account_deletion.dart';

/// 작성: 2026-12-01 20:02 · 박건준
/// 함수: main
/// 목적: 회원탈퇴 순서(서버 deleteAccount → 최근 로그인이 아니면 본인 다시
///       확인 후 한 번 더 → 기기 정리)와 실패 안내를 확인한다. 서버·로그인은
///       가짜다.
void main() {
  test('최근 로그인이 아니라고 거절되면 본인을 다시 확인하고 한 번 더 부른 뒤 기기를 정리한다', () async {
    final log = <String>[];
    var calls = 0;
    await AccountDeletion.run(
      call: () async {
        log.add('call');
        if (++calls == 1) throw const ServerException('failed-precondition', '본인 확인을 위해 다시 로그인해 줘.');
        return {'deleted': true};
      },
      reauthenticate: () async => log.add('reauth'),
      cleanUp: () async => log.add('cleanUp'));
    expect(log, ['call', 'reauth', 'call', 'cleanUp']);
  });

  test('본인 확인을 취소하면 다시 부르지 않고 지우지 않았다고 알린다', () async {
    final log = <String>[];
    await expectLater(AccountDeletion.run(
      call: () async { log.add('call'); throw const ServerException('failed-precondition', '다시 로그인해 줘.'); },
      reauthenticate: () async => throw PlatformException(code: 'CANCELED'),
      cleanUp: () async => log.add('cleanUp')),
      throwsA(isA<AccountDeletionException>().having((e) => e.message, 'message', contains('삭제하지 않았어요'))));
    expect(log, ['call']);
  });

  test('서버 오류는 서버 안내와 다시 시도 안내를 보이고 기기를 정리하지 않는다', () async {
    var cleaned = false;
    await expectLater(AccountDeletion.run(
      call: () async => throw const ServerException('unavailable', '개굴이가 잠깐 쉬는 중이야…'),
      reauthenticate: () async {},
      cleanUp: () async => cleaned = true),
      throwsA(isA<AccountDeletionException>().having((e) => e.message, 'message', contains('개굴이가 잠깐 쉬는 중이야'))));
    expect(cleaned, isFalse);
  });
}
