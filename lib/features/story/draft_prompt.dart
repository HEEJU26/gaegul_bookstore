import 'package:flutter/material.dart';

/// 작성: 2026-12-09 19:32 · 박건준
/// 수정: 2026-12-14 20:20 · 박건준
/// 함수: askResumeDraft
/// 목적: 카드 글 고치기를 다시 열 때 쓰다 만 글이 있으면 "쓰던 글을 이어서
///       쓸까?"를 묻는다.
/// 인자: context — 창을 띄울 화면
/// 반환: [이어서 쓰기]를 누르면 true, [새로 쓰기]나 닫기면 false
/// 근거: 기획 — 13단계 "임시 저장": 다시 열면 "쓰던 글을 이어서 쓸까?"를
///       묻는다
Future<bool> askResumeDraft(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text('쓰던 글을 이어서 쓸까요?'),
        actions: [
          TextButton(key: const ValueKey('draft-discard'),
              onPressed: () => Navigator.pop(ctx, false), child: const Text('새로 쓰기')),
          TextButton(key: const ValueKey('draft-resume'),
              onPressed: () => Navigator.pop(ctx, true), child: const Text('이어서 쓰기')),
        ],
      ),
    ) ??
    false;
