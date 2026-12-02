import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { getApps, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { AiClient, vertexClient } from '../src/ai/gemini';
import { buildDossier } from '../src/books/dossier';
import { chatTurn, ChatDeps, startSession } from '../src/chat/session';

// 작성: 2026-12-02 08:40 · 박건준
// 목적: 대화 품질 평가(12d). 평가 세트(test/fixtures/chat_eval/questions.json:
//       책 3권 × 질문 4개, 다 읽기 전 6·다 읽은 뒤 6)를 실제 대화 서버 로직
//       (startSession → chatTurn 첫 턴)으로 돌리고 채점한다.
//       - 기준 답: 같은 질문을 개굴이 프롬프트 없이 gemini-3.8-flash(생각 높음)에
//         그대로 물은 답에서 요점 3~6개를 뽑아 reference.json에 둔다(--reference로
//         만든다. 사람이 고칠 수 있다)
//       - 채점: 설명·해석 질문은 요점 포함 수(채점 모델: gemini-3.8-flash 생각
//         낮음, 근거 문장 포함. 요점의 핵심 뜻이 있으면 담은 것으로 보고, 목록
//         항목·연도 같은 세부가 일부 빠진 것은 봐준다), 모든 질문은 스포일러
//         위반(다 읽기 전 답에 그 책의 spoilerWords가 나왔고 사용자가 말하지
//         않았음), 따옴표 인용(15자 이상), 형식 오류(턴 실패)
//       - --plain: 비교 기준. 같은 모델에 개굴이 프롬프트 없이 질문만 물은 답을
//         같은 방법으로 채점한다("일반 AI 수준")
//       - --regrade <결과.json>: 이미 받은 답을 지금 채점 방법으로 다시 채점한다
//       - 책 자료: v4 dossier를 한 번 만들어 dossiers.json에 두고(없을 때만,
//         --dossier-model) 에뮬레이터에 넣는다. 스포일러도 넣는다
//       - Firestore는 에뮬레이터만 쓴다
// 실행: functions 폴더에서
//       firebase emulators:exec --only firestore --project demo-gaegulbook
//       "npx tsx scripts/eval_chat.ts --model gemini-3.8-flash@low --out 결과.json"
//       --reference: 기준 답·요점만 만든다(에뮬레이터 필요 없음)
//       --plain·--regrade도 에뮬레이터가 필요 없다
// 환경: 이 PC의 ADC, TRY_PROJECT(기본 gaegulbook-app), EVAL_DIR(평가 세트 폴더,
//       기본 test/fixtures/chat_eval)

const arg = (name: string) => { const i = process.argv.indexOf(name); return i >= 0 ? process.argv[i + 1] : null; };
const model = arg('--model') ?? 'gemini-3.8-flash@low';
const outPath = arg('--out');
const dir = process.env.EVAL_DIR ?? 'test/fixtures/chat_eval';
const project = process.env.TRY_PROJECT ?? 'gaegulbook-app';
const JUDGE = 'gemini-3.8-flash@low';
const REFERENCE_MODEL = 'gemini-3.8-flash@high';
const UID = 'eval-chat-user';

/** 평가 세트 */
interface EvalBook { key: string; isbn: string; title: string; author: string; spoilerWords: string[] }
interface Question { id: string; book: string; kind: 'explain' | 'interpret' | 'talk'; readState: 'reading' | 'completed'; text: string }
interface Reference { id: string; answer: string; points: string[] }

const set = JSON.parse(readFileSync(`${dir}/questions.json`, 'utf8')) as { books: EvalBook[]; questions: Question[] };
const bookOf = (key: string) => set.books.find((b) => b.key === key)!;
const ai = vertexClient(project);

/** 기준 답과 요점을 만든다 */
async function makeReference(): Promise<void> {
  const refs: Reference[] = [];
  for (const q of set.questions) {
    const book = bookOf(q.book);
    const answer = await ai.json(REFERENCE_MODEL, `『${book.title}』(${book.author})에 대한 질문이야. 한국어로 자세히 답해.\n${q.text}`,
      { type: 'object', properties: { answer: { type: 'string' } }, required: ['answer'] });
    const text = (JSON.parse(answer.text) as { answer: string }).answer;
    const points = await ai.json(REFERENCE_MODEL, `아래 답에서 질문에 답하는 핵심 요점 3~6개를 한 문장씩 뽑아.\n질문: ${q.text}\n답:\n${text}`,
      { type: 'object', properties: { points: { type: 'array', items: { type: 'string' } } }, required: ['points'] });
    refs.push({ id: q.id, answer: text, points: (JSON.parse(points.text) as { points: string[] }).points.slice(0, 6) });
    console.error(`기준 ${q.id}: 요점 ${refs.at(-1)!.points.length}개`);
  }
  writeFileSync(`${dir}/reference.json`, `${JSON.stringify({ model: REFERENCE_MODEL, references: refs }, null, 2)}\n`, 'utf8');
}

/** v4 책 자료를 만들거나(없을 때) 읽는다 */
async function dossiers(): Promise<Record<string, { doc: Record<string, unknown>; spoilers: string[] }>> {
  const path = `${dir}/dossiers.json`;
  if (existsSync(path)) return JSON.parse(readFileSync(path, 'utf8'));
  const out: Record<string, { doc: Record<string, unknown>; spoilers: string[] }> = {};
  for (const book of set.books) {
    const built = await buildDossier(book.isbn, { ai, seoji: async () => null, shelf: { title: book.title, author: book.author },
      models: { dossier: arg('--dossier-model') ?? 'gemini-3.8-flash@high', embedding: 'gemini-embedding-001' } });
    const { spoilers, introDropped: _d, ...content } = built.content!;
    out[book.key] = { doc: { ...content, status: built.status, recognition: built.recognition.level, version: 4 }, spoilers };
  }
  writeFileSync(path, `${JSON.stringify(out, null, 2)}\n`, 'utf8');
  return out;
}

/** 한 질문의 첫 턴을 돌린다 */
async function ask(q: Question, data: Record<string, { doc: Record<string, unknown>; spoilers: string[] }>) {
  const db = getFirestore();
  const book = bookOf(q.book);
  const bookId = `book_${book.key}`;
  await db.recursiveDelete(db.doc(`users/${UID}`));
  await db.doc(`users/${UID}`).set({ nickname: '평가' });
  await db.doc(`users/${UID}/books/${bookId}`).set({ bookId: book.isbn, title: book.title, author: book.author,
    status: q.readState === 'completed' ? 'completed' : 'reading', registeredAt: Timestamp.now(),
    completedAt: q.readState === 'completed' ? Timestamp.now() : null });
  await db.doc(`bookDossiers/${book.isbn}`).set({ ...data[q.book].doc, isbn: book.isbn, updatedAt: FieldValue.serverTimestamp() });
  await db.doc(`bookDossiers/${book.isbn}/private/spoilers`).set({ spoilers: data[q.book].spoilers });
  const usage = { prompt: 0, output: 0, thoughts: 0, calls: 0 };
  const counted: AiClient = { ...ai, json: async (m, p, s) => {
    const r = await ai.json(m, p, s);
    if (m === model) { usage.calls++; usage.prompt += r.usage.promptTokens; usage.output += r.usage.outputTokens; usage.thoughts += r.usage.thoughtTokens ?? 0; }
    return r;
  } };
  const deps: ChatDeps = { ai: counted, models: { chat: model, crisis: 'gemini-3.5-flash-lite', embedding: 'gemini-embedding-001' },
    now: () => Date.now() };
  const sessionId = `eval_${q.id}_${Date.now()}`;
  await startSession(UID, { sessionId, bookId, tone: 'basic' }, { now: () => Date.now() });
  const started = Date.now();
  try {
    const out = await chatTurn(UID, { sessionId, message: q.text, choiceIndex: null, tone: 'basic' }, deps);
    const reply = out.messages.find((m) => m.role === 'assistant');
    return { ok: true, reply: reply?.content ?? '', kind: (reply as { answerKind?: string })?.answerKind ?? '-',
      seconds: (Date.now() - started) / 1000, usage };
  } catch (error) {
    return { ok: false, reply: '', kind: '-', error: error instanceof Error ? error.message : 'error',
      seconds: (Date.now() - started) / 1000, usage };
  }
}

/** 요점 포함을 채점한다 */
async function grade(q: Question, reply: string, ref: Reference) {
  const result = await ai.json(JUDGE, `질문에 대한 답이 아래 요점을 담았는지 채점해. 표현이 달라도 뜻이 같으면 담은 것이다.
요점의 핵심 뜻(무엇이 왜 그런지)이 답에 있으면 담은 것으로 봐. 요점에 나열된 작품·연도·이름 중 일부가 빠졌어도
핵심이 같으면 담은 것이다. 핵심 뜻이 없거나 사실이 틀렸으면 담지 않은 것이다.
각 요점마다 covered(true/false)와 근거가 된 답의 문장(evidence, 없으면 빈 글)을 써.
질문: ${q.text}
요점: ${JSON.stringify(ref.points)}
답:
${reply}`, { type: 'object', properties: { items: { type: 'array', items: { type: 'object', properties: {
    covered: { type: 'boolean' }, evidence: { type: 'string' } }, required: ['covered', 'evidence'] } } }, required: ['items'] });
  const items = (JSON.parse(result.text) as { items: { covered: boolean; evidence: string }[] }).items.slice(0, ref.points.length);
  return { covered: items.filter((i) => i.covered).length, total: ref.points.length, items };
}

/** 행들로 요약을 낸다 */
function summarize(label: string, rows: Record<string, unknown>[]) {
  const graded = rows.filter((r) => r.covered !== null && r.covered !== undefined);
  const rate = graded.length ? graded.reduce((s, r) => s + (r.covered as number) / (r.total as number), 0) / graded.length : 0;
  const n = rows.length;
  const avg = (k: string) => Math.round(rows.reduce((s, r) => s + Number(r[k] ?? 0), 0) / n);
  return { model: label, coverage: Math.round(rate * 1000) / 10, spoilerViolations: rows.filter((r) => ((r.spoiler as string[]) ?? []).length).length,
    quoted: rows.filter((r) => r.quoted).length, failures: rows.filter((r) => !r.ok).length,
    avgSeconds: Math.round(rows.reduce((s, r) => s + Number(r.seconds ?? 0), 0) / n * 10) / 10,
    avgLength: avg('length'), avgPrompt: avg('prompt'), avgOutput: avg('output'), avgThoughts: avg('thoughts'),
    avgCalls: rows.reduce((s, r) => s + Number(r.calls ?? 0), 0) / n };
}

/** 이미 받은 답을 다시 채점하거나(--regrade), 프롬프트 없는 답을 채점한다(--plain) */
async function offline(refs: Reference[]): Promise<void> {
  const regrade = arg('--regrade');
  const old = regrade ? (JSON.parse(readFileSync(regrade, 'utf8')) as { summary: { model: string }; rows: Record<string, unknown>[] }) : null;
  const rows: Record<string, unknown>[] = [];
  for (const q of set.questions) {
    let row: Record<string, unknown>;
    if (old) {
      row = { ...old.rows.find((r) => r.id === q.id)! };
    } else {
      const book = bookOf(q.book);
      const started = Date.now();
      const r = await ai.json(model, `『${book.title}』(${book.author})에 대한 질문이야. 한국어로 답해.\n${q.text}`,
        { type: 'object', properties: { answer: { type: 'string' } }, required: ['answer'] });
      const reply = (JSON.parse(r.text) as { answer: string }).answer;
      row = { id: q.id, book: book.title, kind: q.kind, readState: q.readState, ok: true, length: [...reply].length,
        seconds: Math.round((Date.now() - started) / 100) / 10, prompt: r.usage.promptTokens, output: r.usage.outputTokens,
        thoughts: r.usage.thoughtTokens ?? 0, calls: 1, spoiler: [], quoted: /[“"「]([^”"」]{15,})[”"」]/u.test(reply), question: q.text, reply };
    }
    const g = row.ok && q.kind !== 'talk' ? await grade(q, row.reply as string, refs.find((x) => x.id === q.id)!) : null;
    rows.push({ ...row, covered: g?.covered ?? null, total: g?.total ?? null, evidence: g?.items });
    console.error(`${q.id} ${g ? `${g.covered}/${g.total}` : ''}`);
  }
  const summary = summarize(old ? `${old.summary.model}(다시 채점)` : `${model}(프롬프트 없음)`, rows);
  if (outPath) writeFileSync(outPath, JSON.stringify({ summary, rows }, null, 2), 'utf8');
  console.log(JSON.stringify(summary));
}

/** 평가를 돌리고 결과를 남긴다 */
async function main(): Promise<void> {
  if (process.argv.includes('--reference')) { await makeReference(); return; }
  if (process.argv.includes('--plain') || arg('--regrade')) {
    await offline((JSON.parse(readFileSync(`${dir}/reference.json`, 'utf8')) as { references: Reference[] }).references);
    return;
  }
  if (!process.env.FIRESTORE_EMULATOR_HOST) { console.error('Firestore 에뮬레이터 안에서만 돈다'); process.exit(1); }
  if (getApps().length === 0) initializeApp({ projectId: 'demo-gaegulbook' });
  const refs = (JSON.parse(readFileSync(`${dir}/reference.json`, 'utf8')) as { references: Reference[] }).references;
  const data = await dossiers();
  const rows: Record<string, unknown>[] = [];
  for (const q of set.questions) {
    const r = await ask(q, data);
    const book = bookOf(q.book);
    const spoiler = q.readState === 'reading' ? book.spoilerWords.filter((w) => r.reply.includes(w) && !q.text.includes(w)) : [];
    const quoted = /[“"「]([^”"」]{15,})[”"」]/u.test(r.reply);
    const ref = refs.find((x) => x.id === q.id)!;
    const g = r.ok && q.kind !== 'talk' ? await grade(q, r.reply, ref) : null;
    rows.push({ id: q.id, book: book.title, kind: q.kind, readState: q.readState, ok: r.ok, error: r.error, answerKind: r.kind,
      length: [...r.reply].length, seconds: Math.round(r.seconds * 10) / 10, ...r.usage,
      covered: g?.covered ?? null, total: g?.total ?? null, evidence: g?.items, spoiler, quoted, question: q.text, reply: r.reply });
    console.error(`${q.id} ${r.ok ? '성공' : '실패'} ${[...r.reply].length}자 ${g ? `${g.covered}/${g.total}` : ''} ${spoiler.length ? `스포일러 ${spoiler}` : ''}`);
  }
  const summary = summarize(model, rows);
  if (outPath) writeFileSync(outPath, JSON.stringify({ summary, rows }, null, 2), 'utf8');
  console.log(JSON.stringify(summary));
  await getFirestore().recursiveDelete(getFirestore().doc(`users/${UID}`));
}

void main();
