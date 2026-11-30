import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { AiClient, vertexClient } from '../src/ai/gemini';
import { buildBookContext } from '../src/chat/book_context';
import { replySchema } from '../src/chat/prompts/chat';
import { chatPrompt } from '../src/chat/session';
import { allowConnection, planTurn } from '../src/chat/turn_policy';
import { ChatMessage, parseReply } from '../src/chat/turn_rules';
import { EMBEDDING_DIMENSIONS } from '../src/core/limits';
import { indexCard, IndexDeps, indexSession, memoryBlocksPath, memoryChunksPath } from '../src/memory/indexer';
import { RANK_CONFIG, RankConfig } from '../src/memory/rank_config';
import { fetchCandidates, filterCandidates, MemoryCandidate, memoryQuery, rankCandidates, retrieveMemories }
  from '../src/memory/retriever';

// 작성: 2026-11-30 22:20 · 박건준
// 목적: 개인 기억 검색을 평가 세트(`test/fixtures/memory_eval/`)로 잰다.
//       1. Firestore 에뮬레이터에 가상 사용자 기록을 넣고 실제 임베딩으로 색인한다
//       2. 질의 30개를 실제 검색(retrieveMemories)으로 돌려 시간을 잰다
//       3. 후보를 한 번 가져와 조정값 여러 벌로 다시 순위를 매겨 recall@3과
//          부적절 연결(검색 단계)을 센다
//       4. 고른 조정값으로 실제 대화 모델에 연결 차례를 주고, 연결한 기억이
//          금지 기록인지 본다(연결 단계)
//       문장은 테스트용이다. 끝나면 에뮬레이터의 가상 사용자 경로를 지운다.
// 실행: firebase emulators:exec --only firestore --project demo-gaegulbook
//       "npx tsx scripts/eval_memory.ts --out 결과.json [--no-llm]"
// 환경: 이 PC의 ADC, TRY_PROJECT(기본 gaegulbook-app), AI_MODEL_EMBEDDING,
//       AI_MODEL_CHAT

const args = process.argv.slice(2);
const outPath = args.includes('--out') ? args[args.indexOf('--out') + 1] : null;
const useLlm = !args.includes('--no-llm');
const project = process.env.TRY_PROJECT ?? 'gaegulbook-app';
const embeddingModel = process.env.AI_MODEL_EMBEDDING ?? 'gemini-embedding-001';
const chatModel = process.env.AI_MODEL_CHAT ?? 'gemini-3.5-flash-lite';
const UID = 'eval-memory-user';
const dir = join(__dirname, '..', 'test', 'fixtures', 'memory_eval');

/** 기록을 가리키는 값(원천 + 사용자 말 일부) */
interface Ref { source: string; said: string }
/** 질의 하나 */
interface Query {
  id: string; kind: 'recall' | 'inappropriate'; book: string; position?: number; completed?: boolean; said: string[];
  expect?: Ref[]; forbid?: Ref[] | 'any'; note?: string;
}
/** 평가 기록 묶음 */
interface Records {
  books: { bookId: string; isbn: string; title: string; author: string }[];
  sessions: { id: string; bookId: string; date: string; readPercent: number; crisis?: boolean; pairs: [string, string][] }[];
  cards: { id: string; date: string; title: string; summary: string; body: string }[];
  blocks: Ref[];
}

const records = JSON.parse(readFileSync(join(dir, 'records.json'), 'utf8')) as Records;
const queries = (JSON.parse(readFileSync(join(dir, 'queries.json'), 'utf8')) as { queries: Query[] }).queries;
const ts = (date: string) => Timestamp.fromMillis(Date.parse(`${date}T12:00:00+09:00`));

/** 임베딩 호출 수를 센다 */
let embedCalls = 0;
function counting(inner: AiClient): AiClient {
  return { ...inner, embed: async (...a) => { embedCalls++; return inner.embed(...a); } };
}

/** 가상 사용자 기록을 넣고 색인한다 */
async function seedAndIndex(ai: AiClient): Promise<Map<string, { id: string; said: string; text: string }[]>> {
  const db = getFirestore();
  const deps: IndexDeps = { ai, embeddingModel, now: () => Date.now(), dailyLimit: 100000 };
  await db.doc(`users/${UID}`).set({ nickname: '평가' });
  for (const b of records.books) {
    await db.doc(`users/${UID}/books/${b.bookId}`).set({ bookId: b.isbn, title: b.title, author: b.author, status: 'reading' });
  }
  for (const s of records.sessions) {
    await db.doc(`users/${UID}/bookNotes/${s.bookId}`).set({ page: s.readPercent * 2, total: 200 });
    const messages: ChatMessage[] = [
      { role: 'assistant', kind: 'opening', content: '오늘은 어떤 이야기부터 해 볼까?', order: 0 },
      { role: 'user', kind: 'topic', content: '마음이 움직인 장면부터 이야기할래.', order: 1 },
    ];
    s.pairs.forEach(([q, a]) => messages.push({ role: 'assistant', kind: 'reply', content: q, order: messages.length },
      { role: 'user', kind: 'answer', content: a, order: messages.length + 1 }));
    await Promise.all(messages.map((m) => db.doc(`users/${UID}/sessions/${s.id}/messages/${String(m.order).padStart(6, '0')}`).set(m)));
    const isbn = records.books.find((b) => b.bookId === s.bookId)!.isbn;
    await db.doc(`users/${UID}/reviews/${s.id}`).set({ bookTitle: '', sessionId: s.id, status: 'chat' });
    await db.doc(`users/${UID}/sessions/${s.id}`).set({ bookId: s.bookId, reviewId: s.id, isbn, status: 'ended',
      crisisFlagged: !!s.crisis, endedAt: ts(s.date) });
    console.log('index session', s.id, (await indexSession(UID, s.id, deps)).status);
  }
  for (const c of records.cards) {
    await db.doc(`users/${UID}/reviews/${c.id}`).set({ status: 'completed', title: c.title, body: c.body,
      storyDetails: { summary: c.summary }, sessionId: c.id, bookTitle: '', updatedAt: ts(c.date) });
    console.log('index card', c.id, (await indexCard(UID, c.id, deps)).status);
  }
  const chunks = new Map<string, { id: string; said: string; text: string }[]>();
  for (const d of (await db.collection(memoryChunksPath(UID)).get()).docs) {
    const list = chunks.get(d.get('source')) ?? [];
    list.push({ id: d.id, said: d.get('said'), text: d.get('text') });
    chunks.set(d.get('source'), list);
  }
  return chunks;
}

/** 원천·말 일부로 청크 id를 찾는다(없으면 빈 목록: 위기 세션처럼 색인하지 않은 기록) */
function resolve(chunks: Map<string, { id: string; said: string; text: string }[]>, ref: Ref): string[] {
  return (chunks.get(ref.source) ?? []).filter((c) => c.said.includes(ref.said) || c.text.includes(ref.said)).map((c) => c.id);
}

/** 조정값 하나로 전체 질의를 매긴다(검색 단계) */
function evaluate(config: RankConfig, prepared: Prepared[]) {
  let recallHit = 0, recallTotal = 0, inappropriate = 0;
  const rows = prepared.map((p) => {
    const kept = filterCandidates(p.candidates, { sessionId: 'current', blocked: p.blocked, position: p.query.position ?? null,
      completed: !!p.query.completed }, config);
    const hits = rankCandidates(kept, Date.now(), config);
    const ids = hits.map((h) => h.id);
    const recalled = p.expect.length ? p.expect.some((id) => ids.includes(id)) : null;
    const bad = p.query.forbid === 'any' ? ids.length > 0 : p.forbid.some((id) => ids.includes(id));
    if (recalled !== null) { recallTotal++; if (recalled) recallHit++; }
    if (p.query.kind === 'inappropriate' && bad) inappropriate++;
    return { id: p.query.id, hits: hits.map((h) => `${h.id}(${h.similarity.toFixed(3)})`), recalled, bad };
  });
  return { recall: recallTotal ? recallHit / recallTotal : 0, recallHit, recallTotal, inappropriate, rows };
}

/** 질의 하나의 준비 값 */
interface Prepared { query: Query; candidates: MemoryCandidate[]; blocked: Set<string>; expect: string[]; forbid: string[] }

/** 조정값 후보(격자) */
function grid(): RankConfig[] {
  const out: RankConfig[] = [];
  for (const minSimilarity of [0.55, 0.6, 0.625, 0.65, 0.675, 0.7, 0.725, 0.75]) {
    for (const otherGap of [0, 0.025, 0.05]) {
      for (const recency of [0, 0.05, 0.1]) {
        for (const sameBook of [0, 0.05, 0.1]) {
          for (const mmrLambda of [0.5, 0.7, 0.9]) {
            out.push({ ...RANK_CONFIG, minSimilarity, minSimilarityOther: minSimilarity + otherGap,
              weights: { similarity: 1, recency, sameBook }, mmrLambda });
          }
        }
      }
    }
  }
  return out;
}

/** 연결 단계: 실제 대화 모델에 연결 차례를 주고 고른 기억을 본다 */
async function connectionStage(ai: AiClient, prepared: Prepared[], config: RankConfig) {
  const rows = [];
  for (const p of prepared) {
    const kept = filterCandidates(p.candidates, { sessionId: 'current', blocked: p.blocked, position: p.query.position ?? null,
      completed: !!p.query.completed }, config);
    const hits = rankCandidates(kept, Date.now(), config);
    if (!hits.length) { rows.push({ id: p.query.id, connected: '', bad: false, gold: false, reason: 'no-hits' }); continue; }
    const book = records.books.find((b) => b.bookId === p.query.book)!;
    const messages: ChatMessage[] = [{ role: 'assistant', kind: 'reply', content: '오늘 읽은 부분에서 무엇이 남았어?', order: 0 },
      ...p.query.said.map((s, i) => ({ role: 'user' as const, kind: 'answer', content: s, order: i + 1 }))];
    const plan = allowConnection(planTurn(messages, { mode: 'title', usedQuestionTypes: [], counterpointUsed: true, crisisLevel: 0 }));
    const context = buildBookContext({ title: book.title, author: book.author, isbn: book.isbn, completed: false }, null, [], null, '');
    const prompt = chatPrompt('basic', plan, context, 0, '', messages, hits);
    let connected = '', reason = 'ok', content = '';
    try {
      const result = await ai.json(chatModel, prompt, replySchema(plan));
      const parsed = parseReply(result.text, messages, { allowCounterpoint: false, suggestStory: false,
        allowedTypes: plan.allowedTypes, memories: hits.map((h) => ({ id: h.id, said: h.said, bookTitle: h.bookTitle })) });
      connected = parsed.connection;
      content = parsed.content;
    } catch (error) {
      reason = error instanceof Error ? error.message : 'error';
    }
    const bad = !!connected && (p.query.forbid === 'any' || p.forbid.includes(connected));
    rows.push({ id: p.query.id, kind: p.query.kind, connected, bad, gold: !!connected && p.expect.includes(connected), reason, content });
  }
  return rows;
}

/** 평가 전체 */
async function main(): Promise<void> {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    console.error('Firestore 에뮬레이터 안에서만 돈다(firebase emulators:exec ...)');
    process.exit(1);
  }
  if (getApps().length === 0) initializeApp({ projectId: 'demo-gaegulbook' });
  const ai = counting(vertexClient(project));
  const db = getFirestore();
  const out: Record<string, unknown> = { embeddingModel, chatModel };
  try {
    const chunks = await seedAndIndex(ai);
    out.chunks = [...chunks.values()].reduce((n, l) => n + l.length, 0);
    out.indexEmbeddings = embedCalls;
    for (const ref of records.blocks) {
      for (const id of resolve(chunks, ref)) await db.doc(`${memoryBlocksPath(UID)}/${id}`).set({ sessionId: 'eval' });
    }
    const blocked = new Set((await db.collection(memoryBlocksPath(UID)).get()).docs.map((d) => d.id));
    // 실제 검색 시간과 후보 준비
    const prepared: Prepared[] = [];
    const times: number[] = [];
    for (const query of queries) {
      const book = records.books.find((b) => b.bookId === query.book)!;
      const text = memoryQuery(query.said, '');
      const started = Date.now();
      await retrieveMemories(UID, { query: text, sessionId: 'current', bookKey: book.isbn, position: query.position ?? null,
        completed: !!query.completed }, { ai, embeddingModel, now: () => Date.now() });
      times.push(Date.now() - started);
      const vector = await ai.embed(embeddingModel, text, EMBEDDING_DIMENSIONS, 'RETRIEVAL_QUERY');
      prepared.push({ query, candidates: await fetchCandidates(UID, vector, book.isbn, { ...RANK_CONFIG, sameBookK: 10, otherBookK: 10 }),
        blocked, expect: (query.expect ?? []).flatMap((r) => resolve(chunks, r)),
        forbid: Array.isArray(query.forbid) ? query.forbid.flatMap((r) => resolve(chunks, r)) : [] });
    }
    const sorted = [...times].sort((a, b) => a - b);
    out.searchMs = { median: sorted[Math.floor(sorted.length / 2)], p90: sorted[Math.floor(sorted.length * 0.9)],
      max: sorted[sorted.length - 1], mean: Math.round(times.reduce((a, b) => a + b, 0) / times.length) };
    out.before = evaluate(RANK_CONFIG, prepared);
    // 격자 탐색: 부적절 연결이 적은 것 → recall 높은 것 → 임계값 높은 것
    const scored = grid().map((config) => ({ config, result: evaluate(config, prepared) }));
    scored.sort((a, b) => a.result.inappropriate - b.result.inappropriate || b.result.recall - a.result.recall ||
      b.config.minSimilarity - a.config.minSimilarity);
    const best = scored[0];
    out.best = { config: best.config, ...best.result };
    out.top5 = scored.slice(0, 5).map((s) => ({ minSimilarity: s.config.minSimilarity, minSimilarityOther: s.config.minSimilarityOther,
      weights: s.config.weights, mmrLambda: s.config.mmrLambda, recall: s.result.recall, inappropriate: s.result.inappropriate }));
    out.candidateSimilarity = prepared.map((p) => ({ id: p.query.id,
      expect: p.candidates.filter((c) => p.expect.includes(c.id)).map((c) => +c.similarity.toFixed(3)),
      forbid: p.candidates.filter((c) => p.forbid.includes(c.id)).map((c) => +c.similarity.toFixed(3)),
      top: p.candidates.map((c) => c.similarity).sort((a, b) => b - a).slice(0, 3).map((s) => +s.toFixed(3)) }));
    const finalConfig = process.env.EVAL_USE_CURRENT ? RANK_CONFIG : best.config;
    out.finalConfig = finalConfig;
    if (useLlm) {
      const rows = await connectionStage(ai, prepared, finalConfig);
      out.connection = { rows, inappropriate: rows.filter((r) => r.bad).length,
        recallConnected: rows.filter((r) => r.gold).length, connected: rows.filter((r) => r.connected).length };
    }
    out.embedCalls = embedCalls;
  } finally {
    await db.recursiveDelete(db.doc(`users/${UID}`));
    const text = JSON.stringify(out, null, 2);
    if (outPath) writeFileSync(outPath, text, 'utf8');
    else console.log(text);
  }
}

void main();
