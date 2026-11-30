import { createHash } from 'node:crypto';
import { DocumentReference, FieldValue, getFirestore, QueryDocumentSnapshot, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { HttpsError } from 'firebase-functions/v2/https';
import { AiClient } from '../ai/gemini';
import { readingPosition } from '../chat/book_context';
import { collectEvidence, Evidence, Material } from './evidence';
import { bookPrompt, bookSchema, dailyPrompt, DAILY_SCHEMA } from './prompts/card';
import { BookContent, CardFormatError, DailyContent, validateBook, validateDaily } from './validate';

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 목적: 이야기 카드 만들기·갱신(`buildCard`가 부른다). 서버만 카드를 만든다.
 *       - 하루 카드 `users/{uid}/dailyEntries/{YYYYMMDD}_{bookId}`: 그날 그 책
 *         세션들의 실제 감상으로 만든다. 같은 날 다시 대화하면 합쳐 다시 만들고
 *         `revision`을 올린다. 사용자가 본문·한 줄을 고쳤으면 덮지 않고
 *         `pendingUpdate`에 남긴다
 *       - 책 카드 `users/{uid}/bookCards/{bookKey}`: 그 책의 모든 세션(하루 카드
 *         대화 + 마무리 대화)의 실제 감상이 3개 이상일 때 만든다. 다시 만들거나
 *         고치면 이전 판을 `versions/{n}`에 남긴다
 *       - 단계(`buildStage`): collect(대화에서 네가 한 말 고르기) → write(글로
 *         엮기) → check(확인하기) → save(저장) → done. 앱이 문서를 구독해
 *         보여 준다
 *       - AI 출력은 `validate.ts`로 검증하고, 틀리면 이유를 붙여 한 번 다시
 *         요청한다. 또 틀리면 실패로 둔다(내용이 있던 카드는 그대로 둔다)
 *       로그에는 카드 내용 원문을 남기지 않는다(개수·단계·시간만).
 * 근거: 기획 — 09단계 결정 "만들기·갱신(buildCard)"
 */

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 클래스: CardDeps
 * 목적: 카드 만들기에 쓰는 AI·모델·시계. 테스트에서 가짜로 바꾼다.
 */
export interface CardDeps {
  ai: AiClient;
  model: string;
  now: () => number;
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 클래스: BuildResult
 * 목적: 카드 만들기 결과(앱에 돌려준다).
 *       - status: ready(만듦)·pending(고친 본문이 있어 새 내용을 보류)·
 *         building(다른 요청이 만드는 중)·skipped(새 감상 없음)·failed
 */
export interface BuildResult {
  kind: 'daily' | 'book';
  id: string;
  status: 'ready' | 'pending' | 'building' | 'skipped' | 'failed';
  reason?: string;
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 변수: BUILD_STALE_MS, BOOK_MIN_MATERIALS, EXTENDED_MATERIALS
 * 목적: 만드는 중 표시를 믿는 시간, 책 카드 최소 감상 수, 확장 섹션 기준.
 * 근거: 기획 — 09단계 결정 "책 카드 실제 감상 3개 이상, 7개 이상이면 확장
 *       섹션". 미확인 — 만드는 중 3분은 AI 호출 두 번(다시 요청 포함)을 넉넉히
 *       담는 값
 */
export const BUILD_STALE_MS = 3 * 60_000;
export const BOOK_MIN_MATERIALS = 3;
export const EXTENDED_MATERIALS = 7;

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: entryIdOf, bookKeyOf
 * 목적: 하루 카드 id(`YYYYMMDD_{bookId}`)와 책 카드 키(ISBN, 없으면
 *       `book:{bookId}`)를 만든다.
 * 인자: date — 한국 날짜(YYYY-MM-DD)
 *       bookId — 서재 책 문서 id
 *       isbn — ISBN-13. 없으면 null
 */
export const entryIdOf = (date: string, bookId: string): string => `${date.replace(/-/gu, '')}_${bookId}`;
export const bookKeyOf = (isbn: string | null, bookId: string): string => isbn ?? `book:${bookId}`;

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: frogIndexOf
 * 목적: 카드의 개굴이 그림 순번(앱 `storyFrogAssets` 9장)을 카드·판마다
 *       정해진 값으로 고른다.
 * 인자: seed — 카드 id와 판
 */
const frogIndexOf = (seed: string): number => parseInt(createHash('sha256').update(seed).digest('hex').slice(0, 6), 16) % 9;

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: claim
 * 목적: 카드 문서를 만드는 중으로 표시한다(트랜잭션). 다른 요청이 3분 안에
 *       시작했으면 넘긴다. 문서가 없으면 기본 값(책·날짜)과 함께 만든다.
 * 인자: ref — 카드 문서
 *       base — 처음 만들 때 넣을 값
 *       now — 지금 시각(밀리초)
 * 반환: 넘겨받았으면 true
 */
async function claim(ref: DocumentReference, base: Record<string, unknown>, now: number): Promise<boolean> {
  return getFirestore().runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const started = (snap.get('buildStartedAt') as Timestamp | undefined)?.toMillis() ?? 0;
    if (snap.get('status') === 'building' && now - started < BUILD_STALE_MS) return false;
    const stamp = Timestamp.fromMillis(now);
    tx.set(ref, { ...(snap.exists ? {} : { ...base, createdAt: stamp, highlights: [], style: {} }),
      ...(snap.exists && snap.get('status') !== 'failed' ? { previousStatus: snap.get('status') } : {}),
      status: 'building', buildStage: 'collect', buildStartedAt: stamp, buildError: FieldValue.delete(), updatedAt: stamp },
    { merge: true });
    return true;
  });
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: stage
 * 목적: 만드는 단계를 바꾼다(앱의 "이야기 쓰는 중" 체크리스트).
 * 인자: ref — 카드 문서
 *       value — 단계
 */
const stage = (ref: DocumentReference, value: string) => ref.update({ buildStage: value });

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: fail
 * 목적: 만들기 실패를 쓴다. 전에 내용이 있던 카드는 ready로 되돌리고 이유만
 *       남긴다.
 * 인자: ref — 카드 문서
 *       reason — 이유
 *       now — 지금 시각(밀리초)
 */
async function fail(ref: DocumentReference, reason: string, now: number): Promise<void> {
  const snap = await ref.get();
  const hadContent = snap.get('previousStatus') === 'ready';
  await ref.update({ status: hadContent ? 'ready' : 'failed', buildStage: FieldValue.delete(), buildError: reason,
    previousStatus: FieldValue.delete(), updatedAt: Timestamp.fromMillis(now) });
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: generate
 * 목적: AI로 만들고 검증한다. 틀리면 이유를 붙여 한 번 다시 요청한다.
 * 인자: deps — AI·모델
 *       prompt — 프롬프트
 *       schema — 출력 스키마
 *       check — 검증 함수
 *       onCheck — 검증 단계로 넘어갈 때 부른다
 * 반환: 검증한 내용과 토큰 수
 */
async function generate<T>(deps: CardDeps, prompt: string, schema: object, check: (raw: string) => T,
    onCheck: () => Promise<unknown>): Promise<{ content: T; tokens: number }> {
  // → 외부 API: Vertex AI Gemini
  const first = await deps.ai.json(deps.model, prompt, schema);
  await onCheck();
  try {
    return { content: check(first.text), tokens: first.usage.totalTokens };
  } catch (error) {
    if (!(error instanceof CardFormatError)) throw error;
    logger.info('카드 형식 다시 요청', { reason: error.message });
    // → 외부 API: Vertex AI Gemini
    const retry = await deps.ai.json(deps.model, `${prompt}\n\n방금 답은 검증에 걸렸어(${error.message}). ` +
      '인용은 said 원문을 글자 그대로 복사하고, 개굴이 질문·선택지 문구를 사용자 생각으로 쓰지 마. 같은 JSON 형식으로 다시 써.', schema);
    return { content: check(retry.text), tokens: first.usage.totalTokens + retry.usage.totalTokens };
  }
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: sameSources
 * 목적: 세션별 감상 수가 지난번과 같은지 본다(같으면 다시 만들 필요 없음).
 * 인자: a, b — 세션 id → 감상 수
 */
function sameSources(a: unknown, b: Record<string, number>): boolean {
  if (typeof a !== 'object' || a === null) return false;
  const old = a as Record<string, number>;
  return Object.keys(b).length === Object.keys(old).length && Object.entries(b).every(([k, v]) => old[k] === v);
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: bookInfo
 * 목적: 카드에 쓰는 책 제목·저자를 읽는다(서재 책 → 세션 값). 카카오 값 중
 *       제목·저자만 쓴다.
 * 인자: uid — 사용자 id
 *       bookId — 서재 책 문서 id
 *       session — 세션 문서(서재에서 책을 뺐을 때 대신 쓴다)
 */
async function bookInfo(uid: string, bookId: string, session: QueryDocumentSnapshot | undefined) {
  const book = bookId ? await getFirestore().doc(`users/${uid}/books/${bookId}`).get() : null;
  const pick = (key: string) => {
    const v = book?.get(key) ?? session?.get(key === 'title' ? 'bookTitle' : 'author');
    return typeof v === 'string' ? v.trim().slice(0, 200) : '';
  };
  return { title: pick('title'), author: pick('author') };
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: buildDaily
 * 목적: 하루 카드를 만들거나 갱신한다.
 *       1. 그날 그 책 세션들(`entryId`가 같은 세션)의 실제 감상을 모은다. 없으면
 *          자동 호출은 넘기고, 사용자 요청은 안내 오류
 *       2. 자동 호출(`endSession`)이고 세션별 감상 수가 지난번과 같으면 넘긴다
 *       3. 만드는 중 표시(다른 요청이 만드는 중이면 넘긴다)
 *       4. 글로 엮기(AI) → 확인하기(검증, 한 번 다시)
 *       5. 저장: 사용자가 한 줄·본문을 고쳤으면 새 내용은 `pendingUpdate`에만
 *          두고, 아니면 내용과 `generated`(고침 판단용)를 쓰고 `revision`을
 *          올린다. 책갈피(그때의 쪽·총 쪽수·%)를 담는다
 *       apply가 true면 AI 없이 `pendingUpdate`를 본문에 반영한다.
 * 인자: uid — 사용자 id
 *       entryId — 하루 카드 id
 *       deps — AI·모델·시계
 *       options — auto(세션 종료 때 자동), apply(보류한 새 내용 반영)
 * 반환: 만들기 결과
 */
export async function buildDaily(uid: string, entryId: string, deps: CardDeps,
    options: { auto?: boolean; apply?: boolean } = {}): Promise<BuildResult> {
  const db = getFirestore();
  const ref = db.doc(`users/${uid}/dailyEntries/${entryId}`);
  const started = deps.now();
  if (options.apply) {
    const snap = await ref.get();
    const pending = snap.get('pendingUpdate') as Record<string, unknown> | undefined;
    if (!pending) throw new HttpsError('failed-precondition', '반영할 새 대화 내용이 없어요.');
    await ref.update({ ...pending, generated: { oneLine: pending.oneLine, body: pending.body },
      pendingUpdate: FieldValue.delete(), highlights: [], revision: FieldValue.increment(1),
      updatedAt: Timestamp.fromMillis(deps.now()) });
    return { kind: 'daily', id: entryId, status: 'ready' };
  }
  const sessions = (await db.collection(`users/${uid}/sessions`).where('entryId', '==', entryId).get()).docs;
  if (!sessions.length) throw new HttpsError('not-found', '이날 나눈 대화를 찾지 못했어요.');
  const evidence = await collectEvidence(uid, sessions);
  if (!evidence.materials.length) {
    if (options.auto) return { kind: 'daily', id: entryId, status: 'skipped' };
    throw new HttpsError('failed-precondition', '생각이나 느낌을 먼저 들려줘. 그 말로 이야기를 만들어 줄게.');
  }
  const before = await ref.get();
  if (options.auto && before.get('status') === 'ready' && sameSources(before.get('sources'), evidence.sources)) {
    return { kind: 'daily', id: entryId, status: 'skipped' };
  }
  const first = sessions[0];
  const bookId = String(first.get('bookId') ?? '');
  const isbn = typeof first.get('isbn') === 'string' ? first.get('isbn') as string : null;
  const book = await bookInfo(uid, bookId, first);
  const date = String(first.get('date') ?? '');
  if (!await claim(ref, { bookId, bookKey: bookKeyOf(isbn, bookId), bookTitle: book.title, author: book.author, date,
    revision: 0 }, deps.now())) {
    return { kind: 'daily', id: entryId, status: 'building' };
  }
  try {
    await stage(ref, 'write');
    const { content, tokens } = await generate<DailyContent>(deps, dailyPrompt(book, date, evidence.materials), DAILY_SCHEMA,
      (raw) => validateDaily(raw, evidence.materials, evidence.forbidden), () => stage(ref, 'check'));
    await stage(ref, 'save');
    const note = bookId ? (await db.doc(`users/${uid}/bookNotes/${bookId}`).get()).data() : undefined;
    const percent = readingPosition(note?.page, note?.total, null);
    const bookmark = percent === null ? null : { page: Number(note?.page), total: Number(note?.total), percent };
    const current = await ref.get();
    const generated = current.get('generated') as { oneLine?: string; body?: string } | undefined;
    const edited = current.get('previousStatus') === 'ready' && !!generated &&
      (current.get('body') !== generated.body || current.get('oneLine') !== generated.oneLine);
    const values = { oneLine: content.oneLine, body: content.body, comment: content.comment, quotes: content.quotes,
      materialCount: evidence.materials.length, sources: evidence.sources, sessionIds: evidence.sessionIds };
    const stamp = Timestamp.fromMillis(deps.now());
    if (edited) {
      await ref.update({ pendingUpdate: { ...values, builtAt: stamp }, status: 'ready', buildStage: 'done',
        previousStatus: FieldValue.delete(), updatedAt: stamp });
    } else {
      const revision = Number(current.get('revision') ?? 0) + 1;
      await ref.update({ ...values, generated: { oneLine: content.oneLine, body: content.body }, bookmark,
        frogIndex: frogIndexOf(`${entryId}/${revision}`), highlights: [], pendingUpdate: FieldValue.delete(),
        revision, status: 'ready', buildStage: 'done', previousStatus: FieldValue.delete(), updatedAt: stamp });
    }
    logger.info('buildCard', { kind: 'daily', uid: uid.slice(0, 6), materials: evidence.materials.length,
      sessions: evidence.sessionIds.length, pending: edited, auto: !!options.auto, tokens, ms: deps.now() - started });
    return { kind: 'daily', id: entryId, status: edited ? 'pending' : 'ready' };
  } catch (error) {
    const reason = error instanceof CardFormatError ? error.message : error instanceof Error ? error.name : 'unknown';
    logger.warn('하루 카드 만들기 실패', { uid: uid.slice(0, 6), reason });
    await fail(ref, reason, deps.now());
    return { kind: 'daily', id: entryId, status: 'failed', reason };
  }
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: snapshotVersion
 * 목적: 책 카드의 지금 판을 `versions/{version}`에 남긴다(서버 전용).
 * 인자: ref — 책 카드 문서
 *       now — 지금 시각(밀리초)
 * 반환: 지금 판 번호(없으면 0)
 */
async function snapshotVersion(ref: DocumentReference, now: number): Promise<number> {
  const snap = await ref.get();
  const version = Number(snap.get('version') ?? 0);
  if (version > 0 && snap.get('body')) {
    const keep = ['title', 'summary', 'body', 'timeline', 'firstSelf', 'nowSelf', 'sections', 'materialCount', 'source'];
    await ref.collection('versions').doc(String(version)).set({
      ...Object.fromEntries(keep.filter((k) => snap.get(k) !== undefined).map((k) => [k, snap.get(k)])),
      version, savedAt: Timestamp.fromMillis(now) });
  }
  return version;
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: orderForBook
 * 목적: 책 카드 근거를 읽은 순서로 놓는다(마무리 대화는 맨 뒤, 그 앞은 날짜·
 *       대화 순서). 번호(m1…)를 다시 매긴다.
 * 인자: materials — 근거
 */
function orderForBook(materials: Material[]): Material[] {
  return [...materials].sort((a, b) => Number(a.mode === 'completion') - Number(b.mode === 'completion') ||
    a.date.localeCompare(b.date) || a.sessionId.localeCompare(b.sessionId) || a.order - b.order)
    .map((m, i) => ({ ...m, id: `m${i + 1}` }));
}

/**
 * 작성: 2026-12-01 02:12 · 박건준
 * 함수: buildBook
 * 목적: 책 카드(다 읽은 이야기)를 만들거나 다시 쓴다.
 *       1. 그 책의 모든 세션(`bookKey`가 같은 세션)과 하루 카드를 읽는다
 *       2. 실제 감상이 3개보다 적으면 만들지 않는다("조금 더 이야기해 줘")
 *       3. 만드는 중 표시 → 글로 엮기 → 확인하기(검증, 한 번 다시)
 *       4. 저장: 이전 판이 있으면 `versions`에 남기고 `version`을 올린다.
 *          타임라인은 하루 카드의 한 줄을 책갈피 %(없으면 날짜) 순으로 놓고,
 *          마무리 대화가 있으면 끝에 "다 읽음"(지금의 나)을 둔다
 *       edit가 있으면 AI 없이 사용자가 고친 제목·요약·본문으로 새 판을 만든다.
 * 인자: uid — 사용자 id
 *       bookKey — 책 카드 키
 *       deps — AI·모델·시계
 *       options — edit(사용자가 고친 글)
 * 반환: 만들기 결과
 */
export async function buildBook(uid: string, bookKey: string, deps: CardDeps,
    options: { edit?: { title: string; summary: string; body: string } } = {}): Promise<BuildResult> {
  const db = getFirestore();
  const ref = db.doc(`users/${uid}/bookCards/${bookKey}`);
  const started = deps.now();
  if (options.edit) {
    const snap = await ref.get();
    if (snap.get('status') !== 'ready') throw new HttpsError('failed-precondition', '아직 고칠 수 있는 책 카드가 없어요.');
    const version = await snapshotVersion(ref, deps.now());
    await ref.update({ ...options.edit, source: 'user', version: version + 1, updatedAt: Timestamp.fromMillis(deps.now()) });
    return { kind: 'book', id: bookKey, status: 'ready' };
  }
  const sessions = (await db.collection(`users/${uid}/sessions`).where('bookKey', '==', bookKey).get()).docs;
  const entries = (await db.collection(`users/${uid}/dailyEntries`).where('bookKey', '==', bookKey).get()).docs
    .filter((e) => e.get('status') === 'ready');
  const bookmarks = Object.fromEntries(entries.map((e) => [e.id, (e.get('bookmark') as { percent?: number } | null)?.percent ?? null]));
  const evidence: Evidence = await collectEvidence(uid, sessions, bookmarks);
  const materials = orderForBook(evidence.materials);
  if (materials.length < BOOK_MIN_MATERIALS) {
    throw new HttpsError('failed-precondition', '조금 더 이야기해 줘. 생각이 세 개 이상 모이면 다 읽은 이야기를 만들 수 있어.');
  }
  const first = sessions[0];
  const bookId = String(first.get('bookId') ?? '');
  const book = await bookInfo(uid, bookId, first);
  if (!await claim(ref, { bookId, bookKey, bookTitle: book.title, author: book.author, version: 0, sectionVisibility: {} },
    deps.now())) {
    return { kind: 'book', id: bookKey, status: 'building' };
  }
  try {
    await stage(ref, 'write');
    const extended = materials.length >= EXTENDED_MATERIALS;
    const { content, tokens } = await generate<BookContent>(deps, bookPrompt(book, materials), bookSchema(extended),
      (raw) => validateBook(raw, materials, evidence.forbidden), () => stage(ref, 'check'));
    await stage(ref, 'save');
    const timeline = entries
      .map((e) => ({ entryId: e.id, date: String(e.get('date') ?? ''), bookmarkPercent: bookmarks[e.id] ?? null,
        line: String(e.get('oneLine') ?? '') }))
      .filter((t) => t.line)
      .sort((a, b) => (a.bookmarkPercent ?? 101) - (b.bookmarkPercent ?? 101) || a.date.localeCompare(b.date));
    if (materials.some((m) => m.mode === 'completion')) {
      timeline.push({ entryId: '', date: content.nowSelf.date, bookmarkPercent: 100, line: content.nowSelf.text });
    }
    const version = await snapshotVersion(ref, deps.now());
    const stamp = Timestamp.fromMillis(deps.now());
    await ref.update({ title: content.title, summary: content.summary, body: content.body, firstSelf: content.firstSelf,
      nowSelf: content.nowSelf, sections: content.sections, timeline, materialCount: materials.length,
      extended, source: 'ai', version: version + 1, status: 'ready', buildStage: 'done', previousStatus: FieldValue.delete(),
      updatedAt: stamp });
    logger.info('buildCard', { kind: 'book', uid: uid.slice(0, 6), materials: materials.length, entries: entries.length,
      extended, version: version + 1, tokens, ms: deps.now() - started });
    return { kind: 'book', id: bookKey, status: 'ready' };
  } catch (error) {
    const reason = error instanceof CardFormatError ? error.message : error instanceof Error ? error.name : 'unknown';
    logger.warn('책 카드 만들기 실패', { uid: uid.slice(0, 6), reason });
    await fail(ref, reason, deps.now());
    return { kind: 'book', id: bookKey, status: 'failed', reason };
  }
}
