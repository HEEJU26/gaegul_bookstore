import { FieldValue, getFirestore, Timestamp, WriteBatch } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { AiClient } from '../ai/gemini';
import { readingPosition } from '../chat/book_context';
import { ChatMessage } from '../chat/turn_rules';
import { isKilled } from '../core/kill_switch';
import { EMBEDDING_DIMENSIONS, MEMORY_EMBED_DAILY_PER_USER } from '../core/limits';
import { kstDateKey, rateLimitDoc } from '../core/paths';
import { recordUsage } from '../core/usage';
import { cardChunks, chunkHash, ChunkDraft, clip, sessionChunks } from './chunker';
import { MEMORY_SAID_MAX, MEMORY_TEXT_MAX } from '../core/limits';

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 수정: 2026-12-01 02:28 · 박건준
 * 목적: 개인 기억 색인. 원천(대화 세션·하루 카드·책 카드)을 청크로 나눠 임베딩하고
 *       `users/{uid}/memoryChunks/{chunkId}`에 쓴다(서버 전용).
 *       - 같은 원천을 다시 색인하면 원문 해시가 바뀐 청크만 다시 임베딩하고,
 *         없어진 청크는 지운다
 *       - 위기 세션(`crisisFlagged`)과 그 세션의 카드는 색인하지 않고, 이미 있던
 *         청크도 지운다
 *       - 원천이 지워지면 청크를 지운다(지우기는 kill switch와 상관없이 한다)
 *       - 임베딩이 필요할 때만 kill switch·사용자 하루 상한을 보고, 일일
 *         사용량에 `indexMemory`로 센다
 *       로그에는 개수·시간만 남긴다(청크 원문 없음).
 * 근거: 기획 — 08단계 결정 "대상과 청킹", 최종기획서 5장 RAG "content hash 기반
 *       재색인"
 */

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 수정: 2026-12-01 02:04 · 박건준
 * 변수: SourceType
 * 목적: 기억 원천 종류. session은 대화 세션, daily는 하루 카드(청크 1개),
 *       book은 책 카드(요약 1 + 문단)다.
 */
export type SourceType = 'session' | 'daily' | 'book';

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 클래스: IndexDeps
 * 목적: 색인에 쓰는 AI·임베딩 모델·시계·일일 임계치. 테스트에서 가짜로 바꾼다.
 */
export interface IndexDeps {
  ai: AiClient;
  embeddingModel: string;
  now: () => number;
  dailyLimit: number;
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 클래스: IndexResult
 * 목적: 색인 한 번의 결과(로그·테스트용).
 *       - status: indexed·skipped(대상 아님)·deleted(원천 없음)·crisis(위기
 *         세션)·deferred(kill switch·하루 상한)·no-user(사용자 문서 없음)
 */
export interface IndexResult {
  status: 'indexed' | 'skipped' | 'deleted' | 'crisis' | 'deferred' | 'no-user';
  embedded: number;
  kept: number;
  deleted: number;
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: memoryChunksPath, memoryBlocksPath
 * 목적: 기억 청크·막힌 연결 모음 경로(서버 전용, 규칙으로 앱 접근 거부).
 * 인자: uid — 사용자 id
 */
export const memoryChunksPath = (uid: string): string => `users/${uid}/memoryChunks`;
export const memoryBlocksPath = (uid: string): string => `users/${uid}/memoryBlocks`;

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: chunkId
 * 목적: 청크 문서 id. `원천 종류_원천 id_순번`이라 같은 원천을 다시 색인하면
 *       같은 id가 나온다.
 * 인자: type — 원천 종류
 *       sourceId — 원천 id
 *       n — 순번(0부터)
 */
export const chunkId = (type: SourceType, sourceId: string, n: number): string => `${type}_${sourceId}_${n}`;

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: kstDate
 * 목적: 시각을 한국 시간 날짜(`YYYY-MM-DD`)로 바꾼다.
 * 인자: value — Timestamp(없으면 지금)
 *       now — 지금 시각(밀리초)
 */
function kstDate(value: unknown, now: number): string {
  const ms = value instanceof Timestamp ? value.toMillis() : now;
  const key = kstDateKey(ms);
  return `${key.slice(0, 4)}-${key.slice(4, 6)}-${key.slice(6, 8)}`;
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: consumeEmbedQuota
 * 목적: 사용자 하루 임베딩 상한에서 n개를 쓴다. 모자라면 쓰지 않는다.
 *       `rateLimits/{uid}`의 `indexMemoryDaily`(한국 날짜·개수)에 센다.
 * 인자: uid — 사용자 id
 *       n — 이번에 만들 임베딩 수
 *       now — 지금 시각(밀리초)
 * 반환: 쓸 수 있으면 true
 */
async function consumeEmbedQuota(uid: string, n: number, now: number): Promise<boolean> {
  const db = getFirestore();
  const ref = db.doc(rateLimitDoc(uid));
  const date = kstDateKey(now);
  return db.runTransaction(async (tx) => {
    const current = (await tx.get(ref)).get('indexMemoryDaily') as { date?: string; count?: number } | undefined;
    const count = current?.date === date ? current.count ?? 0 : 0;
    if (count + n > MEMORY_EMBED_DAILY_PER_USER) return false;
    tx.set(ref, { indexMemoryDaily: { date, count: count + n } }, { merge: true });
    return true;
  });
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: commitAll
 * 목적: 쓰기 작업을 400개씩 나눠 배치로 보낸다.
 * 인자: ops — 배치에 작업 하나를 더하는 함수 목록
 */
async function commitAll(ops: ((batch: WriteBatch) => void)[]): Promise<void> {
  const db = getFirestore();
  for (let i = 0; i < ops.length; i += 400) {
    const batch = db.batch();
    ops.slice(i, i + 400).forEach((op) => op(batch));
    await batch.commit();
  }
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: deleteSourceChunks
 * 목적: 원천 하나의 청크를 모두 지운다.
 * 인자: uid — 사용자 id
 *       type — 원천 종류
 *       sourceId — 원천 id
 * 반환: 지운 개수
 */
export async function deleteSourceChunks(uid: string, type: SourceType, sourceId: string): Promise<number> {
  const snap = await getFirestore().collection(memoryChunksPath(uid)).where('source', '==', `${type}:${sourceId}`).get();
  await commitAll(snap.docs.map((d) => (batch: WriteBatch) => batch.delete(d.ref)));
  return snap.size;
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 클래스: ChunkMeta
 * 목적: 원천 하나의 청크가 같이 갖는 값.
 */
interface ChunkMeta {
  bookId: string;
  isbn: string | null;
  bookTitle: string;
  date: string;
  readPercent: number | null;
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: writeChunks
 * 목적: 원천 하나의 청크를 맞춘다.
 *       1. 이 원천의 기존 청크를 읽는다
 *       2. 해시가 다르거나 없는 청크만 임베딩한다(kill switch·하루 상한을 먼저
 *          본다. 막히면 아무것도 쓰지 않고 deferred)
 *       3. 해시가 같으면 바뀐 부가 값(책 제목·날짜·문맥)만 고친다
 *       4. 이번에 없는 순번의 청크는 지운다
 * 인자: uid — 사용자 id
 *       type, sourceId — 원천
 *       drafts — 새 청크
 *       meta — 책·날짜 값
 *       deps — AI·모델·시계·임계치
 * 반환: 색인 결과
 */
async function writeChunks(uid: string, type: SourceType, sourceId: string, drafts: ChunkDraft[], meta: ChunkMeta,
    deps: IndexDeps): Promise<IndexResult> {
  const col = getFirestore().collection(memoryChunksPath(uid));
  const source = `${type}:${sourceId}`;
  const existing = new Map((await col.where('source', '==', source).get()).docs.map((d) => [d.id, d]));
  const rows = drafts.map((draft, n) => ({ id: chunkId(type, sourceId, n), draft, hash: chunkHash(draft.text) }));
  const toEmbed = rows.filter((row) => existing.get(row.id)?.get('hash') !== row.hash);
  const now = deps.now();
  if (toEmbed.length > 0) {
    if (await isKilled(now)) return { status: 'deferred', embedded: 0, kept: 0, deleted: 0 };
    if (!await consumeEmbedQuota(uid, toEmbed.length, now)) return { status: 'deferred', embedded: 0, kept: 0, deleted: 0 };
    await recordUsage('indexMemory', deps.dailyLimit, now);
  }
  const vectors = new Map<string, number[]>();
  for (const row of toEmbed) {
    // → 외부 API: Vertex AI 임베딩(저장용)
    vectors.set(row.id, await deps.ai.embed(deps.embeddingModel, row.draft.text, EMBEDDING_DIMENSIONS, 'RETRIEVAL_DOCUMENT'));
  }
  const stamp = Timestamp.fromMillis(now);
  const bookKey = meta.isbn ?? (meta.bookId ? `book:${meta.bookId}` : `source:${sourceId}`);
  const ops: ((batch: WriteBatch) => void)[] = [];
  let kept = 0;
  for (const row of rows) {
    const values = { sourceType: type, sourceId, source, bookId: meta.bookId, isbn: meta.isbn, bookKey,
      bookTitle: meta.bookTitle, date: meta.date, readPercent: meta.readPercent,
      text: row.draft.text, said: row.draft.said, before: row.draft.before, after: row.draft.after, hash: row.hash };
    const ref = col.doc(row.id);
    const vector = vectors.get(row.id);
    if (vector) {
      ops.push((batch) => batch.set(ref, { ...values, embedding: FieldValue.vector(vector),
        embeddingModel: deps.embeddingModel, createdAt: existing.get(row.id)?.get('createdAt') ?? stamp, updatedAt: stamp }));
      continue;
    }
    kept++;
    const old = existing.get(row.id)!;
    const changed = (Object.keys(values) as (keyof typeof values)[]).some((k) => old.get(k) !== values[k]);
    if (changed) ops.push((batch) => batch.update(ref, { ...values, updatedAt: stamp }));
  }
  const ids = new Set(rows.map((row) => row.id));
  const stale = [...existing.keys()].filter((id) => !ids.has(id));
  stale.forEach((id) => ops.push((batch) => batch.delete(col.doc(id))));
  await commitAll(ops);
  return { status: 'indexed', embedded: vectors.size, kept, deleted: stale.length };
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 함수: bookMeta
 * 목적: 서재 책 제목과 책갈피 위치(%)를 읽는다. 책을 지웠으면 이야기 문서의
 *       제목을 쓴다.
 * 인자: uid — 사용자 id
 *       bookId — 서재 책 문서 id
 *       fallbackTitle — 책이 없을 때 쓸 제목
 * 반환: 제목과 읽은 위치(모르면 null)
 */
async function bookMeta(uid: string, bookId: string, fallbackTitle: string): Promise<{ title: string; readPercent: number | null }> {
  if (!bookId) return { title: fallbackTitle, readPercent: null };
  const db = getFirestore();
  const [book, note] = await Promise.all([db.doc(`users/${uid}/books/${bookId}`).get(),
    db.doc(`users/${uid}/bookNotes/${bookId}`).get()]);
  const title = typeof book.get('title') === 'string' && book.get('title').trim() ? (book.get('title') as string).trim() : fallbackTitle;
  const done = book.get('status') === 'completed';
  return { title: title.slice(0, 200), readPercent: done ? 100 : readingPosition(note.get('page'), note.get('total'), null) };
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 수정: 2026-12-01 02:04 · 박건준
 * 함수: indexSession
 * 목적: 대화 세션 하나를 색인한다. 세션이 없으면 청크를 지우고, 위기 세션이면
 *       청크를 지우고 건너뛰며, 마친 세션(`ended`)만 색인한다.
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 *       deps — 색인 의존성
 * 반환: 색인 결과
 * 근거: 기획 — 08단계 결정 "대화 세션: endSession이 끝난 뒤", "crisisFlagged
 *       세션 전체 제외"
 */
export async function indexSession(uid: string, sessionId: string, deps: IndexDeps): Promise<IndexResult> {
  const db = getFirestore();
  const snap = await db.doc(`users/${uid}/sessions/${sessionId}`).get();
  if (!snap.exists) return { status: 'deleted', embedded: 0, kept: 0, deleted: await deleteSourceChunks(uid, 'session', sessionId) };
  if (snap.get('crisisFlagged') === true) {
    return { status: 'crisis', embedded: 0, kept: 0, deleted: await deleteSourceChunks(uid, 'session', sessionId) };
  }
  if (snap.get('status') !== 'ended') return { status: 'skipped', embedded: 0, kept: 0, deleted: 0 };
  if (!(await db.doc(`users/${uid}`).get()).exists) return { status: 'no-user', embedded: 0, kept: 0, deleted: 0 };
  const messages = (await db.collection(`users/${uid}/sessions/${sessionId}/messages`).orderBy('order').get())
    .docs.map((d) => d.data() as ChatMessage);
  const bookId = typeof snap.get('bookId') === 'string' ? snap.get('bookId') as string : '';
  const book = await bookMeta(uid, bookId, String(snap.get('bookTitle') ?? ''));
  const isbn = typeof snap.get('isbn') === 'string' ? snap.get('isbn') as string : null;
  return writeChunks(uid, 'session', sessionId, sessionChunks(messages),
    { bookId, isbn, bookTitle: book.title, date: kstDate(snap.get('endedAt') ?? snap.get('updatedAt'), deps.now()),
      readPercent: book.readPercent }, deps);
}

/**
 * 작성: 2026-12-01 02:28 · 박건준
 * 함수: isbnOf
 * 목적: 책 카드 키에서 ISBN을 꺼낸다(`book:{bookId}`면 null).
 * 인자: bookKey — 책 카드 키
 */
const isbnOf = (bookKey: string): string | null => (/^\d{13}$/u.test(bookKey) ? bookKey : null);

/**
 * 작성: 2026-12-01 02:28 · 박건준
 * 함수: indexDaily
 * 목적: 하루 카드 하나를 색인한다(청크 1개: 한 줄 + 본문). 카드가 지워졌으면
 *       청크를 지우고, ready가 아니면 건너뛴다. 하루 카드는 위기 세션을 빼고
 *       만들므로 따로 거르지 않는다.
 * 인자: uid — 사용자 id
 *       entryId — 하루 카드 id
 *       deps — 색인 의존성
 * 반환: 색인 결과
 * 근거: 기획 — 최종기획서 5장 RAG "하루 카드: 1", 09단계 결정 "기억 색인"
 */
export async function indexDaily(uid: string, entryId: string, deps: IndexDeps): Promise<IndexResult> {
  const db = getFirestore();
  const snap = await db.doc(`users/${uid}/dailyEntries/${entryId}`).get();
  if (!snap.exists) return { status: 'deleted', embedded: 0, kept: 0, deleted: await deleteSourceChunks(uid, 'daily', entryId) };
  if (snap.get('status') !== 'ready') return { status: 'skipped', embedded: 0, kept: 0, deleted: 0 };
  if (!(await db.doc(`users/${uid}`).get()).exists) return { status: 'no-user', embedded: 0, kept: 0, deleted: 0 };
  const text = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
  const whole = [text(snap.get('oneLine')), text(snap.get('body'))].filter(Boolean).join('\n');
  const drafts: ChunkDraft[] = whole ? [{ text: clip(whole, MEMORY_TEXT_MAX), said: clip(whole, MEMORY_SAID_MAX), before: '', after: '' }] : [];
  const bookKey = text(snap.get('bookKey'));
  const bookmark = snap.get('bookmark') as { percent?: unknown } | null | undefined;
  return writeChunks(uid, 'daily', entryId, drafts, { bookId: text(snap.get('bookId')), isbn: isbnOf(bookKey),
    bookTitle: text(snap.get('bookTitle')), date: text(snap.get('date')) || kstDate(snap.get('updatedAt'), deps.now()),
    readPercent: typeof bookmark?.percent === 'number' ? bookmark.percent : null }, deps);
}

/**
 * 작성: 2026-12-01 02:28 · 박건준
 * 함수: indexBookCard
 * 목적: 책 카드 하나를 색인한다(요약 1 + 본문 문단). 카드가 지워졌으면 청크와
 *       이전 판(`versions`)을 지우고, ready가 아니면 건너뛴다.
 * 인자: uid — 사용자 id
 *       bookKey — 책 카드 키
 *       deps — 색인 의존성
 * 반환: 색인 결과
 * 근거: 기획 — 최종기획서 5장 RAG "책 카드: 요약 1 + 본문 문단", 09단계 결정
 *       "책 카드를 지우면 현재 판과 이전 판, 그 청크를 지운다"
 */
export async function indexBookCard(uid: string, bookKey: string, deps: IndexDeps): Promise<IndexResult> {
  const db = getFirestore();
  const ref = db.doc(`users/${uid}/bookCards/${bookKey}`);
  const snap = await ref.get();
  if (!snap.exists) {
    await db.recursiveDelete(ref.collection('versions'));
    return { status: 'deleted', embedded: 0, kept: 0, deleted: await deleteSourceChunks(uid, 'book', bookKey) };
  }
  if (snap.get('status') !== 'ready') return { status: 'skipped', embedded: 0, kept: 0, deleted: 0 };
  if (!(await db.doc(`users/${uid}`).get()).exists) return { status: 'no-user', embedded: 0, kept: 0, deleted: 0 };
  const text = (v: unknown) => (typeof v === 'string' ? v : '');
  const drafts = cardChunks({ title: text(snap.get('title')), body: text(snap.get('body')), summary: text(snap.get('summary')) });
  return writeChunks(uid, 'book', bookKey, drafts, { bookId: text(snap.get('bookId')), isbn: isbnOf(bookKey),
    bookTitle: text(snap.get('bookTitle')), date: kstDate(snap.get('updatedAt'), deps.now()), readPercent: 100 }, deps);
}

/**
 * 작성: 2026-12-01 02:28 · 박건준
 * 함수: deleteEntrySessions
 * 목적: 지운 하루 카드에 묶인 세션(메시지 포함)과 그 대화 청크를 지운다.
 * 인자: uid — 사용자 id
 *       sessionIds — 하루 카드의 세션 id
 * 반환: 지운 세션 수
 * 근거: 기획 — 09단계 결정 "하루 카드를 지우면 그 카드에 묶인 세션·메시지·기억
 *       청크를 함께 지운다"
 */
export async function deleteEntrySessions(uid: string, sessionIds: string[]): Promise<number> {
  const db = getFirestore();
  for (const id of sessionIds) {
    await db.recursiveDelete(db.doc(`users/${uid}/sessions/${id}`));
    await deleteSourceChunks(uid, 'session', id);
  }
  return sessionIds.length;
}

/**
 * 작성: 2026-11-30 21:26 · 박건준
 * 수정: 2026-12-01 02:04 · 박건준
 * 함수: purgeUserMemory
 * 목적: 앱이 지우지 못하는 사용자 데이터를 모두 지운다(회원탈퇴): 기억 청크,
 *       막힌 연결, 책 카드(앱이 지운 뒤 남는 이전 판 `versions` 포함).
 * 인자: uid — 사용자 id
 * 반환: 없음
 */
export async function purgeUserMemory(uid: string): Promise<void> {
  const db = getFirestore();
  await db.recursiveDelete(db.collection(memoryChunksPath(uid)));
  await db.recursiveDelete(db.collection(memoryBlocksPath(uid)));
  await db.recursiveDelete(db.collection(`users/${uid}/bookCards`));
  logger.info('purgeMemory', { uid: uid.slice(0, 6) });
}
