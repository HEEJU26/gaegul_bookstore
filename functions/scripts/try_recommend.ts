import { randomUUID } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { AiClient, vertexClient } from '../src/ai/gemini';
import { createDossierFor } from '../src/books/dossier';
import { lookupSeoji } from '../src/books/nl_seoji';
import { KakaoSearchInput, searchKakao } from '../src/kakao/search';
import { specialEdition } from '../src/recommend/edition';
import { parseSuggestions } from '../src/recommend/prompts/recommend';
import { recommend, RecommendDeps, RecommendInput, verifySuggestion } from '../src/recommend/service';

// 작성: 2026-12-01 19:05 · 박건준
// 수정: 2026-12-14 00:47 · 박건준
// 목적: 책 추천(recommend)을 실제 모델·실제 카카오로 돌려 결과 표를 남긴다.
//       --signup이면 가입 추천(감정·관심 분야 3조합의 성향 문장·4권)만,
//       --taste면 채식주의자 dossier 하나로 비슷한 장르 1번만,
//       --editions면 AI 없이 특별판만 있는 책의 판본 고르기(13단계)만 본다
//       - Firestore는 에뮬레이터만 쓴다(FIRESTORE_EMULATOR_HOST가 없으면
//         멈춘다). 끝나면 가상 사용자와 만든 dossier를 지운다
//       - 기준 책 3권(채식주의자·데미안·불편한 편의점)과 후보 4권의 dossier를
//         실제 AI로 만들어 dossier 보완(KNN)을 본다
//       - 취향 저격(비슷한 장르 3권 + 같은 작가 1번), 레시피 칩 3조합
//       - AI 제안을 따로 받아 카카오로 다시 확인해 지어낸 책 비율을 센다
//       - 책마다 주제 태그(15c)를 결과 표에 남긴다
//       - 카카오 키는 환경 변수 KAKAO_REST_API_KEY로만 받고 출력하지 않는다
// 실행: functions 폴더에서 KAKAO_REST_API_KEY를 환경 변수로 넣고
//       firebase emulators:exec --only firestore --project demo-gaegulbook
//       "npx tsx scripts/try_recommend.ts --out 결과.json"
// 환경: 이 PC의 ADC, TRY_PROJECT(기본 gaegulbook-app), AI_MODEL_RECOMMEND,
//       AI_MODEL_DOSSIER, AI_MODEL_EMBEDDING

const outIndex = process.argv.indexOf('--out');
const outPath = outIndex >= 0 ? process.argv[outIndex + 1] : null;
const project = process.env.TRY_PROJECT ?? 'gaegulbook-app';
const model = process.env.AI_MODEL_RECOMMEND ?? 'gemini-3.5-flash-lite';
const models = { dossier: process.env.AI_MODEL_DOSSIER ?? 'gemini-3.5-flash-lite',
  embedding: process.env.AI_MODEL_EMBEDDING ?? 'gemini-embedding-001' };
const UID = 'try-recommend-user';
const signupOnly = process.argv.includes('--signup');
const tasteOnly = process.argv.includes('--taste');
const editionsOnly = process.argv.includes('--editions');

/** 특별판만 있는 책(13단계 확인 세트) */
const EDITIONS = [
  { title: '꽃을 보듯 너를 본다', author: '나태주' },
  { title: '불편한 편의점', author: '김호연' },
  { title: '어서 오세요, 휴남동 서점입니다', author: '황보름' },
  { title: '물고기는 존재하지 않는다', author: '룰루 밀러' },
  { title: '채식주의자', author: '한강' },
];

/** 가입 추천 조합(요즘 감정·관심 분야) */
const SIGNUPS = [
  { emotions: ['조금 지쳤어요'], interests: ['에세이', '시'] },
  { emotions: ['새로운 게 궁금해요', '자극이 필요해요'], interests: ['자연과학', '기술/공학'] },
  { emotions: ['외로워요'], interests: ['소설'] },
];

/** 기준 책(서재에 다 읽은 책으로 넣는다) */
const BASES = [
  { id: 'b_veg', isbn: '9788936433598', title: '채식주의자', author: '한강' },
  { id: 'b_demian', isbn: '9788937460449', title: '데미안', author: '헤르만 헤세' },
  { id: 'b_store', isbn: '9791161571188', title: '불편한 편의점', author: '김호연' },
];
/** dossier 보완 후보(서재에는 넣지 않음, ISBN은 카카오로 찾는다) */
const POOL = [
  { title: '소년이 온다', author: '한강' },
  { title: '아몬드', author: '손원평' },
  { title: '수레바퀴 아래서', author: '헤르만 헤세' },
  { title: '달러구트 꿈 백화점', author: '이미예' },
];
/** 레시피 칩 조합 */
const RECIPES = [
  { name: '소설·감성·마음 치유(최근: 채식주의자)', chips: { recentBookIds: ['b_veg'], kinds: ['소설'], moods: ['감성'],
    reasons: ['마음 치유'], length: '보통' } },
  { name: '인문·철학·지식 습득·시야의 확장(최근: 데미안)', chips: { recentBookIds: ['b_demian'], kinds: ['인문·철학'], moods: [],
    reasons: ['지식 습득', '시야의 확장'], length: '보통' } },
  { name: '에세이·힐링·일상·짧게', chips: { recentBookIds: [], kinds: ['에세이'], moods: ['힐링', '일상'], reasons: [],
    length: '짧게' } },
];

/** 한 번 돌린 결과 */
async function runCase(name: string, input: RecommendInput, deps: RecommendDeps, counters: { ai: number; tokens: number;
    kakao: number; suggestions: string[] }) {
  counters.ai = 0; counters.tokens = 0; counters.kakao = 0; counters.suggestions = [];
  const started = Date.now();
  const out = await recommend(UID, randomUUID(), input, deps);
  const seconds = (Date.now() - started) / 1000;
  // 지어낸 책 비율: AI 제안을 카카오로 다시 확인한다(같은 검증 함수)
  const suggestions = counters.suggestions.flatMap((raw) => parseSuggestions(raw, 8));
  const verified = await Promise.all(suggestions.map((s) => verifySuggestion(s, deps)));
  return { name, seconds, aiCalls: counters.ai, tokens: counters.tokens, kakaoCalls: counters.kakao,
    suggested: suggestions.length, notFound: verified.filter((v) => !v).length,
    notFoundTitles: suggestions.filter((_, i) => !verified[i]).map((s) => `${s.title} / ${s.author}`),
    note: out.note, summary: out.summary, books: out.books.map((b) => ({ title: b.title, author: b.author, reason: b.reason, source: b.source,
      verified: !!b.isbn, cover: !!b.thumbnail, seenBefore: b.seenBefore, editionLabel: b.editionLabel ?? null, tags: b.tags })) };
}

/** 실제 추천을 돌리고 결과를 남긴다 */
async function main(): Promise<void> {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    console.error('Firestore 에뮬레이터 안에서만 돈다(firebase emulators:exec ...)');
    process.exit(1);
  }
  const key = process.env.KAKAO_REST_API_KEY ?? '';
  if (!key.trim()) {
    console.error('KAKAO_REST_API_KEY 환경 변수가 필요하다');
    process.exit(1);
  }
  if (getApps().length === 0) initializeApp({ projectId: 'demo-gaegulbook' });
  const db = getFirestore();
  const counters = { ai: 0, tokens: 0, kakao: 0, suggestions: [] as string[] };
  const inner = vertexClient(project);
  const ai: AiClient = { ...inner, json: async (m, p, s) => {
    const r = await inner.json(m, p, s);
    if (m === model) {
      counters.ai++; counters.tokens += r.usage.totalTokens;
      if (!p.includes('[후보]는 이미 정한 책이야')) counters.suggestions.push(r.text);
    }
    return r;
  } };
  const search = async (input: KakaoSearchInput) => { counters.kakao++; return searchKakao(input, key); };
  const deps: RecommendDeps = { ai, model, search, now: () => Date.now() };
  const result: Record<string, unknown> = { model, dossiers: {}, taste: [], recipe: [], signup: [] };
  try {
    if (editionsOnly) {
      // AI 없이 카카오 제목 검색 결과와 고른 판본만 본다
      result.editions = await Promise.all(EDITIONS.map(async (e) => {
        const found = await verifySuggestion({ ...e, reason: '' }, deps);
        const all = await searchKakao({ query: e.title, page: 1, target: 'title' }, key);
        return { ...e, picked: found?.title ?? null, label: found ? specialEdition(found.title)?.label ?? '보통 판본' : null,
          candidates: all.documents.filter((d) => d.authors.some((a) => a.includes(e.author.split(' ')[0])))
            .map((d) => d.title) };
      }));
      return;
    }
    if (signupOnly) {
      await db.doc(`users/${UID}`).set({ nickname: '실제 확인', profile: { gender: '여성', ageBand: '20대' } });
      for (const s of SIGNUPS) {
        (result.signup as unknown[]).push(await runCase(`가입: ${s.emotions.join('·')} / ${s.interests.join('·')}`,
          { mode: 'signup', signup: s, excludeKeys: [] }, deps, counters));
      }
      return;
    }
    await db.doc(`users/${UID}`).set({ nickname: '실제 확인', genres: ['소설', '심리'], topics: ['위로와 공감', '나를 돌아보기'] });
    for (const b of BASES) {
      await db.doc(`users/${UID}/books/${b.id}`).set({ bookId: b.isbn, title: b.title, author: b.author, status: 'completed',
        completedAt: Timestamp.now(), registeredAt: Timestamp.now() });
    }
    // dossier(기준 책 + 후보). 후보는 서재에 넣지 않으므로 서재 값 없이 만든다
    const pool: { isbn: string; title: string; author: string }[] = [];
    for (const p of tasteOnly ? [] : POOL) {
      const found = await verifySuggestion({ ...p, reason: '', tags: [] }, deps);
      const isbn = found?.isbn.split(/\s+/u).find((v) => /^\d{13}$/u.test(v));
      if (isbn) pool.push({ ...p, isbn });
    }
    for (const b of tasteOnly ? [BASES[0]] : [...BASES, ...pool]) {
      const status = await createDossierFor(b.isbn, UID, { ai: inner, seoji: (isbn) => lookupSeoji(isbn, process.env.NL_CERT_KEY),
        models, shelf: { title: b.title, author: b.author }, now: () => Date.now(), dailyLimit: 5000 });
      const d = await db.doc(`bookDossiers/${b.isbn}`).get();
      (result.dossiers as Record<string, unknown>)[b.title] = { status, confidence: d.get('confidence'), intro: !!d.get('intro') };
    }
    for (const b of tasteOnly ? [BASES[0]] : BASES) {
      (result.taste as unknown[]).push(await runCase(`비슷한 장르: ${b.title}`,
        { mode: 'taste', tab: 'similar', baseBookId: b.id, excludeKeys: [] }, deps, counters));
    }
    if (tasteOnly) return;
    (result.taste as unknown[]).push(await runCase('같은 작가: 채식주의자',
      { mode: 'taste', tab: 'sameAuthor', baseBookId: 'b_veg', excludeKeys: [] }, deps, counters));
    for (const r of RECIPES) {
      (result.recipe as unknown[]).push(await runCase(`레시피: ${r.name}`, { mode: 'recipe', chips: r.chips, excludeKeys: [] },
        deps, counters));
    }
  } finally {
    await db.recursiveDelete(db.doc(`users/${UID}`));
    await db.recursiveDelete(db.collection('bookDossiers'));
    const text = JSON.stringify(result, null, 2);
    if (outPath) writeFileSync(outPath, text, 'utf8');
    else console.log(text);
  }
}

void main();
