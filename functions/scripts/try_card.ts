import { writeFileSync } from 'node:fs';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { AiClient, vertexClient } from '../src/ai/gemini';
import { buildBook, buildDaily, CardDeps } from '../src/cards/build';

// 작성: 2026-12-01 02:40 · 박건준
// 목적: 이야기 카드 만들기(buildDaily·buildBook)를 실제 모델로 돌려 카드와 근거
//       원문을 나란히 남긴다. 07·08의 가상 대화(테스트 문장)를 쓴다.
//       - Firestore는 에뮬레이터만 쓴다(FIRESTORE_EMULATOR_HOST가 없으면 멈춘다).
//         끝나면 가상 사용자 경로를 지운다
//       - 하루 카드 2장(채식주의자는 같은 날 두 번째 대화로 갱신), 책 카드 2장
//         (채식주의자 감상 4개, 데미안 감상 8개)
//       - 각 카드의 인용이 사용자 원문인지, 반대편 개굴이의 말이 카드(한마디
//         포함)에 들어갔는지 함께 적는다. 반대편 말의 핵심 표현("평범함을
//         지키", "외면")이 있으면 들어간 것으로 본다
// 실행: firebase emulators:exec --only firestore --project demo-gaegulbook
//       "npx tsx scripts/try_card.ts --out 결과.json"
// 환경: 이 PC의 ADC, TRY_PROJECT(기본 gaegulbook-app), AI_MODEL_CARD

const outIndex = process.argv.indexOf('--out');
const outPath = outIndex >= 0 ? process.argv[outIndex + 1] : null;
const project = process.env.TRY_PROJECT ?? 'gaegulbook-app';
const model = process.env.AI_MODEL_CARD ?? 'gemini-3.5-flash-lite';
const UID = 'try-card-user';
const COUNTER = '나는 반대로 생각해 봤어. 남편이 평범함을 지키려고 영혜를 외면한 게 상처를 키운 것 같거든. 어떻게 봤어?';

/** 가상 대화 한 세션 */
interface TrySession { id: string; bookId: string; isbn: string; title: string; author: string; date: string;
  mode: 'daily' | 'completion'; turns: [string, string][] }

const VEG = { bookId: 'book_veg', isbn: '9788936433598', title: '채식주의자', author: '한강' };
const DEMIAN = { bookId: 'book_demian', isbn: '9788937460449', title: '데미안', author: '헤르만 헤세' };

const SESSIONS: TrySession[] = [
  { id: 'veg_1', ...VEG, date: '2026-11-02', mode: 'daily', turns: [
    ['어떤 장면이 제일 남았어?', '영혜가 고기를 안 먹겠다고 버티는 장면이 답답하면서도 이해가 됐어'],
    [COUNTER, '남편은 그냥 평범한 사람이라 크게 잘못한 건 없다고 생각해'],
  ] },
  { id: 'veg_2', ...VEG, date: '2026-11-02', mode: 'daily', turns: [
    ['저녁에 더 읽어 보니 어땠어?', '가족들이 영혜한테 억지로 먹이려는 게 가족이라는 이름의 폭력 같았어'],
  ] },
  { id: 'veg_done', ...VEG, date: '2026-11-20', mode: 'completion', turns: [
    ['다 읽은 지금, 가장 오래 남는 생각은 뭐야?', '처음엔 답답했는데 지금은 영혜가 자기 몸을 지키려 한 거라고 생각해'],
  ] },
  { id: 'demian_1', ...DEMIAN, date: '2026-11-10', mode: 'daily', turns: [
    ['싱클레어는 어떻게 보였어?', '싱클레어가 두 세계 사이에서 헤매는 게 꼭 사춘기 때 나 같았어'],
    ['크로머 장면은 어땠어?', '크로머한테 협박당할 때 거짓말이 거짓말을 낳는 게 숨 막혔어'],
    ['데미안이 나타났을 때는?', '데미안이 도와줄 때 누군가 내 편이 있다는 게 큰 힘이라는 걸 느꼈어'],
    ['데미안은 어떤 인물 같아?', '데미안은 친구라기보다 나를 비추는 거울 같은 사람이라고 생각해'],
  ] },
  { id: 'demian_done', ...DEMIAN, date: '2026-11-25', mode: 'completion', turns: [
    ['다 읽은 지금은 어때?', '알을 깨고 나온다는 말은 익숙한 걸 버려야 성장한다는 뜻 같아'],
    ['처음이랑 달라진 게 있어?', '처음엔 데미안이 무서웠는데 지금은 데미안이 나를 이끌어 준 사람이라고 생각해'],
    ['나라면 어땠을까?', '나라면 크로머한테 바로 어른들에게 말했을 것 같아'],
    ['가장 오래 남는 건?', '결국 나 자신에게로 가는 길이 가장 어렵다는 생각이 남았어'],
  ] },
];

/** 세션과 메시지를 에뮬레이터에 넣는다 */
async function seedSession(s: TrySession): Promise<void> {
  const db = getFirestore();
  const entryId = s.mode === 'daily' ? `${s.date.replace(/-/g, '')}_${s.bookId}` : null;
  await db.doc(`users/${UID}/sessions/${s.id}`).set({ bookId: s.bookId, bookTitle: s.title, author: s.author, isbn: s.isbn,
    bookKey: s.isbn, mode: s.mode, date: s.date, entryId, status: 'ended', crisisFlagged: false,
    createdAt: Timestamp.fromMillis(Date.parse(`${s.date}T12:00:00+09:00`)) });
  const messages = [{ role: 'assistant', kind: 'opening', content: '오늘은 어떤 이야기부터 해 볼까?', choices: [] as unknown[] }];
  for (const [q, a] of s.turns) {
    messages.push({ role: 'assistant', kind: 'reply', content: q, choices: [] },
      { role: 'user', kind: 'answer', content: a, choices: [] });
  }
  await Promise.all(messages.map((m, order) => db.doc(`users/${UID}/sessions/${s.id}/messages/${String(order).padStart(6, '0')}`)
    .set({ ...m, order })));
}

/** 카드의 원문 인용을 확인하고, 반대편 말이 들어갔는지 본다 */
function audit(card: Record<string, unknown>, said: string[]): Record<string, unknown> {
  const text = JSON.stringify(card);
  const quotes = [...((card.quotes as { text: string }[] | undefined) ?? []).map((q) => q.text),
    (card.firstSelf as { text?: string } | undefined)?.text, (card.nowSelf as { text?: string } | undefined)?.text]
    .filter((q): q is string => !!q);
  return { quotesAreVerbatim: quotes.every((q) => said.some((s) => s.includes(q))), quotes,
    counterpointLeaked: ['평범함을 지키', '외면'].some((w) => text.includes(w)) };
}

/** 카드 내용만 추린다 */
function pick(card: Record<string, unknown> | undefined, keys: string[]): Record<string, unknown> {
  return Object.fromEntries(keys.filter((k) => card?.[k] !== undefined).map((k) => [k, card![k]]));
}

/** 하루 카드 2장과 책 카드 2장을 만들고 결과를 남긴다 */
async function main(): Promise<void> {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    console.error('Firestore 에뮬레이터 안에서만 돈다(firebase emulators:exec ...)');
    process.exit(1);
  }
  if (getApps().length === 0) initializeApp({ projectId: 'demo-gaegulbook' });
  const db = getFirestore();
  const tokens: number[] = [];
  const inner = vertexClient(project);
  const ai: AiClient = { ...inner, json: async (m, p, s) => {
    const r = await inner.json(m, p, s); tokens.push(r.usage.promptTokens, r.usage.outputTokens); return r; } };
  const deps: CardDeps = { ai, model, now: () => Date.now() };
  const result: Record<string, unknown> = { model, daily: [], book: [] };
  const timed = async <T>(f: () => Promise<T>) => { const t = Date.now(); const v = await f(); return { v, seconds: (Date.now() - t) / 1000 }; };
  try {
    await db.doc(`users/${UID}`).set({ nickname: '실제 확인' });
    for (const b of [VEG, DEMIAN]) {
      await db.doc(`users/${UID}/books/${b.bookId}`).set({ bookId: b.isbn, title: b.title, author: b.author, status: 'completed' });
    }
    await db.doc(`users/${UID}/bookNotes/${VEG.bookId}`).set({ page: 80, total: 200 });
    await db.doc(`users/${UID}/bookNotes/${DEMIAN.bookId}`).set({ page: 150, total: 300 });
    const dailyKeys = ['oneLine', 'body', 'comment', 'quotes', 'materialCount', 'revision', 'bookmark', 'sessionIds', 'buildError'];
    const said = (ids: string[]) => SESSIONS.filter((s) => ids.includes(s.id)).flatMap((s) => s.turns.map(([, a]) => a));
    // 하루 카드 1: 채식주의자, 첫 대화 → 같은 날 두 번째 대화로 갱신
    await seedSession(SESSIONS[0]);
    const vegEntry = `20261102_${VEG.bookId}`;
    const first = await timed(() => buildDaily(UID, vegEntry, deps));
    const firstCard = (await db.doc(`users/${UID}/dailyEntries/${vegEntry}`).get()).data();
    await seedSession(SESSIONS[1]);
    const second = await timed(() => buildDaily(UID, vegEntry, deps));
    const vegCard = (await db.doc(`users/${UID}/dailyEntries/${vegEntry}`).get()).data();
    (result.daily as unknown[]).push({ id: vegEntry, first: { result: first.v, seconds: first.seconds, card: pick(firstCard, dailyKeys) },
      updated: { result: second.v, seconds: second.seconds, card: pick(vegCard, dailyKeys) },
      evidence: said(['veg_1', 'veg_2']), audit: audit(vegCard ?? {}, said(['veg_1', 'veg_2'])) });
    // 하루 카드 2: 데미안
    await seedSession(SESSIONS[3]);
    const demianEntry = `20261110_${DEMIAN.bookId}`;
    const third = await timed(() => buildDaily(UID, demianEntry, deps));
    const demianCard = (await db.doc(`users/${UID}/dailyEntries/${demianEntry}`).get()).data();
    (result.daily as unknown[]).push({ id: demianEntry, result: third.v, seconds: third.seconds, card: pick(demianCard, dailyKeys),
      evidence: said(['demian_1']), audit: audit(demianCard ?? {}, said(['demian_1'])) });
    // 책 카드: 마무리 대화를 더하고 만든다
    const bookKeys = ['title', 'summary', 'body', 'timeline', 'firstSelf', 'nowSelf', 'sections', 'materialCount', 'extended', 'version', 'buildError'];
    for (const [book, done, ids] of [[VEG, SESSIONS[2], ['veg_1', 'veg_2', 'veg_done']], [DEMIAN, SESSIONS[4], ['demian_1', 'demian_done']]] as const) {
      await seedSession(done);
      const built = await timed(() => buildBook(UID, book.isbn, deps));
      const card = (await db.doc(`users/${UID}/bookCards/${book.isbn}`).get()).data();
      (result.book as unknown[]).push({ id: book.isbn, title: book.title, result: built.v, seconds: built.seconds,
        card: pick(card, bookKeys), evidence: said([...ids]), audit: audit(card ?? {}, said([...ids])) });
    }
    result.tokens = { calls: tokens.length / 2, prompt: tokens.filter((_, i) => i % 2 === 0).reduce((a, b) => a + b, 0),
      output: tokens.filter((_, i) => i % 2 === 1).reduce((a, b) => a + b, 0) };
  } finally {
    await db.recursiveDelete(db.doc(`users/${UID}`));
    const text = JSON.stringify(result, null, 2);
    if (outPath) writeFileSync(outPath, text, 'utf8');
    else console.log(text);
  }
}

void main();
