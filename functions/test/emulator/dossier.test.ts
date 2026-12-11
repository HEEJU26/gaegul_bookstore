import { getFirestore } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import {
  checkRecognition, CreateDeps, createDossierFor, EditionFacts, introOverlapsEnding, isIsbn13, sameAuthor, validateDossier,
} from '../../src/books/dossier';
import { DOSSIER_DAILY_PER_USER } from '../../src/core/limits';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-30 15:05 · 박건준
// 수정: 2026-12-02 08:18 · 박건준
// 목적: 책 등록 때 dossier를 한 번만 만들고 상태 값을 맞게 남기는지 확인한다.
//       v4(12d): 알아보기 검사(known·partial·unknown과 서버 확인), 모르는 책의
//       검색 보강과 limited, 배경 필드, 따옴표 인용·늦은 해·인물 불일치 검사,
//       예전 판 다시 만들기. AI와 서지정보·카카오 판 정보는 가짜다.

const ISBN = '9788936433598'; // 채식주의자(창비, 2007)

/** 자료 AI 출력 예시 */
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
    authorContext: '한강은 1970년 광주에서 태어난 소설가다(테스트용).',
    historicalContext: '2000년대 한국 사회의 가족 질서를 배경으로 한다(테스트용).',
    keyConcepts: [{ term: '채식', explanation: '영혜가 고기를 거부하는 행위(테스트용).' }],
    interpretations: ['가부장적 폭력에 대한 저항으로 읽힌다(테스트용).'],
    readingGuide: ['영혜의 침묵이 무엇을 말하는지 생각해 본다(테스트용).'],
  };
}

/** 알아보기 검사 답 예시 */
const recognition = (status: string, extra: Record<string, unknown> = {}) => JSON.stringify({ status, author: '한강',
  otherWorks: ['소년이 온다'], originalTitle: '채식주의자', originalLanguage: '한국어', firstPublishedYear: 2007,
  mainCharacters: ['영혜', '인혜'], premise: '영혜가 고기를 먹지 않겠다고 한다', ...extra });

/** 부른 횟수를 세는 가짜 AI. 알아보기 검사·자료·검색 답을 정한다 */
function fakeAi(options: { status?: string; recognitionExtra?: Record<string, unknown>; afterSearch?: string;
    confidence?: 'high' | 'medium' | 'low'; searchSources?: string[]; contents?: unknown[] } = {}) {
  const calls = { searchText: 0, recognition: 0, content: 0, embed: 0, prompts: [] as string[] };
  const usage = { promptTokens: 10, outputTokens: 20, totalTokens: 30 };
  const ai: AiClient = {
    searchText: async (_m, prompt) => {
      calls.searchText++; calls.prompts.push(prompt);
      return { text: '조사 내용', sources: options.searchSources ?? [], usage };
    },
    json: async (_m, prompt) => {
      calls.prompts.push(prompt);
      if (prompt.includes('정직하게 답해')) {
        calls.recognition++;
        const status = calls.recognition > 1 && options.afterSearch ? options.afterSearch : options.status ?? 'known';
        return { text: recognition(status, options.recognitionExtra), sources: [], usage };
      }
      const next = options.contents?.[calls.content] ?? content(options.confidence ?? 'high');
      calls.content++;
      return { text: JSON.stringify(next), sources: [], usage };
    },
    embed: async (_m, _t, dims) => { calls.embed++; return Array.from({ length: dims }, (_, i) => (i % 7) / 7); },
  };
  return { ai, calls };
}

/** 테스트용 의존성 */
function deps(ai: AiClient, options: { pages?: number | null; edition?: EditionFacts | null } = {}): CreateDeps {
  return {
    ai,
    seoji: async () => (options.pages === undefined ? null
      : { title: '채식주의자', authors: ['한강 지음'], publisher: '창비', totalPages: options.pages }),
    edition: async () => options.edition ?? { authors: ['한강'], year: 2022, translated: false },
    shelf: { title: '채식주의자', author: '한강' },
    models: { dossier: 'test-model', embedding: 'test-embedding' },
    now: () => Date.UTC(2026, 10, 30, 3, 0, 0),
    dailyLimit: 5000,
  };
}

describe('dossier 생성(v4)', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); });

  it('아는 책(known)은 검색 없이 모델 지식으로 전체 자료·배경 필드·임베딩을 만든다', async () => {
    const { ai, calls } = fakeAi();
    expect(await createDossierFor(ISBN, 'user-a', deps(ai, { pages: 247 }))).toBe('ready');
    const doc = await readDoc(`bookDossiers/${ISBN}`);
    expect(doc).toMatchObject({ status: 'ready', version: 4, recognition: 'known', confidence: 'high', totalPages: 247,
      source: 'nl', authors: ['한강 지음'] });
    expect(doc?.plotSegments).toHaveLength(5);
    expect(doc?.authorContext).toContain('1970년');
    expect(doc?.keyConcepts).toEqual([{ term: '채식', explanation: '영혜가 고기를 거부하는 행위(테스트용).' }]);
    expect(doc?.interpretations).toHaveLength(1);
    expect(doc?.readingGuide).toHaveLength(1);
    expect(doc?.embedding.toArray()).toHaveLength(1536);
    expect(doc?.spoilers).toBeUndefined();
    expect(calls).toMatchObject({ searchText: 0, recognition: 1, content: 1, embed: 1 });
    expect((await readDoc('system/usage_20261130'))?.createDossier).toBe(1);
  });

  it('스포일러는 private/spoilers에만 저장한다', async () => {
    await createDossierFor(ISBN, 'user-a', deps(fakeAi().ai));
    expect(JSON.stringify(await readDoc(`bookDossiers/${ISBN}`))).not.toContain('결말 내용');
    expect((await readDoc(`bookDossiers/${ISBN}/private/spoilers`))?.spoilers).toEqual(['결말 내용(테스트용)']);
  });

  it('두 사용자가 같은 책을 동시에 등록해도 한 번만 만들고, 지금 판(v4)은 다시 만들지 않는다', async () => {
    const { ai, calls } = fakeAi();
    const results = await Promise.all([
      createDossierFor(ISBN, 'user-a', deps(ai)), createDossierFor(ISBN, 'user-b', deps(ai))]);
    expect(results.sort()).toEqual(['exists', 'ready']);
    expect(calls.recognition).toBe(1);
    expect(await createDossierFor(ISBN, 'user-c', deps(ai))).toBe('exists');
  });

  it('예전 판(v3)의 완성 자료는 다시 만든다', async () => {
    await getFirestore().doc(`bookDossiers/${ISBN}`).set({ status: 'ready', version: 3, confidence: 'high' });
    expect(await createDossierFor(ISBN, 'user-a', deps(fakeAi().ai))).toBe('ready');
    expect((await readDoc(`bookDossiers/${ISBN}`))?.version).toBe(4);
  });

  it('ISBN-13이 아닌 책은 건너뛰고, kill switch·사용자 한도면 미룬다', async () => {
    const { ai, calls } = fakeAi();
    expect(await createDossierFor('kakao:abc', 'user-a', deps(ai))).toBe('skipped');
    expect(await createDossierFor('9788936434121', 'user-a', deps(ai))).toBe('skipped');
    expect(isIsbn13(ISBN)).toBe(true);
    await getFirestore().doc('system/guard').set({ killed: true });
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('deferred');
    await resetFirestore();
    await getFirestore().doc('rateLimits/user-a').set({ createDossierDaily: { date: '20261130', count: DOSSIER_DAILY_PER_USER } });
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('deferred');
    expect((await readDoc(`bookDossiers/${ISBN}`))?.deferredReason).toBe('user-daily-limit');
    expect(calls.recognition).toBe(0);
  });

  it('partial(작가만 아는 책)은 작가·시대 배경만 남기고 줄거리·인물·스포일러·임베딩을 비운다', async () => {
    const { ai, calls } = fakeAi({ status: 'partial' });
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('ready');
    const doc = await readDoc(`bookDossiers/${ISBN}`);
    expect(doc).toMatchObject({ recognition: 'partial', confidence: 'low', summary: '', intro: '', plotSegments: [],
      characters: [], interpretations: [], embedding: null });
    expect(doc?.authorContext).toContain('1970년');
    expect((await readDoc(`bookDossiers/${ISBN}/private/spoilers`))?.spoilers).toEqual([]);
    expect(calls.embed).toBe(0);
  });

  it('모르는 책(unknown)은 검색을 한 번 해 보고, 확인되지 않으면 limited로 내용 없이 저장한다', async () => {
    const { ai, calls } = fakeAi({ status: 'unknown', searchSources: [] });
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('limited');
    const doc = await readDoc(`bookDossiers/${ISBN}`);
    expect(doc).toMatchObject({ status: 'limited', recognition: 'unknown', summary: '', plotSegments: [], authorContext: '',
      embedding: null, title: '채식주의자' });
    expect(calls).toMatchObject({ searchText: 1, recognition: 1, content: 0 });
  });

  it('모르는 책도 검색으로 확인되면 partial까지만 올리고 출처를 남긴다', async () => {
    const { ai, calls } = fakeAi({ status: 'unknown', searchSources: ['https://example.com/a'], afterSearch: 'known' });
    expect(await createDossierFor(ISBN, 'user-a', deps(ai))).toBe('ready');
    const doc = await readDoc(`bookDossiers/${ISBN}`);
    expect(doc).toMatchObject({ recognition: 'partial', confidence: 'low', searched: true, sources: ['https://example.com/a'] });
    expect(doc?.recognitionReasons).toContain('search');
    expect(calls).toMatchObject({ searchText: 1, recognition: 2, content: 1 });
    expect(calls.prompts.at(-1)).toContain('[조사]');
  });

  it('지은이를 다른 사람으로 알면 unknown, 처음 나온 해가 이 판보다 늦으면 partial로 내린다', async () => {
    const wrong = fakeAi({ recognitionExtra: { author: '김영하' } });
    expect(await createDossierFor(ISBN, 'user-a', deps(wrong.ai))).toBe('limited');
    expect((await readDoc(`bookDossiers/${ISBN}`))?.recognitionReasons).toEqual(['author']);
    await resetFirestore();
    const late = fakeAi({ recognitionExtra: { firstPublishedYear: 2030 } });
    expect(await createDossierFor(ISBN, 'user-a', deps(late.ai))).toBe('ready');
    expect((await readDoc(`bookDossiers/${ISBN}`))).toMatchObject({ recognition: 'partial', recognitionReasons: ['year'] });
  });

  it('AI 입력에는 ISBN과 국립중앙도서관 값을 먼저 넣고, 없으면 서재 제목·저자만 넣는다(카카오 판 정보는 넣지 않는다)', async () => {
    const withNl = fakeAi();
    await createDossierFor(ISBN, 'user-a', { ...deps(withNl.ai, { pages: 247, edition: { authors: ['한강'], year: 2022,
      translated: false } }), shelf: { title: '서재 제목', author: '서재 저자' } });
    expect(withNl.calls.prompts[0]).toContain(`ISBN: ${ISBN}`);
    expect(withNl.calls.prompts[0]).toContain('국립중앙도서관 서지정보');
    expect(withNl.calls.prompts.join('\n')).not.toContain('서재 제목');
    expect(withNl.calls.prompts.join('\n')).not.toContain('2022');
    await resetFirestore();
    const shelfOnly = fakeAi();
    await createDossierFor(ISBN, 'user-a', deps(shelfOnly.ai));
    expect(shelfOnly.calls.prompts[0]).toContain('제목: 채식주의자');
    expect(shelfOnly.calls.prompts[0]).toContain('책 검색으로 고른 한국어판 정보');
  });

  it('자료가 검사에 걸리면 이유를 붙여 한 번 다시 만들고, 또 걸리면 failed(1시간 안에는 다시 안 만듦)', async () => {
    const quoted = { ...content('high'), summary: '영혜는 “나는 이제 고기를 먹지 않을 거야 정말로”라고 말한다.' };
    const fixed = fakeAi({ contents: [quoted, content('high')] });
    expect(await createDossierFor(ISBN, 'user-a', deps(fixed.ai))).toBe('ready');
    expect(fixed.calls.content).toBe(2);
    expect(fixed.calls.prompts.at(-1)).toContain('따옴표 인용');
    await resetFirestore();
    const broken = fakeAi({ contents: [quoted, quoted] });
    expect(await createDossierFor(ISBN, 'user-a', deps(broken.ai))).toBe('failed');
    expect(await createDossierFor(ISBN, 'user-b', deps(fakeAi().ai))).toBe('exists');
    const later = { ...deps(fakeAi().ai), now: () => Date.UTC(2026, 10, 30, 4, 1, 0) };
    expect(await createDossierFor(ISBN, 'user-b', later)).toBe('ready');
  });
});

describe('dossier 검증', () => {
  it('구간 순서·퍼센트 범위·개수·글자 수를 검사한다', () => {
    const ok = content('high');
    expect(() => validateDossier(ok)).not.toThrow();
    expect(() => validateDossier({ ...ok, plotSegments: [...ok.plotSegments].reverse() })).toThrow('순서');
    const over = { ...ok, plotSegments: ok.plotSegments.map((s, i) => ({ ...s, approxStartPercent: i === 4 ? 120 : s.approxStartPercent })) };
    expect(() => validateDossier(over)).toThrow('범위');
    expect(() => validateDossier({ ...ok, plotSegments: ok.plotSegments.slice(0, 3) })).toThrow('개수');
    expect(() => validateDossier({ ...ok, summary: '가'.repeat(2000) })).toThrow('초과');
    expect(() => validateDossier({ ...ok, confidence: 'sure' })).toThrow('confidence');
    expect(() => validateDossier({ ...ok, authorContext: '가'.repeat(1300) })).toThrow('초과');
  });

  it('따옴표로 묶은 긴 인용·이 판보다 늦은 해·알아보기 인물과 다른 인물은 거절한다(짧은 책 제목은 괜찮다)', () => {
    const ok = content('high');
    expect(() => validateDossier({ ...ok, interpretations: ['“이것은 정말로 책 속 문장을 그대로 옮긴 것이다”라는 말'] }))
      .toThrow('따옴표 인용');
    expect(() => validateDossier({ ...ok, authorContext: '『소년이 온다』를 썼다.' })).not.toThrow();
    expect(() => validateDossier({ ...ok, historicalContext: '2031년의 사회 분위기' }, { maxYear: 2022 })).toThrow('늦은 해');
    expect(() => validateDossier(ok, { maxYear: 2022, mainCharacters: ['영혜'] })).not.toThrow();
    expect(() => validateDossier(ok, { mainCharacters: ['싱클레어', '데미안'] })).toThrow('인물 불일치');
  });

  it('partial은 배경만 남긴다', () => {
    const partial = validateDossier(content('high'), { level: 'partial' });
    expect(partial).toMatchObject({ confidence: 'low', summary: '', characters: [], plotSegments: [], spoilers: [] });
    expect(partial.authorContext).toContain('1970년');
  });

  it('intro가 스포일러나 마지막 구간 요약과 많이 겹치면 빈 글로 저장하고, 없어도 된다', () => {
    const ok = { ...content('high'), spoilers: ['마지막에 영혜는 나무가 되고 싶다며 물만 마시게 된다(테스트용)'] };
    expect(validateDossier(ok)).toMatchObject({ intro: ok.intro, introDropped: false });
    expect(validateDossier({ ...ok, intro: '영혜는 결국 나무가 되고 싶다며 물만 마시게 된다.' }))
      .toMatchObject({ intro: '', introDropped: true });
    expect(validateDossier({ ...ok, intro: '앞부분 설정. 구간 5의 흐름이 이어진다.' }).intro).toBe('');
    const { intro: _unused, ...old } = ok;
    expect(validateDossier(old).intro).toBe('');
    expect(introOverlapsEnding('영혜와 가족 이야기', ['영혜는 결국 떠난다'])).toBe(false);
  });

  it('알아보기 확인: 지은이 표기 차이는 같은 사람으로 보고, 번역서인데 한국어 원서라 하면 partial', () => {
    expect(sameAuthor('도스토예프스키', ['표도르 도스토옙스키'])).toBe(true);
    expect(sameAuthor('헤르만 헤세', ['헤르만 헤세 지음'])).toBe(true);
    expect(sameAuthor('김영하', ['한강'])).toBe(false);
    const translated = checkRecognition(recognition('known', { author: '헤르만 헤세', originalLanguage: '한국어', firstPublishedYear: 1919 }),
      ['헤르만 헤세'], { authors: ['헤르만 헤세'], year: 2000, translated: true });
    expect(translated).toMatchObject({ level: 'partial', reasons: ['translation'] });
    expect(checkRecognition('not json', ['한강'], null).level).toBe('unknown');
    expect(checkRecognition(recognition('known', { author: '' }), ['한강'], null)).toMatchObject({ level: 'partial',
      reasons: ['no-author'] });
  });
});
