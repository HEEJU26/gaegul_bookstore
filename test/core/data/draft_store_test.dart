import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaegulbook/core/data/draft_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 작성: 2026-12-09 19:39 · 박건준
/// 함수: main
/// 목적: 임시 글 저장소(키, 사용자 구분, 빈 글 지우기, 7일 지우기, 로그아웃
///       지우기)를 확인한다.
void main() {
  final now = DateTime(2026, 12, 9, 12);

  test('키 모양: 대화는 draft_{sessionId}, 카드는 daily·book이 붙는다', () {
    expect(DraftStore.chatKey('s1'), 'draft_s1');
    expect(DraftStore.dailyKey('20261209_b1'), 'draft_daily_20261209_b1');
    expect(DraftStore.bookKey('9788936433598'), 'draft_book_9788936433598');
  });

  test('저장한 글은 같은 사용자만 읽고, 칸이 모두 비면 지운다', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = DraftStore(prefs: prefs);
    await store.save('draft_s1', 'u1', {'message': '쓰다 만 말'}, now: now);
    expect(await store.load('draft_s1', 'u1', now: now), {'message': '쓰다 만 말'});
    expect(await store.load('draft_s1', 'u2', now: now), isNull);
    final saved = jsonDecode(prefs.getString('draft_s1')!) as Map;
    expect(saved.keys.toSet(), {'uid', 'fields', 'savedAt'});
    await store.save('draft_s1', 'u1', {'message': '  '}, now: now);
    expect(prefs.containsKey('draft_s1'), isFalse);
  });

  test('7일 지난 글과 읽을 수 없는 값은 앱 시작 때 지우고, 다른 키는 남긴다', () async {
    SharedPreferences.setMockInitialValues({
      'draft_broken': 'not json',
      'kakao_book_search_history_u1': 'keep',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = DraftStore(prefs: prefs);
    await store.save('draft_old', 'u1', {'message': '오래된 글'}, now: now.subtract(const Duration(days: 8)));
    await store.save('draft_new', 'u1', {'message': '어제 글'}, now: now.subtract(const Duration(days: 1)));
    expect(await store.purgeExpired(now: now), 2);
    expect(prefs.getKeys(), {'draft_new', 'kakao_book_search_history_u1'});
    // 읽을 때도 7일이 지났으면 없는 것으로 본다
    expect(await store.load('draft_new', 'u1', now: now.add(const Duration(days: 7))), isNull);
  });

  test('로그아웃·탈퇴 때 그 사용자 글만 지운다', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = DraftStore(prefs: prefs);
    await store.save(DraftStore.chatKey('s1'), 'u1', {'message': 'a'}, now: now);
    await store.save(DraftStore.dailyKey('e1'), 'u1', {'oneLine': 'b', 'body': ''}, now: now);
    await store.save(DraftStore.chatKey('s2'), 'u2', {'message': 'c'}, now: now);
    expect(await store.purgeUser('u1'), 2);
    expect(prefs.getKeys(), {'draft_s2'});
  });
}
