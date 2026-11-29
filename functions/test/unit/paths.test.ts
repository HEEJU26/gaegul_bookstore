import { describe, expect, it } from 'vitest';
import { UUID_PATTERN } from '../../src/core/guarded_call';
import { kstDateKey, requestDoc } from '../../src/core/paths';

// 작성: 2026-11-29 17:05 · 박건준
// 목적: 서버 전용 경로와 날짜·요청 id 형식을 확인한다.
describe('서버 전용 경로', () => {
  it('날짜는 한국 시간 기준이다(UTC 15시는 다음 날)', () => {
    expect(kstDateKey(Date.UTC(2026, 10, 29, 14, 59))).toBe('20261129');
    expect(kstDateKey(Date.UTC(2026, 10, 29, 15, 0))).toBe('20261130');
  });

  it('중복 요청 문서는 uid와 requestId를 잇는다', () => {
    expect(requestDoc('u1', 'r1')).toBe('requests/u1_r1');
  });

  it('requestId는 UUID 형식만 받는다', () => {
    expect(UUID_PATTERN.test('0b9e7c1a-3f2d-4c5e-9a8b-7d6c5b4a3f21')).toBe(true);
    expect(UUID_PATTERN.test('0b9e7c1a3f2d4c5e9a8b7d6c5b4a3f21')).toBe(false);
    expect(UUID_PATTERN.test('../etc')).toBe(false);
  });
});
