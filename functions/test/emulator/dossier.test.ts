import { getFirestore } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { CreateDeps, createDossierFor, introOverlapsEnding, isIsbn13, validateDossier } from '../../src/books/dossier';
import { DOSSIER_DAILY_PER_USER } from '../../src/core/limits';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-30 15:05 · 박건준
// 수정: 2026-12-01 14:27 · 박건준
// 목적: 책 등록 때 dossier를 한 번만 만들고 상태 값을 맞게 남기는지 확인한다.
//       10단계 스포일러 없는 소개(intro)의 저장·결말 겹침 검사도 본다. AI와
//       서지정보는 가짜로 바꾼다.

const ISBN = '9788936433598'; // 채식주의자(창비, 2007)

/** 확신도별 AI 출력 예시 */
function content(confidence: 'high' | 'medium' | 'low') {
  return {
    confidence, title: '채식주의자', authors: ['한강'], publisher: '창비',
    summary: '평범한 주부 영혜가 어느 날 고기를 먹지 않겠다고 선언하면서 가족과 부딪히는 이야기다.',
    intro: '평범한 주부 영혜가 어느 날 꿈을 꾼 뒤 고기를 먹지 않겠다고 말한다. 가족들은 당황한다.',
    characters: [{ name: '영혜', role: '주인공', description: '어느 날부터 고기를 먹지 않는다' }],
    themes: ['폭력', '욕망'], moods: ['서늘함'],
    plotSegments: [0, 20, 40, 60, 80].map((p, i) => ({ order: i + 1, approxStartPercent: p,
      title: `${i + 1}부`, summary: `구간 ${i + 1}의 흐름` })),
    spoilers: ['결말 내용(테스트용)'],
  };
}

/** 부른 횟수를 세는 가짜 AI. searched가 false면 검색 출처 없이 돌려준다 */
function fakeAi(confidence: 'high' | 'medium' | 'low' = 'high', options: { searched?: boolean } = {}) {
  const calls = { searchText: 0, json: 0, embed: 0, prompts: [] as string[] };
  const usage = { promptTokens: 10, outputTokens: 20, totalTokens: 30 };
  const ai: AiClient = {
    searchText: async (_m, prompt) => {
      calls.searchText++; calls.prompts.push(prompt);
      return { text: '조사 내용', sources: options.searched === false ? [] : ['https://example.com/a'], usage };
    },
    json: async (_m, prompt) => {
      calls.json++; calls.prompts.push(prompt);
      return { text: JSON.stringify(content(confidence)), sources: [], usage };
    },
    embed: async (_m, _t, dims) => { calls.embed++; return Array.from({ length: dims }, (_, i) => (i % 7) / 7); },
  };
  return { ai, calls };
}

/** 테스트용 의존성 */
function deps(ai: AiClient, options: { pages?: number | null } = {}): CreateDeps {
  return {
    ai,
    seoji: async () => (options.pages === undefined ? null
      : { title: '채식주의자', authors: ['한강 지음'], publisher: '창비', totalPages: options.pages }),
    models: { dossier: 'test-model', embedding: 'test-embedding' },
    now: () => Date.UTC(2026, 10, 30, 3, 0, 0),
    dailyLimit: 5000,
  };
}

describe('dossier 생성', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); });

  it('첫 등록에 ready로 만들고 임베딩 1536차원을 저장한다', async () => {
    const { ai, calls } = fakeAi('high');
    expect(await createDossierFor(ISBN, 'user-a', deps(ai, { pages: 247 }))).toBe('ready');
    const doc = await readDoc(`bookDossiers/${ISBN}`);
    expect(doc?.status).toBe('ready');
    expect(doc?.totalPages).toBe(247);
    expect(doc?.source).toBe('nl');
    expect(doc?.authors).toEqual(['한강 지음']);
    expect(doc?.plotSegments).toHaveLength(5);
    expect(doc?.embedding.toArray()).toHaveLength(1536);
    expect(doc?.spoilers).toBeUndefined();
    expect(calls.embed).toBe(1);
    const usage = await readDoc('system/usage_20261130');
    expect(usage?.createDossier).toBe(1);
  });

  it('스포일러는 private/spoilers에만 저장한다', async () => {
    const { ai } = fakeAi('high');
    await createDossierFor(ISBN, 'user-a', deps(ai));
    const main = await readDoc(`bookDossiers/${ISBN}`);
    expect(JSON.stringify(main)).not.toContain('결말 내용');
    const spoilers = await readDoc(`bookDossiers/${ISBN}/private/spoilers`);
    expect(spoilers?.spoilers).toEqual(['결말 내용(테스트용)']);
  });

  it('두 사용자가 같은 책을 동시에 등록해도 한 번만 만든다', async () => {
    const { ai, calls } = fakeAi('high');
    const results = await Promise.all([
      createDossierFor(ISBN, 'user-a', deps(ai)), createDossierFor(ISBN, 'user-b', deps(ai))]);
    expect(results.sort()).toEqual(['exists', 'ready']);
    expect(calls.searchText).toBe(1);
    expect(await createDossierFor(ISBN, 'user-c', deps(ai))).toBe('exists');
  });

  it('ISBN-13이 아닌 책(kakao:, manual:)은 건너뛴다', async () => {
    const { ai, calls } = fakeAi();
    expect(await createDossierFor('kakao:abc', 'user-a', deps(ai))).toBe('skipped');
    expect(await createDossierFor('9788936434121', 'user-a', deps(ai))).toBe('skipped');
    expect(isIsbn13(ISBN)).toBe(true);
    expect(calls.searchText).toBe(0);
  });

  it('kill switch가 켜져 있으면 deferred로 두고 AI를 부르지 않는다', async () => {
    await getFirestore().doc('system/guard').set({ killed: true });
    const { ai, calls } = fakeAi();
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('deferred');
    expect((await readDoc(`bookDossiers/${ISBN}`))?.status).toBe('deferred');
    expect(calls.searchText).toBe(0);
  });

  it('사용자 하루 한도를 넘으면 deferred로 둔다', async () => {
    await getFirestore().doc('rateLimits/user-a').set({ createDossierDaily: { date: '20261130', count: DOSSIER_DAILY_PER_USER } });
    const { ai } = fakeAi();
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('deferred');
    expect((await readDoc(`bookDossiers/${ISBN}`))?.deferredReason).toBe('user-daily-limit');
  });

  it('확신도 low면 unknown으로 두고 줄거리·스포일러·임베딩을 비운다', async () => {
    const { ai, calls } = fakeAi('low');
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('unknown');
    const doc = await readDoc(`bookDossiers/${ISBN}`);
    expect(doc?.plotSegments).toEqual([]);
    expect(doc?.summary).toBe('');
    expect(doc?.embedding).toBeNull();
    expect((await readDoc(`bookDossiers/${ISBN}/private/spoilers`))?.spoilers).toEqual([]);
    expect(calls.embed).toBe(0);
  });

  it('검색은 검색 요약 → 구조화 두 번으로 나눠 부르고 출처를 저장한다', async () => {
    const { ai, calls } = fakeAi('high');
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('ready');
    expect(calls.searchText).toBe(1);
    expect(calls.json).toBe(1);
    const doc = await readDoc(`bookDossiers/${ISBN}`);
    expect(doc?.sources).toEqual(['https://example.com/a']);
    expect(doc?.searched).toBe(true);
    expect(doc?.version).toBe(3);
    expect(doc?.intro).toBe('평범한 주부 영혜가 어느 날 꿈을 꾼 뒤 고기를 먹지 않겠다고 말한다. 가족들은 당황한다.');
  });

  it('검색 출처가 0개면 확신도를 한 단계 낮춘다(high → medium, medium → unknown)', async () => {
    expect(await createDossierFor(ISBN, 'user-a', deps(fakeAi('high', { searched: false }).ai))).toBe('ready');
    expect((await readDoc(`bookDossiers/${ISBN}`))?.confidence).toBe('medium');
    await resetFirestore();
    expect(await createDossierFor(ISBN, 'user-a', deps(fakeAi('medium', { searched: false }).ai))).toBe('unknown');
  });

  it('AI 입력에는 ISBN과 국립중앙도서관 값을 먼저 넣고, 없으면 서재 제목·저자만 넣는다', async () => {
    const withNl = fakeAi('high');
    await createDossierFor(ISBN, 'user-a', { ...deps(withNl.ai, { pages: 247 }),
      shelf: { title: '서재 제목', author: '서재 저자' } });
    expect(withNl.calls.prompts[0]).toContain(`ISBN: ${ISBN}`);
    expect(withNl.calls.prompts[0]).toContain('국립중앙도서관 서지정보');
    expect(withNl.calls.prompts[0]).not.toContain('서재 제목');
    await resetFirestore();
    const shelfOnly = fakeAi('high');
    await createDossierFor(ISBN, 'user-a', { ...deps(shelfOnly.ai), shelf: { title: '채식주의자', author: '한강' } });
    expect(shelfOnly.calls.prompts[0]).toContain('제목: 채식주의자');
    expect(shelfOnly.calls.prompts[0]).toContain('사용자 서재 정보');
  });

  it('AI 출력이 검증을 통과하지 못하면 failed로 남기고 1시간 안에는 다시 만들지 않는다', async () => {
    const { ai } = fakeAi('high');
    const broken: AiClient = { ...ai, json: async () => ({ text: '{"confidence":"high"}', sources: [],
      usage: { promptTokens: 1, outputTokens: 1, totalTokens: 2 } }) };
    expect(await createDossierFor(ISBN, 'user-a', deps(broken))).toBe('failed');
    expect((await readDoc(`bookDossiers/${ISBN}`))?.status).toBe('failed');
    expect(await createDossierFor(ISBN, 'user-b', deps(ai))).toBe('exists');
    const later = { ...deps(ai), now: () => Date.UTC(2026, 10, 30, 4, 1, 0) };
    expect(await createDossierFor(ISBN, 'user-b', later)).toBe('ready');
  });
});

describe('dossier 검증', () => {
  it('구간 순서·퍼센트 범위·개수·글자 수를 검사한다', () => {
    const ok = content('high');
    expect(() => validateDossier(ok)).not.toThrow();
    const swap = { ...ok, plotSegments: [...ok.plotSegments].reverse() };
    expect(() => validateDossier(swap)).toThrow('순서');
    const over = { ...ok, plotSegments: ok.plotSegments.map((s, i) => ({ ...s, approxStartPercent: i === 4 ? 120 : s.approxStartPercent })) };
    expect(() => validateDossier(over)).toThrow('범위');
    expect(() => validateDossier({ ...ok, plotSegments: ok.plotSegments.slice(0, 3) })).toThrow('개수');
    expect(() => validateDossier({ ...ok, summary: '가'.repeat(2000) })).toThrow('초과');
    expect(() => validateDossier({ ...ok, confidence: 'sure' })).toThrow('confidence');
  });

  it('intro가 스포일러나 마지막 구간 요약과 많이 겹치면 빈 글로 저장하고, 없어도 된다', () => {
    const ok = { ...content('high'), spoilers: ['마지막에 영혜는 나무가 되고 싶다며 물만 마시게 된다(테스트용)'] };
    expect(validateDossier(ok)).toMatchObject({ intro: ok.intro, introDropped: false });
    const leak = validateDossier({ ...ok, intro: '영혜는 결국 나무가 되고 싶다며 물만 마시게 된다.' });
    expect(leak).toMatchObject({ intro: '', introDropped: true });
    const last = validateDossier({ ...ok, intro: '앞부분 설정. 구간 5의 흐름이 이어진다.' }); // 마지막 구간 요약과 겹침
    expect(last.intro).toBe('');
    const { intro: _unused, ...old } = ok;
    expect(validateDossier(old).intro).toBe('');
    expect(introOverlapsEnding('영혜와 가족 이야기', ['영혜는 결국 떠난다'])).toBe(false); // 이름만 겹치면 괜찮다
  });
});
