import { FieldValue, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AiClient } from '../../src/ai/gemini';
import { KakaoBook, KakaoSearchInput } from '../../src/kakao/search';
import { RECOMMEND_CONFIG } from '../../src/recommend/config';
import { validateRecommend } from '../../src/recommend/callables';
import { recommend, RecommendDeps, RecommendInput } from '../../src/recommend/service';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-12-01 15:15 · 박건준
// 수정: 2026-12-14 00:47 · 박건준
// 목적: 책 추천(recommend)을 확인한다. 지어낸 책 버림, 책장·읽음·제외·"이 책
//       말고" 거르기, 3권 미만 재요청, dossier 보완 최대 2권, 카카오 소개가
//       AI 입력에 없음, 같은 작가 탭 AI 미사용, seenBefore, 같은 requestId,
//       가입 추천(성향 문장·3권·실패 때 규칙 문장, 성별·연령대가 AI 입력에
//       없음), 주제 태그(AI 태그·인물 이름 거르기·dossier themes·이력,
//       15c). 카카오와 AI는 가짜다. 책 정보는 테스트용이다.

const UID = 'user-recommend';
const BASE_ISBN = '9788936433598';

/** 가짜 카카오 책 한 권(소개에 표시가 있어 AI 입력에 들어가면 잡힌다) */
const kb = (title: string, author: string, isbn: string, extra: Partial<KakaoBook> = {}): KakaoBook => ({
  title, authors: author.split(',').map((a) => a.trim()), publisher: '출판사', isbn: `0000000000 ${isbn}`,
  thumbnail: `https://img/${isbn}.jpg`, contents: `KAKAO_CONTENTS_${isbn}`, url: `https://book/${isbn}`, ...extra });

const CATALOG: KakaoBook[] = [
  kb('채식주의자', '한강', BASE_ISBN),
  kb('소년이 온다', '한강', '9788936434120'),
  kb('흰', '한강', '9788954651134'),
  kb('흰 (리커버 특별판)', '한강', '9788954699999'),
  kb('작별하지 않는다', '한강', '9788954682152'),
  kb('외국 소설', '외국 작가, 한강', '9788900000017'), // 번역자 한강(지은이 아님)
  kb('아몬드', '손원평', '9788936456788'),
  kb('82년생 김지영', '조남주', '9788937473135'),
  kb('불편한 편의점', '김호연', '9791161571188'),
  kb('파친코', '이민진', '9788932473901'),
  kb('달러구트 꿈 백화점', '이미예', '9791165341909'),
  kb('데미안', '헤르만 헤세', '9788937460449'),
  kb('모비 딕', '허먼 멜빌', '9788900000024'),
];

/** 가짜 카카오 검색(제목은 앞부분 일치, ISBN, 인물은 저자 포함) */
function fakeSearch(calls: KakaoSearchInput[] = []) {
  return async (input: KakaoSearchInput) => {
    calls.push(input);
    const documents = CATALOG.filter((b) => input.target === 'isbn' ? b.isbn.includes(input.query)
      : input.target === 'person' ? b.authors.some((a) => a.includes(input.query))
      : b.title.startsWith(input.query));
    return { documents, meta: { is_end: true, total_count: documents.length } };
  };
}

/** 가짜 AI. rounds[n]은 n번째 추천 호출이 돌려줄 책(제목·저자·태그), summary는 가입 추천 성향 문장 */
function fakeAi(rounds: [string, string, string[]?][][], summary?: string) {
  const prompts: string[] = [];
  const usage = { promptTokens: 1, outputTokens: 1, totalTokens: 2 };
  let n = 0;
  const ai: AiClient = {
    searchText: async () => { throw new Error('안 씀'); },
    embed: async () => [],
    json: async (_m, prompt) => {
      prompts.push(prompt);
      if (prompt.includes('[후보]는 이미 정한 책이야')) {
        const ids = [...prompt.matchAll(/"id":"(\d{13})"/gu)].map((m) => m[1]);
        return { text: JSON.stringify({ reasons: ids.map((id) => ({ id, reason: `비슷한 주제의 책이야 ${id}` })) }), sources: [], usage };
      }
      const books = (rounds[n++] ?? []).map(([title, author, tags]) => ({ title, author, reason: `${title}을(를) 추천해`,
        ...(tags ? { tags } : {}) }));
      return { text: JSON.stringify({ books, ...(summary === undefined ? {} : { summary }) }), sources: [], usage };
    },
  };
  return { ai, prompts, calls: () => n };
}

const deps = (ai: AiClient, search = fakeSearch()): RecommendDeps =>
  ({ ai, model: 'recommend-model', search, now: () => Date.now(), config: RECOMMEND_CONFIG });
const taste = (tab: 'sameAuthor' | 'similar', excludeKeys: string[] = []): RecommendInput =>
  ({ mode: 'taste', tab, baseBookId: 'b_veg', excludeKeys });
let seq = 0;
const rid = () => `00000000-0000-4000-8000-${String(++seq).padStart(12, '0')}`;

/** 1536차원 벡터(첫 축 + 둘째 축을 tilt만큼 비튼 값) */
const vec = (tilt: number) => { const v = Array.from({ length: 1536 }, () => 0); v[0] = 1; v[1] = tilt; return v; };

describe('책 추천', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => {
    await resetFirestore();
    const db = getFirestore();
    // 성별·연령대(profile)는 AI 입력에 들어가면 안 된다(가입 추천 테스트가 확인한다)
    await db.doc(`users/${UID}`).set({ nickname: '테스트', taste: { emotions: ['편안해요'], interests: ['소설'] },
      profile: { gender: 'PROFILE_GENDER', ageBand: 'PROFILE_AGE' } });
    await db.doc(`users/${UID}/books/b_veg`).set({ bookId: BASE_ISBN, title: '채식주의자', author: '한강', status: 'completed',
      contents: 'SHELF_KAKAO_CONTENTS' });
  });

  it('AI가 지어낸 책(카카오에 없는 책)은 버리고, 카카오 소개는 AI 입력에 넣지 않는다', async () => {
    const { ai, prompts } = fakeAi([[['아몬드', '손원평'], ['없는 책 제목', '지어낸 작가'], ['82년생 김지영', '조남주'],
      ['불편한 편의점', '김호연']]]);
    const out = await recommend(UID, rid(), taste('similar'), deps(ai));
    expect(out.books.map((b) => b.title)).toEqual(['아몬드', '82년생 김지영', '불편한 편의점']);
    expect(out.books[0]).toMatchObject({ bookKey: '9788936456788', source: 'ai', thumbnail: 'https://img/9788936456788.jpg',
      contents: 'KAKAO_CONTENTS_9788936456788' }); // 화면 표시에는 돌려준다
    const all = prompts.join('\n');
    expect(all).toContain('채식주의자');
    expect(all).not.toContain('KAKAO_CONTENTS');
    expect(all).not.toContain('SHELF_KAKAO_CONTENTS');
    const history = await readDoc(`users/${UID}/recommendations/${out.id}`);
    expect(history).toMatchObject({ mode: 'taste', status: 'done', input: { baseBookId: 'b_veg', tab: 'similar' } });
    expect(history?.results[0]).toEqual({ bookKey: '9788936456788', title: '아몬드', author: '손원평', reason: '아몬드을(를) 추천해',
      source: 'ai', seenBefore: false, tags: [] });
    expect(JSON.stringify(history)).not.toContain('KAKAO_CONTENTS'); // 카카오 응답은 저장하지 않는다
  });

  it('책장·"이 책 말고"·이번 화면에서 본 책·판본 차이를 거른다', async () => {
    const db = getFirestore();
    await db.doc(`users/${UID}/books/b_almond`).set({ bookId: '9788936456788', title: '아몬드', author: '손원평', status: 'reading' });
    await db.doc(`users/${UID}/recommendationBlocks/9788937473135`).set({ title: '82년생 김지영', author: '조남주' });
    const { ai } = fakeAi([[['아몬드', '손원평'], ['82년생 김지영', '조남주'], ['불편한 편의점', '김호연'], ['파친코', '이민진'],
      ['흰 (리커버 특별판)', '한강'], ['달러구트 꿈 백화점', '이미예']]]);
    const out = await recommend(UID, rid(), taste('similar', ['9791161571188']), deps(ai));
    expect(out.books.map((b) => b.title)).toEqual(['파친코', '달러구트 꿈 백화점']);
  });

  it('비슷한 장르 탭은 기준 책 작가의 책을 빼고(같은 작가 탭이 맡는다), 레시피는 빼지 않는다', async () => {
    const { ai } = fakeAi([[['소년이 온다', '한강'], ['아몬드', '손원평'], ['파친코', '이민진'], ['불편한 편의점', '김호연']]]);
    const out = await recommend(UID, rid(), taste('similar'), deps(ai));
    expect(out.books.map((b) => b.title)).toEqual(['아몬드', '파친코', '불편한 편의점']);
    const recipe = fakeAi([[['소년이 온다', '한강'], ['아몬드', '손원평'], ['파친코', '이민진']]]);
    const out2 = await recommend(UID, rid(), { mode: 'recipe', excludeKeys: [], chips: { recentBookIds: ['b_veg'], kinds: ['소설'],
      moods: [], reasons: ['마음 치유'], length: '보통' } }, deps(recipe.ai));
    expect(out2.books.map((b) => b.title)).toContain('소년이 온다');
  });

  it('거른 뒤 3권 미만이면 앞 결과를 제외에 넣어 AI를 한 번 더 부른다', async () => {
    const { ai, prompts, calls } = fakeAi([[['아몬드', '손원평'], ['없는 책', '없는 작가']],
      [['파친코', '이민진'], ['불편한 편의점', '김호연']]]);
    const out = await recommend(UID, rid(), taste('similar'), deps(ai));
    expect(calls()).toBe(2);
    expect(prompts[1]).toContain('없는 책');
    expect(out.books.map((b) => b.title)).toEqual(['아몬드', '파친코', '불편한 편의점']);
  });

  it('dossier 벡터 검색으로 거르기를 통과한 비슷한 책을 최대 2권 붙인다(ready·high·medium·임계값·기준 작가 제외)', async () => {
    const db = getFirestore();
    const dossier = (isbn: string, title: string, author: string, tilt: number, extra: Record<string, unknown> = {}) =>
      db.doc(`bookDossiers/${isbn}`).set({ status: 'ready', confidence: 'high', title, authors: [author], intro: `${title} 소개`,
        themes: ['상처'], moods: ['서늘함'], embedding: FieldValue.vector(vec(tilt)), ...extra });
    await dossier(BASE_ISBN, '채식주의자', '한강', 0);
    await dossier('9788936434120', '소년이 온다', '한강', 0.01); // 기준 책 작가라 비슷한 장르 탭에서 뺀다
    await dossier('9788932473901', '파친코', '이민진', 0.05);
    await dossier('9788937460449', '데미안', '헤르만 헤세', 0.1);
    await dossier('9788900000024', '모비 딕', '허먼 멜빌', 0.15);
    await dossier('9791165341909', '달러구트 꿈 백화점', '이미예', 0.02, { confidence: 'low' });
    await dossier('9788900000031', '먼 책', '먼 작가', 5); // 유사도 낮음
    const { ai } = fakeAi([[['아몬드', '손원평'], ['82년생 김지영', '조남주'], ['불편한 편의점', '김호연']]]);
    const out = await recommend(UID, rid(), taste('similar'), deps(ai));
    const knn = out.books.filter((b) => b.source === 'knn');
    expect(knn.map((b) => b.title)).toEqual(['파친코', '데미안']);
    expect(knn[0].reason).toContain('비슷한 주제의 책이야');
    expect(out.books.length).toBe(5);
  });

  it('같은 작가 탭은 AI 없이 카카오 저자 검색으로 만들고, 번역자·특별판·기준 책을 뺀다', async () => {
    const ai: AiClient = { searchText: async () => { throw new Error('안 씀'); }, embed: async () => [],
      json: async () => { throw new Error('같은 작가 탭은 AI를 부르지 않는다'); } };
    const calls: KakaoSearchInput[] = [];
    const out = await recommend(UID, rid(), taste('sameAuthor'), deps(ai, fakeSearch(calls)));
    expect(out.books.map((b) => b.title)).toEqual(['소년이 온다', '흰', '작별하지 않는다']);
    expect(out.books.every((b) => b.source === 'author')).toBe(true);
    expect(calls[0]).toMatchObject({ query: '한강', target: 'person' });
  });

  it('최근 30일 안에 추천했던 책은 seenBefore로 표시한다', async () => {
    const db = getFirestore();
    await db.doc(`users/${UID}/recommendations/old`).set({ status: 'done', createdAt: Timestamp.fromMillis(Date.now() - 5 * 86400_000),
      results: [{ bookKey: '9788932473901', title: '파친코', author: '이민진' }] });
    await db.doc(`users/${UID}/recommendations/older`).set({ status: 'done', createdAt: Timestamp.fromMillis(Date.now() - 40 * 86400_000),
      results: [{ bookKey: '9788936456788', title: '아몬드', author: '손원평' }] });
    const { ai } = fakeAi([[['파친코', '이민진'], ['아몬드', '손원평'], ['불편한 편의점', '김호연']]]);
    const out = await recommend(UID, rid(), taste('similar'), deps(ai));
    expect(Object.fromEntries(out.books.map((b) => [b.title, b.seenBefore]))).toEqual({ 파친코: true, 아몬드: false, '불편한 편의점': false });
  });

  it('같은 requestId로 다시 부르면 AI를 부르지 않고 이력의 ISBN으로 같은 책을 돌려준다', async () => {
    const { ai, calls } = fakeAi([[['아몬드', '손원평'], ['파친코', '이민진'], ['불편한 편의점', '김호연']]]);
    const id = rid();
    const first = await recommend(UID, id, taste('similar'), deps(ai));
    const again = await recommend(UID, id, taste('similar'), deps(ai));
    expect(calls()).toBe(1);
    expect(again.books.map((b) => [b.title, b.thumbnail, b.reason])).toEqual(first.books.map((b) => [b.title, b.thumbnail, b.reason]));
  });

  it('레시피는 칩과 최근 읽은 책(제목·저자)만 AI에 넣는다', async () => {
    const { ai, prompts } = fakeAi([[['아몬드', '손원평'], ['파친코', '이민진'], ['불편한 편의점', '김호연']]]);
    const out = await recommend(UID, rid(), { mode: 'recipe', excludeKeys: [],
      chips: { recentBookIds: ['b_veg'], kinds: ['소설'], moods: ['감성'], reasons: ['마음 치유'], length: '보통' } }, deps(ai));
    expect(out.books).toHaveLength(3);
    expect(prompts[0]).toContain('"kinds":["소설"]');
    expect(prompts[0]).toContain('"최근 읽은 책":[{"title":"채식주의자","author":"한강"}]');
    expect(prompts[0]).not.toContain('KAKAO_CONTENTS');
  });

  it('AI 태그를 정리해 붙이고, 기준 책·추천 책 dossier 인물 이름이 든 태그는 버리며 이력에도 같은 값을 둔다(15c)', async () => {
    const db = getFirestore();
    await db.doc(`bookDossiers/${BASE_ISBN}`).set({ status: 'ready', confidence: 'high', title: '채식주의자', authors: ['한강'],
      themes: ['폭력'], moods: [], characters: [{ name: '김영혜', role: '주인공', description: '' }] });
    await db.doc('bookDossiers/9788936456788').set({ status: 'ready', confidence: 'high', title: '아몬드', authors: ['손원평'],
      themes: ['공감'], moods: [], characters: [{ name: '선윤재', role: '주인공', description: '' }] });
    const { ai } = fakeAi([[['아몬드', '손원평', ['#공감', '윤재의 성장', '성장', '감정']],
      ['파친코', '이민진', ['김영혜', '가족', '이주의 역사']], ['불편한 편의점', '김호연']]]);
    const id = rid();
    const out = await recommend(UID, id, taste('similar'), deps(ai));
    expect(Object.fromEntries(out.books.map((b) => [b.title, b.tags])))
      .toEqual({ 아몬드: ['공감', '성장', '감정'], 파친코: ['가족', '이주의 역사'], '불편한 편의점': [] });
    const history = await readDoc(`users/${UID}/recommendations/${out.id}`);
    expect(history?.results.map((r: { tags: string[] }) => r.tags)).toEqual([['공감', '성장', '감정'], ['가족', '이주의 역사'], []]);
    const again = await recommend(UID, id, taste('similar'), deps(ai)); // 같은 요청은 이력의 태그
    expect(again.books.map((b) => b.tags)).toEqual(out.books.map((b) => b.tags));
  });

  it('dossier 보완 책과 같은 작가 책은 dossier themes 앞쪽을 태그로 쓰고, dossier가 없으면 빈 목록이다(15c)', async () => {
    const db = getFirestore();
    await db.doc(`bookDossiers/${BASE_ISBN}`).set({ status: 'ready', confidence: 'high', title: '채식주의자', authors: ['한강'],
      intro: '소개', themes: ['폭력'], moods: [], embedding: FieldValue.vector(vec(0)) });
    await db.doc('bookDossiers/9788932473901').set({ status: 'ready', confidence: 'high', title: '파친코', authors: ['이민진'],
      intro: '파친코 소개', themes: ['가족', '이주민의 삶과 정체성', '생존', '역사', '사랑'], moods: [],
      characters: [{ name: '선자', role: '주인공', description: '' }], embedding: FieldValue.vector(vec(0.05)) });
    await db.doc('bookDossiers/9788954651134').set({ status: 'ready', confidence: 'high', title: '흰', authors: ['한강'],
      themes: ['애도', '흰 것들', '삶과 죽음'], moods: [] });
    const { ai } = fakeAi([[['아몬드', '손원평'], ['82년생 김지영', '조남주'], ['불편한 편의점', '김호연']]]);
    const out = await recommend(UID, rid(), taste('similar'), deps(ai));
    expect(out.books.find((b) => b.source === 'knn')).toMatchObject({ title: '파친코', tags: ['가족', '생존', '역사'] });
    const noAi: AiClient = { searchText: async () => { throw new Error('안 씀'); }, embed: async () => [],
      json: async () => { throw new Error('같은 작가 탭은 AI를 부르지 않는다'); } };
    const same = await recommend(UID, rid(), taste('sameAuthor'), deps(noAi));
    expect(Object.fromEntries(same.books.map((b) => [b.title, b.tags])))
      .toEqual({ '소년이 온다': [], 흰: ['애도', '흰 것들', '삶과 죽음'], '작별하지 않는다': [] });
  });

  it('태그가 없던 옛 이력(15c 전)은 빈 태그로 돌려준다', async () => {
    const db = getFirestore();
    const id = rid();
    await db.doc(`users/${UID}/recommendations/${id}`).set({ mode: 'taste', status: 'done', input: { tab: 'similar' },
      results: [{ bookKey: '9788936456788', title: '아몬드', author: '손원평', reason: '이유', source: 'ai', seenBefore: false }] });
    const { ai, calls } = fakeAi([]);
    const out = await recommend(UID, id, taste('similar'), deps(ai));
    expect(calls()).toBe(0);
    expect(out.books[0]).toMatchObject({ title: '아몬드', tags: [] });
  });

  it('입력 검사: 방식·탭·책 종류 칩', () => {
    expect(() => validateRecommend({ mode: 'other' })).toThrow();
    expect(() => validateRecommend({ mode: 'taste', tab: 'x', baseBookId: 'b' })).toThrow();
    expect(() => validateRecommend({ mode: 'recipe', chips: { kinds: [] } })).toThrow('책 종류');
    expect(validateRecommend({ mode: 'taste', tab: 'similar', base: { title: '데미안', author: '헤세', isbn: '9788937460449' } }))
      .toMatchObject({ base: { title: '데미안', isbn: '9788937460449' } });
    expect(() => validateRecommend({ mode: 'signup' })).toThrow('요즘 감정');
    expect(() => validateRecommend({ mode: 'signup', signup: { emotions: Array(10).fill('행복해요') } })).toThrow();
    expect(() => validateRecommend({ mode: 'signup', signup: { interests: ['시', 3] } })).toThrow('관심 분야');
    expect(validateRecommend({ mode: 'signup', signup: { emotions: ['외로워요'], interests: ['시'] } }))
      .toMatchObject({ mode: 'signup', signup: { emotions: ['외로워요'], interests: ['시'] } });
  });

  it('가입 추천은 고른 감정·관심 분야로 성향 문장과 4권을 만들고, 성별·연령대는 AI에 넣지 않는다', async () => {
    const summary = "당신은 '누군가와 이야기를 나누고 싶은 마음'을 가지고 있어요.";
    const { ai, prompts } = fakeAi([[['아몬드', '손원평'], ['파친코', '이민진'], ['불편한 편의점', '김호연'], ['데미안', '헤르만 헤세'],
      ['82년생 김지영', '조남주']]], summary);
    const out = await recommend(UID, rid(), { mode: 'signup', excludeKeys: [],
      signup: { emotions: ['외로워요'], interests: ['소설', '에세이'] } }, deps(ai));
    expect(out.summary).toBe(summary);
    expect(out.books.map((b) => b.title)).toEqual(['아몬드', '파친코', '불편한 편의점', '데미안']);
    expect(prompts[0]).toContain('"emotions":["외로워요"]');
    expect(prompts[0]).toContain('summary');
    for (const p of prompts) {
      expect(p).not.toContain('PROFILE_GENDER');
      expect(p).not.toContain('PROFILE_AGE');
    }
    const history = await readDoc(`users/${UID}/recommendations/${out.id}`);
    expect(history).toMatchObject({ mode: 'signup', summary, input: { signup: { emotions: ['외로워요'] } } });
    expect(history?.results).toHaveLength(4);
  });

  it('가입 추천이 4권 미만이면 한 번 더 부르고, 성향 문장이 틀리면 규칙 문장을 쓴다', async () => {
    const { ai, calls } = fakeAi([[['아몬드', '손원평'], ['없는 책 제목', '지어낸 작가'], ['파친코', '이민진'],
      ['불편한 편의점', '김호연']], [['데미안', '헤르만 헤세']]], '어떤 책 좋아해?');
    const out = await recommend(UID, rid(), { mode: 'signup', excludeKeys: [],
      signup: { emotions: ['조금 지쳤어요'], interests: ['에세이'] } }, deps(ai));
    expect(calls()).toBe(2);
    expect(out.books.map((b) => b.title)).toEqual(['아몬드', '파친코', '불편한 편의점', '데미안']);
    expect(out.summary).toBe("당신은 '지쳤지만, 다시 힘내고 싶은 마음'을 가지고 있어요. 에세이 책에서 그 마음을 채워 봐요.");
  });
});
