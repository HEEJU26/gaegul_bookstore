import { describe, expect, it } from 'vitest';
import { isThinkingModel, modelConfig, parseModelSpec } from '../../src/ai/gemini';

// 작성: 2026-12-02 08:16 · 박건준
// 목적: 모델 매개변수 값("모델[@생각 수준]")과 모델별 생성 설정을 확인한다.

describe('모델별 설정', () => {
  it('모델 값에서 생각 수준을 나누고, 모르는 수준은 없는 것으로 본다', () => {
    expect(parseModelSpec('gemini-3.8-flash@medium')).toEqual({ model: 'gemini-3.8-flash', thinking: 'medium' });
    expect(parseModelSpec('gemini-3.8-flash')).toEqual({ model: 'gemini-3.8-flash', thinking: null });
    expect(parseModelSpec('gemini-3.8-flash@minimal')).toEqual({ model: 'gemini-3.8-flash', thinking: null });
  });

  it('3.8 이후는 샘플링 값 없이 생각 수준(기본 low)을, 예전 모델은 temperature 0.2를 쓴다', () => {
    expect(isThinkingModel('gemini-3.8-flash')).toBe(true);
    expect(isThinkingModel('gemini-3.5-flash-lite')).toBe(false);
    expect(modelConfig('gemini-3.8-flash', null)).toEqual({ thinkingConfig: { thinkingLevel: 'LOW' } });
    expect(modelConfig('gemini-3.8-flash', 'high')).toEqual({ thinkingConfig: { thinkingLevel: 'HIGH' } });
    expect(modelConfig('gemini-3.8-flash', 'high')).not.toHaveProperty('temperature');
    expect(modelConfig('gemini-3.5-flash-lite', 'high')).toEqual({ temperature: 0.2 });
  });
});
