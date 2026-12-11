import { describe, expect, it } from 'vitest';
import { MAX_INSTANCES, REGION } from '../../src/core/limits';

// 작성: 2026-11-29 16:57 · 박건준
// 목적: 전역 옵션 값을 확인한다.
describe('전역 옵션', () => {
  it('리전은 서울이고 인스턴스 상한은 10이다', () => {
    expect(REGION).toBe('asia-northeast3');
    expect(MAX_INSTANCES).toBe(10);
  });
});
