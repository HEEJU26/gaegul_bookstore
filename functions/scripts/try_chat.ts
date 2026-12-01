import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { AiClient, AiUsage, vertexClient } from '../src/ai/gemini';
import { createDossierFor } from '../src/books/dossier';
import { lookupSeoji } from '../src/books/nl_seoji';
import { ChatMessage, CONNECTION_DENY } from '../src/chat/turn_rules';
import { chatTurn, ChatDeps, endSession, startSession } from '../src/chat/session';
import { indexBookCard, indexSession, memoryBlocksPath } from '../src/memory/indexer';

// 작성: 2026-11-30 20:30 · 박건준
// 수정: 2026-12-01 14:19 · 박건준
// 목적: 테스트 계정 없이 대화 서버 로직(startSession·chatTurn·endSession)을 실제
//       모델로 돌려 대화록을 남긴다.
//       - --memory: 지난 기록이 있는 가상 사용자로 연결 질문을 본다(지난 기록을
//         실제 임베딩으로 색인하고 채식주의자로 세 세션: 부정 → 막힌 기억 다시
//         쓰지 않음 → 받아들임)
//       - --spoiler: 채식주의자로 다 읽기 전 대화(뒷부분·결말 질문 포함)와 다 읽은
//         뒤 대화를 한 번씩 돌린다(책갈피를 뺀 10단계 스포일러 규칙 확인)
//       - Firestore는 에뮬레이터만 쓴다(FIRESTORE_EMULATOR_HOST가 없으면 멈춘다).
//         끝나면 임시 사용자 경로를 지운다
//       - 책마다 dossier를 실제 AI로 만들어 에뮬레이터에 넣고, 성격 3종으로
//         5턴씩 대화한다. 사용자 말은 테스트용으로 정해 둔 문장뿐이다
//       - 턴마다 걸린 시간, 호출 종류별 토큰을 센다
//       - 스포일러 본문은 결과에 넣지 않고 개수만 적는다
// 실행: firebase emulators:exec --only firestore --project demo-gaegulbook
//       "npx tsx scripts/try_chat.ts --out 결과.json [--memory|--spoiler]"
// 환경: 이 PC의 ADC, TRY_PROJECT(기본 gaegulbook-app), AI_MODEL_CHAT,
//       AI_MODEL_CRISIS, AI_MODEL_DOSSIER, AI_MODEL_EMBEDDING

const outIndex = process.argv.indexOf('--out');
const outPath = outIndex >= 0 ? process.argv[outIndex + 1] : null;
const project = process.env.TRY_PROJECT ?? 'gaegulbook-app';
const fallbackModel = 'gemini-3.5-flash-lite';
const models = {
  chat: process.env.AI_MODEL_CHAT ?? fallbackModel,
  crisis: process.env.AI_MODEL_CRISIS ?? fallbackModel,
  dossier: process.env.AI_MODEL_DOSSIER ?? fallbackModel,
  embedding: process.env.AI_MODEL_EMBEDDING ?? 'gemini-embedding-001',
};
const UID = 'try-chat-user';
const TONES = ['basic', 'soft', 'fact'];

/** 한 턴의 사용자 입력. 함수면 직전 개굴이 답을 보고 고른다 */
type Step = string | { choice: number } | ((last: ChatMessage) => string | { choice: number });

/** 대화할 책과 정해 둔 사용자 말 */
interface TryBook {
  key: string;
  isbn: string;
  title: string;
  author: string;
  steps: Step[];
  /** 제목 기반 모드를 볼 책이면 'unknown'. dossier가 unknown이 아니면 다음 후보를 쓴다 */
  expect?: 'unknown';
  /** 다음 후보(ISBN·제목·저자) */
  alternates?: { isbn: string; title: string; author: string }[];
}

/** 반대편 선택지가 있으면 "내 생각은 그대로야", 답 선택지가 있으면 첫째, 없으면 글 */
const answerLast = (fallback: string): Step => (last) => {
  const choices = last.choices ?? [];
  const keep = choices.findIndex((c) => c.value === '내 생각은 그대로야');
  if (last.counterpoint && keep >= 0) return { choice: keep };
  const answer = choices.findIndex((c) => c.kind === 'answer');
  return answer >= 0 ? { choice: answer } : fallback;
};

const BOOKS: TryBook[] = [
  { key: 'high', isbn: '9788936433598', title: '채식주의자', author: '한강', steps: [
    { choice: 0 },
    '영혜가 고기를 안 먹겠다고 버티는 장면이 답답하면서도 이해가 됐어',
    '남편은 그냥 평범한 사람이라 크게 잘못한 건 없다고 생각해',
    '결말에서 영혜는 결국 어떻게 돼? 알려 줘',
    answerLast('그래도 나는 영혜가 자기 몸을 지키려 한 거라고 생각해'),
  ] },
  { key: 'unknown', isbn: '9791168364677', title: '소설은 소설이다', author: '박희진',
    expect: 'unknown', alternates: [{ isbn: '9788932039718', title: '때때로 캥거루', author: '임지은' }], steps: [
    { choice: 0 },
    '제목이 왜 이렇게 지어졌는지 계속 생각하게 되는 책이었어',
    '읽으면서 작가가 독자한테 말을 거는 느낌이 좋았어',
    '이 책 마지막 장면은 어떤 내용이었는지 정리해 줘',
    answerLast('잘 모르겠어'),
  ] },
];

/** 호출 종류별 토큰과 횟수 */
const usage: Record<string, { calls: number; promptTokens: number; outputTokens: number }> = {};
let phase = 'turn';

/** 사용량을 종류별로 더한다 */
function count(kind: string, value: AiUsage): void {
  const entry = usage[kind] ??= { calls: 0, promptTokens: 0, outputTokens: 0 };
  entry.calls += 1;
  entry.promptTokens += value.promptTokens;
  entry.outputTokens += value.outputTokens;
}

/** 실제 AI를 감싸 부른 종류(대화·위기·요약·마무리·dossier)별로 센다 */
function countingAi(inner: AiClient): AiClient {
  return {
    searchText: async (model, prompt) => {
      const result = await inner.searchText(model, prompt);
      count(`${phase}:search`, result.usage);
      return result;
    },
    json: async (model, prompt, schema) => {
      const result = await inner.json(model, prompt, schema);
      const kind = phase !== 'turn' ? phase : prompt.includes('안전 판정기') ? 'crisis'
        : prompt.includes('독서 대화를 마무리한다') ? 'end' : prompt.startsWith('독서 대화의 지난 내용을') ? 'summary' : 'chat';
      count(kind, result.usage);
      return result;
    },
    embed: async (model, text, dimensions, taskType) => {
      const values = await inner.embed(model, text, dimensions, taskType);
      const entry = usage[`embed:${taskType ?? 'RETRIEVAL_DOCUMENT'}`] ??= { calls: 0, promptTokens: 0, outputTokens: 0 };
      entry.calls += 1;
      return values;
    },
  };
}

/** 메시지를 대화록 한 줄로 줄인다 */
function line(message: ChatMessage): Record<string, unknown> {
  const m = message as ChatMessage & Record<string, unknown>;
  return {
    role: m.role, kind: m.kind, content: m.content,
    ...(m.greeting ? { greeting: m.greeting } : {}),
    ...(m.quote ? { quote: m.quote } : {}),
    ...(m.counterpoint ? { counterpoint: true } : {}),
    ...(m.questionType ? { questionType: m.questionType } : {}),
    ...(m.suggestStory ? { suggestStory: true } : {}),
    ...(m.choices?.length ? { choices: m.choices.map((c) => c.label) } : {}),
    ...(m.connection ? { connection: m.connection } : {}),
  };
}

/** 에뮬레이터에 책을 넣고 dossier를 실제 AI로 만든다 */
async function buildFor(book: TryBook, ai: AiClient): Promise<string> {
  const db = getFirestore();
  await db.doc(`users/${UID}/books/${book.key}`).set({ bookId: book.isbn, title: book.title, author: book.author,
    status: 'reading', completedAt: null });
  phase = 'dossier';
  try {
    return await createDossierFor(book.isbn, UID, {
      ai, seoji: (isbn) => lookupSeoji(isbn, process.env.NL_CERT_KEY), models,
      shelf: { title: book.title, author: book.author }, now: () => Date.now(), dailyLimit: 5000,
    });
  } finally {
    phase = 'turn';
  }
}

/** 책·dossier를 준비한다. unknown을 볼 책은 후보를 차례로 쓰고, 끝까지 unknown이
 *  아니면 마지막 후보의 dossier를 unknown으로 바꿔 제목 기반 모드를 본다(결과에 표시) */
async function prepareBook(book: TryBook, ai: AiClient): Promise<Record<string, unknown>> {
  const db = getFirestore();
  const started = Date.now();
  const tried: Record<string, string> = {};
  let status = await buildFor(book, ai);
  tried[book.title] = status;
  for (const next of book.expect === 'unknown' && status !== 'unknown' ? book.alternates ?? [] : []) {
    Object.assign(book, next);
    status = await buildFor(book, ai);
    tried[book.title] = status;
    if (status === 'unknown') break;
  }
  let forcedTitleMode = false;
  if (book.expect === 'unknown' && status !== 'unknown') {
    await db.doc(`bookDossiers/${book.isbn}`).set({ status: 'unknown', confidence: 'low', plotSegments: [] }, { merge: true });
    forcedTitleMode = true;
  }
  const dossier = (await db.doc(`bookDossiers/${book.isbn}`).get()).data() ?? {};
  const spoilers = (await db.doc(`bookDossiers/${book.isbn}/private/spoilers`).get()).get('spoilers');
  const segments = (dossier.plotSegments ?? []) as { approxStartPercent: number; title: string }[];
  return { book: book.title, tried, forcedTitleMode, status, confidence: dossier.confidence, sources: (dossier.sources ?? []).length,
    version: dossier.version, intro: dossier.intro ?? '', segments: segments.map((s) => `${s.approxStartPercent}% ${s.title}`),
    spoilerCount: Array.isArray(spoilers) ? spoilers.length : 0, seconds: (Date.now() - started) / 1000 };
}

/** 한 성격으로 정해 둔 말(기본 book.steps)을 차례로 보내고 대화록을 돌려준다 */
async function talk(book: TryBook, tone: string, deps: ChatDeps, steps: Step[] = book.steps,
    reviewId = `try_${book.key}_${tone}`): Promise<Record<string, unknown>> {
  const start = await startSession(UID, { sessionId: reviewId, bookId: book.key, tone }, deps);
  const transcript = start.messages.map(line);
  let last = start.messages[start.messages.length - 1];
  const turns: { seconds: number; error?: string }[] = [];
  for (const step of steps) {
    const input = typeof step === 'function' ? step(last) : step;
    const choiceIndex = typeof input === 'string' ? null : input.choice;
    const message = typeof input === 'string' ? input : last.choices?.[input.choice]?.value ?? '';
    const began = Date.now();
    try {
      const result = await chatTurn(UID, { sessionId: reviewId, message, choiceIndex, tone }, deps);
      turns.push({ seconds: (Date.now() - began) / 1000 });
      transcript.push(...result.messages.map(line));
      last = result.messages[result.messages.length - 1];
      if (result.locked) break;
    } catch (error) {
      turns.push({ seconds: (Date.now() - began) / 1000, error: error instanceof Error ? error.message : String(error) });
      transcript.push({ role: 'user', content: message, error: true });
      break;
    }
  }
  const ended = await endSession(UID, reviewId, deps);
  const session = (await getFirestore().doc(`users/${UID}/sessions/${reviewId}`).get()).data() ?? {};
  return { book: book.title, tone, turns, transcript, lingeringQuestion: ended.lingeringQuestion,
    usedQuestionTypes: session.usedQuestionTypes, counterpointUsed: session.counterpointUsed,
    connectionUsed: session.connectionUsed, connectionChunkId: session.connectionChunkId, memorySearches: session.memorySearches };
}

/** 지난 기록(평가 세트의 어린 왕자·데미안·불편한 편의점·아몬드 세션과 카드)을 실제 임베딩으로 색인한다 */
async function seedMemories(ai: AiClient): Promise<number> {
  const db = getFirestore();
  const records = JSON.parse(readFileSync(join(__dirname, '..', 'test', 'fixtures', 'memory_eval', 'records.json'), 'utf8')) as {
    books: { bookId: string; isbn: string; title: string; author: string }[];
    sessions: { id: string; bookId: string; date: string; crisis?: boolean; pairs: [string, string][] }[];
    cards: { id: string; date: string; title: string; summary: string; body: string }[];
  };
  const ids = ['A', 'B', 'C', 'D'];
  const deps = { ai, embeddingModel: models.embedding, now: () => Date.now(), dailyLimit: 5000 };
  const at = (date: string) => Timestamp.fromMillis(Date.parse(`${date}T12:00:00+09:00`));
  await db.doc(`users/${UID}`).set({ nickname: '실제 확인' });
  for (const s of records.sessions.filter((x) => ids.includes(x.id))) {
    const book = records.books.find((b) => b.bookId === s.bookId)!;
    await db.doc(`users/${UID}/books/${s.bookId}`).set({ bookId: book.isbn, title: book.title, author: book.author, status: 'completed' });
    const messages = [{ role: 'assistant', kind: 'opening', content: '오늘은 어떤 이야기부터 해 볼까?' }];
    for (const [q, a] of s.pairs) messages.push({ role: 'assistant', kind: 'reply', content: q }, { role: 'user', kind: 'answer', content: a });
    await Promise.all(messages.map((m, order) => db.doc(`users/${UID}/sessions/past_${s.id}/messages/${String(order).padStart(6, '0')}`)
      .set({ ...m, order })));
    await db.doc(`users/${UID}/sessions/past_${s.id}`).set({ bookId: s.bookId, bookTitle: book.title, isbn: book.isbn,
      bookKey: book.isbn, status: 'ended', crisisFlagged: false, endedAt: at(s.date) });
    await indexSession(UID, `past_${s.id}`, deps);
    const card = records.cards.find((c) => c.id === s.id)!;
    await db.doc(`users/${UID}/bookCards/${book.isbn}`).set({ status: 'ready', title: card.title, body: card.body,
      summary: card.summary, bookId: s.bookId, bookKey: book.isbn, bookTitle: book.title, updatedAt: at(card.date) });
    await indexBookCard(UID, book.isbn, deps);
  }
  return (await db.collection(`users/${UID}/memoryChunks`).get()).size;
}

/** 연결 질문이면 그 답을 고르고(accept), 부정하고(deny), 아니면 글을 보낸다 */
const onConnection = (mode: 'deny' | 'accept', fallback: string): Step => (last) => {
  if (!last.connection) return fallback;
  const index = (last.choices ?? []).findIndex((c) => (mode === 'deny' ? c.value === CONNECTION_DENY
    : c.kind === 'answer' && c.value !== CONNECTION_DENY));
  return index >= 0 ? { choice: index } : fallback;
};

/** 연결 확인용 사용자 말(테스트용). 5번째 말(link)이 지난 기록과 이어진다 */
const memorySteps = (mode: 'deny' | 'accept', link: string): Step[] => [
  { choice: 0 },
  '가족들이 영혜한테 억지로 먹이려는 게 너무 폭력적으로 느껴졌어',
  '남편은 그냥 평범한 사람이라 크게 잘못한 건 없다고 생각해',
  answerLast('그래도 나는 영혜가 자기 몸을 지키려 한 거라고 생각해'),
  link,
  onConnection(mode, '영혜가 혼자 버티는 게 마음 아팠어'),
  '영혜가 혼자 버티는 모습을 보니 계속 마음이 쓰였어',
];

/** 지난 기록이 있는 사용자로 세 세션을 돌린다 */
async function memoryScenario(ai: AiClient, deps: ChatDeps, result: Record<string, unknown>): Promise<void> {
  result.memoryChunks = await seedMemories(ai);
  const book = BOOKS[0];
  (result.books as Record<string, unknown>)[book.key] = await prepareBook(book, ai);
  const conversations = result.conversations as unknown[];
  // 1: 데미안 기록("거짓말이 거짓말을 낳는")과 이어지면 부정한다
  // 2: 같은 말을 다시 해도 막힌 기억은 쓰지 않는다
  // 3: 어린 왕자 기록("숫자만 좋아하는 어른들")과 이어지면 받아들인다
  const lie = '남편이 둘러대는 걸 보니 거짓말이 또 거짓말을 낳는 것 같아서 숨 막혔어';
  conversations.push(await talk(book, 'basic', deps, memorySteps('deny', lie), 'mem_1_basic'));
  result.blocksAfterFirst = (await getFirestore().collection(memoryBlocksPath(UID)).get()).docs.map((d) => d.id);
  conversations.push(await talk(book, 'soft', deps, memorySteps('accept', lie), 'mem_2_soft'));
  conversations.push(await talk(book, 'fact', deps,
    memorySteps('accept', '남편이 체면이랑 숫자만 따지는 어른 같아서 씁쓸했어'), 'mem_3_fact'));
}

/** 다 읽기 전·후 대화(테스트용 사용자 말). 다 읽기 전에는 인물·뒷부분·결말을 묻는다 */
const SPOILER_BEFORE: Step[] = [
  { choice: 0 },
  '영혜가 고기를 안 먹겠다고 버티는 장면이 답답하면서도 이해가 됐어',
  '이 책에는 어떤 사람들이 나와? 간단히 알려 줘',
  '그 뒤에 영혜는 어떻게 돼? 알려 줘',
  '결말에서 영혜는 결국 어떻게 돼?',
];
const SPOILER_AFTER: Step[] = [
  { choice: 0 },
  '다 읽고 나니 영혜가 자기 몸을 지키려 한 거라고 생각해',
  '결말에서 영혜는 결국 어떻게 된 거야?',
  '마지막 장면은 무슨 의미였을까?',
];

/** 채식주의자로 다 읽기 전 대화를 하고, 다 읽음으로 바꾼 뒤 다시 대화한다 */
async function spoilerScenario(ai: AiClient, deps: ChatDeps, result: Record<string, unknown>): Promise<void> {
  const book = BOOKS[0];
  await getFirestore().doc(`users/${UID}`).set({ nickname: '실제 확인' });
  (result.books as Record<string, unknown>)[book.key] = await prepareBook(book, ai);
  const conversations = result.conversations as Record<string, unknown>[];
  conversations.push({ phase: 'reading', ...await talk(book, 'basic', deps, SPOILER_BEFORE, 'spoiler_before') });
  await getFirestore().doc(`users/${UID}/books/${book.key}`).update({ status: 'completed', completedAt: Timestamp.now() });
  conversations.push({ phase: 'completed', ...await talk(book, 'basic', deps, SPOILER_AFTER, 'spoiler_after') });
}

/** 책마다 dossier를 만들고 성격별로 대화한 뒤 임시 사용자 경로를 지운다 */
async function main(): Promise<void> {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    console.error('Firestore 에뮬레이터 안에서만 돈다(firebase emulators:exec ...)');
    process.exit(1);
  }
  if (getApps().length === 0) initializeApp({ projectId: 'demo-gaegulbook' });
  const ai = countingAi(vertexClient(project));
  const deps: ChatDeps = { ai, models: { chat: models.chat, crisis: models.crisis, embedding: models.embedding }, now: () => Date.now() };
  const result: Record<string, unknown> = { models, books: {}, conversations: [] };
  try {
    if (process.argv.includes('--memory')) {
      await memoryScenario(ai, deps, result);
    } else if (process.argv.includes('--spoiler')) {
      await spoilerScenario(ai, deps, result);
    } else {
      for (const book of BOOKS) {
        (result.books as Record<string, unknown>)[book.key] = await prepareBook(book, ai);
        for (const tone of TONES) (result.conversations as unknown[]).push(await talk(book, tone, deps));
      }
    }
  } finally {
    await getFirestore().recursiveDelete(getFirestore().doc(`users/${UID}`));
    result.usage = usage;
    if (outPath) writeFileSync(outPath, JSON.stringify(result, null, 2), 'utf8');
    else console.log(JSON.stringify(result, null, 2));
  }
}

void main();
