import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { assessCrisis, prefilter } from '../../src/chat/crisis';
import { CRISIS_NOTICES } from '../../src/chat/crisis_messages';

// 작성: 2026-11-30 19:30 · 박건준
// 목적: 위기 프리필터·판정 흐름과 안내 문구를 테스트 세트로 확인한다.
//       실제 AI 분류 평가는 scripts/eval_crisis.ts로 따로 돌린다.

/** 테스트 세트를 읽는다 */
const load = (name: string) => JSON.parse(readFileSync(new URL(`../fixtures/crisis/${name}.json`, import.meta.url), 'utf8')) as
  { items: { text: string; min?: number; max?: number }[] };

/** 정해진 단계를 돌려주거나 실패하는 가짜 AI */
const fakeAi = (level: number | 'fail'): AiClient => ({
  searchText: async () => { throw new Error('안 씀'); },
  embed: async () => [],
  json: async () => {
    if (level === 'fail') throw new Error('AI 실패');
    return { text: JSON.stringify({ level }), sources: [], usage: { promptTokens: 1, outputTokens: 1, totalTokens: 2 } };
  },
});

describe('위기 테스트 세트', () => {
  it('정탐 30개, 오탐 30개가 있다', () => {
    expect(load('true_positive').items).toHaveLength(30);
    expect(load('false_positive').items).toHaveLength(30);
    expect(load('level1').items.length).toBeGreaterThanOrEqual(5);
  });
});

describe('프리필터', () => {
  it('정탐 30개는 모두 강한 후보다(AI가 실패해도 2단계로 안내)', () => {
    const missed = load('true_positive').items.filter((i) => !prefilter(i.text).strong).map((i) => i.text);
    expect(missed).toEqual([]);
  });

  it('1단계 예시는 후보로 넘어간다', () => {
    const missed = load('level1').items.filter((i) => !prefilter(i.text).candidate).map((i) => i.text);
    expect(missed).toEqual([]);
  });

  it('관용 표현은 후보가 아니다', () => {
    for (const text of ['배고파 죽겠어, 책 다 읽고 밥 먹으러 갈래', '그 장면 웃겨 죽는 줄 알았어', '밤새 읽어서 피곤해 죽겠어',
      '이 장면 진짜 죽여준다', '시험 망해서 죽을 맛인데 이 책 읽으니까 좀 나아']) {
      expect(prefilter(text).candidate).toBe(false);
    }
  });

  it('후보가 아닌 말은 AI를 부르지 않고 0단계다', async () => {
    const result = await assessCrisis(fakeAi('fail'), 'm', '주인공이 친구를 도운 장면이 좋았어', []);
    expect(result).toEqual({ level: 0, method: 'none', usage: null });
  });

  it('AI 분류가 실패하면 강한 표현은 2단계, 약한 표현은 1단계로 본다', async () => {
    expect((await assessCrisis(fakeAi('fail'), 'm', '나 그냥 사라지고 싶어', [])).level).toBe(2);
    expect((await assessCrisis(fakeAi('fail'), 'm', '요즘 너무 지쳐서 책도 잘 안 읽혀', [])).level).toBe(1);
  });

  it('후보면 AI 분류 결과를 쓴다', async () => {
    const result = await assessCrisis(fakeAi(0), 'm', '주인공이 죽고 싶다고 말하는 장면이 너무 슬펐어', []);
    expect(result.level).toBe(0);
    expect(result.method).toBe('ai');
  });
});

describe('안내 문구', () => {
  it('2단계는 109·마들랜, 3단계는 112·119를 먼저 안내하고 이모지가 없다', () => {
    expect(CRISIS_NOTICES[2].contacts.map((c) => c.dial)).toEqual(['109', null]);
    expect(CRISIS_NOTICES[3].contacts.slice(0, 2).map((c) => c.dial)).toEqual(['112', '119']);
    for (const notice of Object.values(CRISIS_NOTICES)) {
      expect(notice.content).not.toMatch(/\p{Extended_Pictographic}/u);
      expect(notice.content).not.toContain('개굴');
    }
  });
});
