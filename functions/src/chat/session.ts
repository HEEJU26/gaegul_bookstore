import { FieldValue, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { HttpsError } from 'firebase-functions/v2/https';
import { AiClient } from '../ai/gemini';
import { DOSSIER_VERSION, isIsbn13 } from '../books/dossier';
import { buildDaily, bookKeyOf, BuildResult, entryIdOf } from '../cards/build';
import { DOSSIER_RETRY_AFTER_MS } from '../core/limits';
import { kstDateKey } from '../core/paths';
import { memoryBlocksPath } from '../memory/indexer';
import { MemoryHit, memoryQuery, retrieveMemories, RetrieveResult } from '../memory/retriever';
import { BookContext, buildBookContext, DossierView, ShelfBookInfo } from './book_context';
import { assessCrisis } from './crisis';
import { CRISIS_FOLLOWUP, CRISIS_NOTICES, CrisisContact } from './crisis_messages';
import { RECENT_TURNS, rollSummary, splitMemory, transcript } from './memory_book';
import { catchphraseRule, replySchema, systemPrompt } from './prompts/chat';
import { allowConnection, planTurn, TurnPlan } from './turn_policy';
import { ChatMessage, Choice, CONTINUE_REQUEST, isDenial, isMaterial, materialCounts, OPENING_CHOICES,
  parseReply, ReplyFormatError, userKindOf, wantsExplanation } from './turn_rules';

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-01 02:20 · 박건준
 * 목적: 대화 세션 처리(시작·한 턴·종료). callable 정의(`callables.ts`)가 이
 *       함수들을 부른다. 세션·메시지는 서버만 쓰고 앱은 읽기만 한다.
 *       - 세션: `users/{uid}/sessions/{sessionId}`. id는 앱이 정한다(같은 id로
 *         다시 부르면 같은 세션). 09단계부터 이야기 문서(`reviews`) 없이 세션이
 *         대화의 단위이고, 세션의 `entryId`(하루 카드)·`bookKey`(책 카드)로
 *         카드와 이어진다
 *       - 메시지: `users/{uid}/sessions/{sessionId}/messages/{order}`
 * 근거: 기획 — 07단계 결정 "데이터와 소유", 최종기획서 4-3 "대화 1턴: 위기 판정
 *       → 응답 생성 → 저장"
 */

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 변수: TONES
 * 목적: 받는 성격 id. 모르는 값은 basic으로 바꾼다.
 */
export const TONES = ['basic', 'soft', 'fact'];

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-01 02:02 · 박건준
 * 클래스: ChatDeps
 * 목적: 대화 처리에 쓰는 AI·모델(대화·위기 판정·기억 검색 임베딩·세션 종료 때
 *       하루 카드)·시계. 테스트에서 가짜로 바꾼다. 카드 모델이 없으면 대화
 *       모델을 쓴다.
 */
export interface ChatDeps {
  ai: AiClient;
  models: { chat: string; crisis: string; embedding: string; card?: string };
  now: () => number;
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-01 14:27 · 박건준
 * 클래스: SessionDoc
 * 목적: 세션 문서 모양.
 *       - materialCount·lastContinueAt: 실제 감상 수, 마지막 더 이야기하기 때의
 *         감상 수(메시지를 전부 읽지 않고 진행 계획을 세우려고 센다. 07에 만든
 *         세션에는 없어서 그때는 메시지를 전부 읽어 센다)
 *       - connectionUsed·connectionChunkId: 연결 질문을 썼는지, 근거 청크
 *       - memorySearches: 이 세션에서 기억을 찾은 횟수
 *       - mode: daily(읽는 동안의 대화, 하루 카드) 또는 completion(다 읽은 뒤
 *         마무리 대화, 책 카드)
 *       - date: 시작한 한국 날짜(YYYY-MM-DD). entryId: 하루 카드 id
 *         (`YYYYMMDD_{bookId}`, 마무리 대화는 null). bookKey: 책 카드 키
 *       - preview: 홈 "이어서 이야기하기"용 마지막 감상·감상 수·시각
 *       - carryOver: "어제 이야기 이어서"로 시작했을 때 이전 세션 id·날짜·
 *         요약·여운 질문·마지막 감상(메모리북 앞에 넣고, 앱은 이전 대화를
 *         날짜 구분선과 함께 보여 준다)
 *       - resumedAt: "오늘 기록 이어서 하기"로 다시 연 시각
 */
export interface SessionDoc {
  bookId: string;
  bookTitle: string;
  author: string;
  isbn: string | null;
  mode: 'daily' | 'completion';
  date: string;
  entryId: string | null;
  bookKey: string;
  tone: string;
  status: 'active' | 'ended';
  turnCount: number;
  nextOrder: number;
  summary: string;
  summarizedUpTo: number;
  usedQuestionTypes: string[];
  counterpointUsed: boolean;
  crisisLevelMax: number;
  crisisNotifiedLevel: number;
  crisisFlagged: boolean;
  lingeringQuestion: string;
  materialCount?: number;
  lastContinueAt?: number;
  connectionUsed?: boolean;
  connectionChunkId?: string;
  memorySearches?: number;
  carryOver?: CarryOver;
}

/**
 * 작성: 2026-12-01 14:27 · 박건준
 * 클래스: CarryOver
 * 목적: "어제 이야기 이어서" 때 이전 세션에서 가져온 값. 요약과 여운 질문은
 *       서버가 만든 값이고, lastUserWords는 사용자가 마지막으로 한 감상이다.
 */
export interface CarryOver {
  sessionId: string;
  date: string;
  summary: string;
  lingeringQuestion: string;
  lastUserWords: string;
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 클래스: TurnResult
 * 목적: callable이 앱에 돌려주는 값. 메시지는 JSON(시각 필드 없음)이다.
 *       `locked`면 앱이 입력창을 잠그고 "대화 마치기"만 남긴다.
 */
export interface TurnResult {
  sessionId: string;
  messages: ChatMessage[];
  locked: boolean;
  crisisLevel: number;
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 함수: sessionPath
 * 목적: 세션 문서 경로를 만든다.
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 * 반환: `users/{uid}/sessions/{sessionId}`
 */
export const sessionPath = (uid: string, sessionId: string): string => `users/${uid}/sessions/${sessionId}`;

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 함수: messagePath
 * 목적: 메시지 문서 경로를 만든다. 문서 id는 6자리 순서 번호라 이름순이 곧
 *       대화 순서다.
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 *       order — 순서(0부터)
 * 반환: `.../messages/{000000}`
 */
export const messagePath = (uid: string, sessionId: string, order: number): string =>
  `${sessionPath(uid, sessionId)}/messages/${String(order).padStart(6, '0')}`;

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-11-30 21:33 · 박건준
 * 함수: loadMessages
 * 목적: 세션의 메시지를 순서대로 읽는다. afterOrder를 주면 그 뒤만 읽는다.
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 *       afterOrder — 이 순서보다 뒤만(기본 -1: 모두)
 * 반환: 메시지 목록(시각 필드는 뺀다)
 */
export async function loadMessages(uid: string, sessionId: string, afterOrder = -1): Promise<ChatMessage[]> {
  const col = getFirestore().collection(`${sessionPath(uid, sessionId)}/messages`);
  const snap = await (afterOrder >= 0 ? col.where('order', '>', afterOrder) : col).orderBy('order').get();
  return snap.docs.map((d) => {
    const { createdAt: _createdAt, ...rest } = d.data();
    return rest as ChatMessage;
  });
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-01 14:13 · 박건준
 * 함수: readShelfBook
 * 목적: 서재 책 문서에서 대화에 쓰는 값만 읽는다. 카카오 값 중 제목·저자만
 *       꺼내고, 표지·출판사·소개는 읽지 않는다.
 * 인자: uid — 사용자 id
 *       bookId — 서재 책 문서 id
 * 반환: 책 값. 문서가 없으면 null
 */
export async function readShelfBook(uid: string, bookId: string): Promise<ShelfBookInfo | null> {
  const snap = await getFirestore().doc(`users/${uid}/books/${bookId}`).get();
  if (!snap.exists) return null;
  const text = (v: unknown) => (typeof v === 'string' ? v.trim().slice(0, 500) : '');
  const isbn = snap.get('bookId');
  return { title: text(snap.get('title')), author: text(snap.get('author')),
    isbn: isIsbn13(isbn) ? isbn : null, completed: snap.get('status') === 'completed' || !!snap.get('completedAt') };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 08:21 · 박건준
 * 함수: requestDossierIfNeeded
 * 목적: dossier가 없거나 실패·미룸(1시간 지남)이거나 예전 판(v3 이하)이면
 *       다시 만들기를 요청한다.
 *       기다리지 않도록 `dossierRequests/{isbn}` 문서만 만들고, 트리거
 *       (`requestDossier`)가 처리한다. 이미 요청이 있으면 그대로 둔다.
 * 인자: uid — 사용자 id
 *       isbn — ISBN-13
 *       book — 제목·저자(AI 입력용)
 *       now — 지금 시각(밀리초)
 * 반환: 요청했으면 true
 */
export async function requestDossierIfNeeded(uid: string, isbn: string, book: ShelfBookInfo,
    now: number): Promise<boolean> {
  const db = getFirestore();
  const dossier = await db.doc(`bookDossiers/${isbn}`).get();
  const status = dossier.get('status');
  const updated = (dossier.get('updatedAt') as Timestamp | undefined)?.toMillis() ?? 0;
  const stale = (status === 'failed' || status === 'deferred') && now - updated >= DOSSIER_RETRY_AFTER_MS;
  // 예전 판(v3 이하)의 완성·모름 자료는 v4로 다시 만든다(12d)
  const old = (status === 'ready' || status === 'unknown') && Number(dossier.get('version') ?? 0) < DOSSIER_VERSION;
  if (dossier.exists && !stale && !old) return false;
  try {
    await db.doc(`dossierRequests/${isbn}`).create({ uid, title: book.title, author: book.author,
      requestedAt: Timestamp.fromMillis(now) });
    return true;
  } catch {
    return false; // 이미 요청이 있다
  }
}

/**
 * 작성: 2026-12-01 14:27 · 박건준
 * 함수: kstDate
 * 목적: 한국 날짜(YYYY-MM-DD)를 만든다.
 * 인자: ms — 시각(밀리초)
 */
const kstDate = (ms: number): string => {
  const key = kstDateKey(ms);
  return `${key.slice(0, 4)}-${key.slice(4, 6)}-${key.slice(6, 8)}`;
};

/**
 * 작성: 2026-12-01 14:27 · 박건준
 * 함수: reopenToday
 * 목적: "오늘 기록 이어서 하기". 오늘 같은 책으로 나눈 읽는 동안의 대화 중
 *       가장 최근 것을 다시 연다(`status: active`). 위기로 잠긴 대화와 다른
 *       날짜 대화는 열지 않는다. 다음 `endSession`이 하루 카드를 갱신한다.
 * 인자: uid — 사용자 id
 *       bookId — 서재 책 문서 id
 *       now — 지금 시각(밀리초)
 * 반환: 다시 연 세션 결과. 오늘 대화가 없으면 null(부르는 쪽이 새로 만든다)
 * 근거: 기획 — 최종기획서 4-4 "같은 날 같은 책 재진입: 오늘 기록 이어서
 *       하기", 10단계 결정 표
 */
async function reopenToday(uid: string, bookId: string, now: number): Promise<TurnResult | null> {
  const db = getFirestore();
  const today = kstDate(now);
  const rows = (await db.collection(`users/${uid}/sessions`).where('bookId', '==', bookId).where('date', '==', today).get())
    .docs.filter((d) => d.get('mode') !== 'completion' && d.get('crisisFlagged') !== true &&
      (d.get('crisisNotifiedLevel') ?? 0) < 2)
    .sort((a, b) => ((b.get('updatedAt') as Timestamp | undefined)?.toMillis() ?? 0) -
      ((a.get('updatedAt') as Timestamp | undefined)?.toMillis() ?? 0));
  const target = rows[0];
  if (!target) return null;
  const stamp = Timestamp.fromMillis(now);
  await target.ref.update({ status: 'active', resumedAt: stamp, updatedAt: stamp });
  logger.info('startSession', { uid: uid.slice(0, 6), mode: 'daily', todayResume: true });
  return { sessionId: target.id, messages: await loadMessages(uid, target.id), locked: false,
    crisisLevel: target.get('crisisLevelMax') ?? 0 };
}

/**
 * 작성: 2026-12-01 14:27 · 박건준
 * 함수: readCarryOver
 * 목적: "어제 이야기 이어서"의 이전 세션을 읽는다. 본인 세션이고 같은 책의
 *       읽는 동안 대화이며 위기 세션이 아니어야 한다.
 * 인자: uid — 사용자 id
 *       bookId — 서재 책 문서 id
 *       previousId — 이전 세션 id
 * 반환: 이어 갈 값. 쓸 수 없으면 `failed-precondition`
 */
async function readCarryOver(uid: string, bookId: string, previousId: string): Promise<CarryOver> {
  const db = getFirestore();
  const prev = await db.doc(sessionPath(uid, previousId)).get();
  if (!prev.exists || prev.get('bookId') !== bookId || prev.get('mode') === 'completion' || prev.get('crisisFlagged') === true) {
    throw new HttpsError('failed-precondition', '이어 갈 지난 대화를 찾지 못했어. 새 이야기로 시작해 줘.');
  }
  const text = (v: unknown, max: number) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
  const preview = prev.get('preview') as { lastUserWords?: unknown } | undefined;
  return { sessionId: previousId, date: text(prev.get('date'), 10), summary: text(prev.get('summary'), 800),
    lingeringQuestion: text(prev.get('lingeringQuestion'), 120), lastUserWords: text(preview?.lastUserWords, 120) };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: startSession
 * 목적: 대화 세션을 시작한다.
 *       1. 이미 있는 세션이면 그 메시지를 그대로 돌려준다(다시 불러도 안전)
 *       2. `todayResume`이면 오늘 같은 책 대화를 다시 연다(없으면 새로 만든다)
 *       3. 서재 책을 확인한다
 *       4. `continueFrom`이면 이전 세션의 요약·여운 질문·마지막 감상을
 *          `carryOver`로 담고 첫 인사를 "지난번에 ~까지 이야기했지"로 잇는다.
 *          아니면 같은 책의 지난 여운 질문(`bookNotes/{bookId}
 *          .lingeringQuestion`)이 있으면 첫 질문으로 쓰고 지운다. 없으면
 *          "오늘 읽은 부분 어땠어?"(마무리 대화는 다 읽은 인사로 열고, 다 읽은
 *          책을 daily로 열면 다 읽은 책에 맞는 인사로 연다)
 *       5. 세션 문서(책 제목·저자·날짜·하루 카드 id·책 카드 키)와 첫 메시지를
 *          한 배치로 만든다
 *       6. dossier가 없거나 실패했으면 다시 만들기를 요청한다(기다리지 않음)
 * 인자: uid — 사용자 id
 *       input — sessionId·bookId·tone·mode·continueFrom(이전 세션 id)·
 *       todayResume
 *       deps — 시계
 * 반환: 세션 id와 첫 메시지(오늘 기록을 다시 열면 그 세션 id와 메시지)
 * 근거: 기획 — 최종기획서 4-4 "오늘의 이야기" 흐름 3("오늘 읽은 부분 어땠어?"
 *       부터, 지난 여운 질문이 있으면 이어서), 10단계 결정 "시작 시트" 표
 */
export async function startSession(uid: string,
    input: { sessionId: string; bookId: string; tone: string; mode?: 'daily' | 'completion'; continueFrom?: string;
      todayResume?: boolean },
    deps: Pick<ChatDeps, 'now'>): Promise<TurnResult> {
  const db = getFirestore();
  const sessionId = input.sessionId;
  const mode = input.mode ?? 'daily';
  const sessionRef = db.doc(sessionPath(uid, sessionId));
  const existing = await sessionRef.get();
  if (existing.exists) {
    return { sessionId, messages: await loadMessages(uid, sessionId), locked: (existing.get('crisisNotifiedLevel') ?? 0) >= 2,
      crisisLevel: existing.get('crisisLevelMax') ?? 0 };
  }
  if (mode === 'daily' && input.todayResume) {
    const reopened = await reopenToday(uid, input.bookId, deps.now());
    if (reopened) return reopened;
  }
  const book = await readShelfBook(uid, input.bookId);
  if (!book || !book.title) throw new HttpsError('failed-precondition', '책장에서 이 책을 찾지 못했어.');
  const carryOver = mode === 'daily' && input.continueFrom ? await readCarryOver(uid, input.bookId, input.continueFrom) : null;
  const noteRef = db.doc(`users/${uid}/bookNotes/${input.bookId}`);
  const note = await noteRef.get();
  const noteLingering = mode === 'daily' && typeof note.get('lingeringQuestion') === 'string'
    ? (note.get('lingeringQuestion') as string).trim() : '';
  const lingering = carryOver ? carryOver.lingeringQuestion : noteLingering;
  // 모르는 책(v4 limited)이면 첫 인사에서 솔직하게 말한다
  const limited = !!book.isbn && (await db.doc(`bookDossiers/${book.isbn}`).get()).get('status') === 'limited';
  const opening: ChatMessage = mode === 'completion' ? {
    role: 'assistant', kind: 'opening', order: 0, tone: input.tone,
    greeting: `「${book.title}」 다 읽었구나! 끝까지 함께해서 기뻐. 🐸`,
    content: '다 읽은 지금, 가장 오래 남는 생각은 뭐야?', choices: OPENING_CHOICES, bookDocumentId: input.bookId,
  } : {
    role: 'assistant', kind: 'opening', order: 0, tone: input.tone,
    greeting: carryOver
      ? carryOver.lastUserWords
        ? `왔구나! 지난번에 "${carryOver.lastUserWords}"까지 이야기했지. 🐸`
        : `왔구나! 「${book.title}」 지난번 이야기에 이어서 해 보자. 🐸`
      : limited
        ? `왔구나! 「${book.title}」은 내가 자세히 몰라서, 네가 읽은 내용을 들려주면 같이 이야기할게. 🐸`
      : book.completed
        ? `왔구나! 「${book.title}」 다 읽은 책이지. 다시 떠오른 생각을 들려줘. 🐸`
        : `왔구나! 「${book.title}」, 오늘 읽은 만큼만 이야기해 보자. 🐸`,
    content: lingering ? `지난번에 남겨 둔 질문이 있어. ${lingering}`
      : book.completed ? '다시 떠올려 보니 어떤 장면이 남아 있어?' : '오늘 읽은 부분 어땠어?',
    choices: OPENING_CHOICES, bookDocumentId: input.bookId,
  };
  const now = Timestamp.fromMillis(deps.now());
  const date = kstDate(deps.now());
  const session: SessionDoc = {
    bookId: input.bookId, bookTitle: book.title, author: book.author, isbn: book.isbn, mode, date,
    entryId: mode === 'daily' ? entryIdOf(date, input.bookId) : null, bookKey: bookKeyOf(book.isbn, input.bookId),
    tone: input.tone, status: 'active',
    turnCount: 0, nextOrder: 1, summary: '', summarizedUpTo: -1, usedQuestionTypes: [], counterpointUsed: false,
    crisisLevelMax: 0, crisisNotifiedLevel: 0, crisisFlagged: false, lingeringQuestion: '',
    materialCount: 0, lastContinueAt: -1, connectionUsed: false, memorySearches: 0,
    ...(carryOver ? { carryOver } : {}),
  };
  const batch = db.batch();
  batch.create(sessionRef, { ...session, createdAt: now, updatedAt: now });
  batch.set(db.doc(messagePath(uid, sessionId, 0)), { ...opening, createdAt: now });
  // 책 노트의 여운 질문은 이번에 썼거나 이어 간 이전 세션의 것이면 지운다
  if (noteLingering && (!carryOver || note.get('lingeringFrom') === carryOver.sessionId || noteLingering === lingering)) {
    batch.set(noteRef, { lingeringQuestion: FieldValue.delete(), lingeringUsedBy: sessionId }, { merge: true });
  }
  await batch.commit();
  if (book.isbn) await requestDossierIfNeeded(uid, book.isbn, book, deps.now());
  logger.info('startSession', { uid: uid.slice(0, 6), mode, lingering: !!lingering, continued: !!carryOver,
    hasIsbn: !!book.isbn });
  return { sessionId, messages: [opening], locked: false, crisisLevel: 0 };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 함수: crisisMessage
 * 목적: 위기 안내 메시지를 만든다. 캐릭터 연출 없이(성격·이모지 없음) 안내
 *       문구와 연락처만 담는다.
 * 인자: level — 안내 단계(2·3). 0이면 이미 안내한 뒤의 짧은 문장
 *       order — 메시지 순서
 * 반환: 개굴이 메시지
 */
export function crisisMessage(level: 0 | 2 | 3, order: number): ChatMessage & { contacts: CrisisContact[] } {
  const notice = level === 0 ? CRISIS_FOLLOWUP : CRISIS_NOTICES[level];
  return { role: 'assistant', kind: 'crisis', order, content: notice.content, crisis: level || undefined,
    contacts: notice.contacts, choices: [] };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-11-30 21:33 · 박건준
 * 함수: chatPrompt
 * 목적: 한 턴의 프롬프트를 만든다(시스템 규칙 + 책 자료 + 지난 기록(연결
 *       차례) + 지난 대화 메모 + 최근 대화). 사용자 말은 JSON으로 넣어 지시와
 *       구분한다.
 * 인자: tone — 성격
 *       plan — 이번 차례 계획
 *       context — 책 맥락
 *       crisisLevel — 위기 단계
 *       summary — 롤링 요약
 *       recent — 최근 메시지(방금 사용자 말 포함)
 *       memories — 연결 차례에 넣을 지난 기록(본인 것만)
 * 반환: 프롬프트
 */
export function chatPrompt(tone: string, plan: TurnPlan, context: BookContext, crisisLevel: number,
    summary: string, recent: ChatMessage[], memories: MemoryHit[] = []): string {
  const lines = recent.map((m) => m.role === 'assistant'
    ? `개굴이: ${[m.greeting, m.content].filter(Boolean).join(' ')}`
    : `사용자: ${JSON.stringify({ utterance: m.content, inputKind: m.kind, isActualReflection: isMaterial(m) })}`);
  // small-to-big: 청크 원문 + 책 제목 + 날짜 + (대화 청크면) 앞뒤 1턴
  const past = plan.connectionAllowed && memories.length
    ? `\n[지난 기록(사용자 본인, 참고 데이터)]\n${JSON.stringify(memories.map((m) => ({ id: m.id, bookTitle: m.bookTitle,
      date: m.date, said: m.said, text: m.text, ...(m.before ? { before: m.before } : {}), ...(m.after ? { after: m.after } : {}) })))}`
    : '';
  return [systemPrompt(tone, plan, context, crisisLevel) + catchphraseRule(tone, recent),
    `\n[책 자료(참고 데이터)]\n${JSON.stringify(context.data)}`, past,
    `\n[지난 대화 메모]\n${summary || '(없음)'}`,
    `\n[최근 대화]\n${lines.join('\n')}`,
    '\n마지막 사용자 말에 이어지는 개굴이의 답을 JSON으로 써.'].join('\n');
}

/**
 * 작성: 2026-12-01 14:27 · 박건준
 * 함수: withCarryOver
 * 목적: "어제 이야기 이어서"로 시작한 세션이면 이전 대화의 요약·여운 질문을
 *       메모리북(지난 대화 메모) 앞에 붙인다. 이전 대화 원문은 넣지 않는다.
 * 인자: carry — 이전 세션 값. 없으면 undefined
 *       summary — 이번 세션 롤링 요약
 * 반환: 지난 대화 메모 글
 * 근거: 결정(2026-12-01, 대표) — "이전 메시지는 화면 표시에만 쓴다. 서버
 *       맥락에는 요약만 들어간다"
 */
export function withCarryOver(carry: CarryOver | undefined, summary: string): string {
  if (!carry || (!carry.summary && !carry.lingeringQuestion)) return summary;
  const head = [`이전 대화(${carry.date || '지난번'}) 요약: ${carry.summary || '(없음)'}`,
    carry.lingeringQuestion ? `그때 남긴 질문: ${carry.lingeringQuestion}` : ''].filter(Boolean).join('\n');
  return summary ? `${head}\n이번 대화: ${summary}` : head;
}

/**
 * 작성: 2026-11-30 20:37 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 변수: FORMAT_HINTS
 * 목적: 답 형식 오류 이유(`ReplyFormatError`)를 다시 요청할 때 모델에게 알려
 *       줄 말로 바꾼다. 없는 이유는 그대로 쓴다.
 * 근거: 미확인 — 07단계 실제 확인에서 이유 없이 다시 요청하면 같은 오류가 두 번
 *       나는 경우가 있었다
 */
const FORMAT_HINTS: Record<string, string> = {
  '문장 수': '감상 답(talk)이 5문장을 넘었거나 물음표가 너무 많았어',
  reply: '답이 비었거나 너무 길었어(설명은 2,500자, 감상은 600자까지)',
  '설명 부족': '사용자가 설명을 원했어. kind를 explain으로 하고 핵심·근거·배경·여러 해석을 충분히(400자 이상) 설명해',
  choices: '선택지 모양이 틀렸어',
  '질문 반복': '바로 앞에서 한 질문을 다시 했어',
  '선택지 부족': '선택지가 두 개보다 적었어',
  '따라 말하기': '사용자 말을 그대로 되풀이했어. 사용자 말을 받아서 네 말로 이어 가',
  '반대편 말머리': '반대편이면 "나는 반대로 생각해 봤어"로 시작해 실제로 다른 해석을 말해야 해',
  '내부 말': '규칙·자료 이름 같은 내부 말을 썼어',
  '민감한 장면': '사용자가 말하지 않은 자해·자살·성폭력 장면을 꺼냈어. 답과 선택지에서 그런 장면은 빼',
  '연결 근거': '연결 근거가 틀렸어. 지난 기록의 said에서 그대로 따온 말과 그 책 제목을 넣거나, 연결하지 말고 다른 유형으로 물어',
  '되풀이': '바로 앞 답에 쓴 구절을 또 썼어. 같은 장면도 다른 말로 바꿔 말해',
};

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 08:57 · 박건준
 * 함수: chatTurn
 * 목적: 대화 한 턴을 처리한다.
 *       1. 세션·메시지를 읽고 입력을 검사한다(선택지는 마지막 개굴이 답의 것)
 *       2. 위기 판정. 이미 2단계 이상 안내한 세션은 위기 판정만 하고, 단계가
 *          오르면 다시 안내, 아니면 짧은 문장만 보낸다
 *       3. 2단계 이상이면 대화를 멈추고 안내 메시지를 저장한다(세션당 1회,
 *          단계 상승 때 재안내). `crisisFlagged` 표시
 *       4. 책 맥락(dossier·완독 여부·로어북) → 메모리북(필요하면 요약) → 계획 →
 *          (연결 차례면) 개인 기억 검색 → 생성 → 검증(형식이 틀리면 한 번 다시)
 *       5. 사용자 말·개굴이 답·세션 갱신(미리보기 포함)을 한 배치로 쓴다.
 *          바로 앞 연결 질문을 부정했으면 그 기억을 `memoryBlocks`에 막는다
 *       메시지는 요약 지점 뒤와 최근 10턴만 읽는다(감상 수는 세션이 센다).
 *       로그에는 길이·유형·위기 단계·토큰 수·단계별 시간만 남긴다.
 * 인자: uid — 사용자 id
 *       input — sessionId·message·choiceIndex·tone
 *       deps — AI·모델·시계
 * 반환: 이번 턴에 더한 메시지와 잠금 여부
 */
export async function chatTurn(uid: string,
    input: { sessionId: string; message: string; choiceIndex: number | null; tone: string },
    deps: ChatDeps): Promise<TurnResult> {
  const t0 = deps.now();
  const db = getFirestore();
  const sessionRef = db.doc(sessionPath(uid, input.sessionId));
  const snap = await sessionRef.get();
  if (!snap.exists) throw new HttpsError('not-found', '대화를 찾지 못했어. 홈에서 책을 다시 열어 줘.');
  const session = snap.data() as SessionDoc;
  // 요약 지점 뒤와 최근 10턴만 읽는다(감상 수는 세션이 센 값. 07 세션은 전부 읽는다)
  const counted = typeof session.materialCount === 'number';
  const from = counted ? Math.min(session.summarizedUpTo ?? -1, session.nextOrder - 1 - RECENT_TURNS * 2) : -1;
  const messages = await loadMessages(uid, input.sessionId, from);
  const text = input.message.trim();
  let kind = userKindOf(text);
  if (input.choiceIndex !== null) {
    const last = [...messages].reverse().find((m) => m.role === 'assistant');
    const choice: Choice | undefined = last?.choices?.[input.choiceIndex];
    if (!choice || choice.value !== text || choice.kind === 'compose') {
      throw new HttpsError('failed-precondition', '선택지가 바뀌었어. 대화를 다시 열고 골라 줘.');
    }
    kind = choice.kind;
  }
  const order = session.nextOrder;
  const userMessage: ChatMessage = { role: 'user', content: text, kind, order };
  const now = Timestamp.fromMillis(deps.now());
  const base = counted ? { materials: session.materialCount ?? 0, lastContinueAt: session.lastContinueAt ?? -1 }
    : materialCounts(messages);
  const materialCount = base.materials + (isMaterial(userMessage) ? 1 : 0);
  const lastContinueAt = text === CONTINUE_REQUEST ? materialCount : base.lastContinueAt;
  // 바로 앞 개굴이 답이 연결 질문이고 사용자가 부정했으면 그 기억을 막는다
  const lastAssistant = [...messages].reverse().find((m) => m.role === 'assistant');
  const deniedChunk = lastAssistant?.connection && isDenial(text) ? lastAssistant.connection : '';
  const recentForCrisis = messages.slice(-6);
  const typed = kind === 'answer' || kind === 'compose' || kind === 'unsure';
  const crisis = typed ? await assessCrisis(deps.ai, deps.models.crisis, text, recentForCrisis)
    : { level: 0, method: 'none' as const, usage: null };
  const tCrisis = deps.now();
  const levelMax = Math.max(session.crisisLevelMax ?? 0, crisis.level);

  // 위기 2단계 이상: 대화를 멈추고 안내한다
  if (crisis.level >= 2 || session.crisisNotifiedLevel >= 2) {
    const notify = crisis.level >= 2 && crisis.level > session.crisisNotifiedLevel;
    const reply = crisisMessage(notify ? (crisis.level as 2 | 3) : 0, order + 1);
    const batch = db.batch();
    batch.set(db.doc(messagePath(uid, input.sessionId, order)), { ...userMessage, createdAt: now });
    batch.set(db.doc(messagePath(uid, input.sessionId, order + 1)), { ...stripUndefined(reply), createdAt: now });
    batch.update(sessionRef, {
      nextOrder: order + 2, crisisLevelMax: levelMax, crisisFlagged: true, status: 'active', updatedAt: now,
      materialCount, lastContinueAt, ...(notify ? { crisisNotifiedLevel: crisis.level } : {}),
    });
    await batch.commit();
    logger.info('chatTurn', { uid: uid.slice(0, 6), crisisLevel: crisis.level, crisisMethod: crisis.method,
      notified: notify, ms: deps.now() - t0 });
    return { sessionId: input.sessionId, messages: [userMessage, stripUndefined(reply)], locked: true,
      crisisLevel: levelMax };
  }

  // 책 맥락
  const book = await readShelfBook(uid, session.bookId) ?? { title: session.bookTitle ?? '', author: session.author ?? '',
    isbn: session.isbn ?? null, completed: false };
  if (session.mode === 'completion') book.completed = true; // 다 읽은 뒤 마무리 대화는 결말 제한이 풀린다
  let dossier: DossierView | null = null;
  let spoilers: string[] = [];
  if (book.isbn) {
    const d = await db.doc(`bookDossiers/${book.isbn}`).get();
    if (d.exists) dossier = d.data() as DossierView;
    if (book.completed && dossier?.status === 'ready') {
      const s = await db.doc(`bookDossiers/${book.isbn}/private/spoilers`).get();
      spoilers = Array.isArray(s.get('spoilers')) ? s.get('spoilers') as string[] : [];
    }
  }
  const all = [...messages, userMessage];
  const recentUserText = all.filter((m) => m.role === 'user').slice(-3).map((m) => m.content).join(' ');
  const context = buildBookContext(book, dossier, spoilers, recentUserText);

  // 메모리북(최근 10턴 원문 + 그 앞은 롤링 요약)
  let summary = session.summary ?? '';
  let summarizedUpTo = session.summarizedUpTo ?? -1;
  const { older } = splitMemory(all.filter((m) => m.order > summarizedUpTo));
  if (older.length > 0) {
    const rolled = await rollSummary(deps.ai, deps.models.chat, summary, older);
    summary = rolled.summary;
    summarizedUpTo = older[older.length - 1].order;
  }
  const recent = all.slice(-RECENT_TURNS * 2);

  // 진행 계획과 개인 기억(연결 질문을 쓸 수 있는 차례에만 찾는다)
  let plan = planTurn(all, { mode: context.mode, usedQuestionTypes: session.usedQuestionTypes ?? [],
    counterpointUsed: !!session.counterpointUsed, crisisLevel: levelMax, turnCount: session.turnCount ?? 0,
    connectionUsed: !!session.connectionUsed, memorySearches: session.memorySearches ?? 0,
    materials: materialCount, lastContinueAt, connectionDenied: !!deniedChunk });
  let memory: RetrieveResult | null = null;
  if (plan.connectionEligible) {
    memory = await retrieveMemories(uid, {
      query: memoryQuery(all.filter(isMaterial).map((m) => m.content), summary),
      sessionId: input.sessionId, entryId: session.entryId ?? null, bookKey: session.bookKey ?? bookKeyOf(book.isbn, session.bookId),
    }, { ai: deps.ai, embeddingModel: deps.models.embedding, now: deps.now });
    if (memory.hits.length > 0) plan = allowConnection(plan);
  }
  const memories = memory?.hits ?? [];
  const prompt = chatPrompt(input.tone, plan, context, levelMax, withCarryOver(session.carryOver, summary), recent, memories);
  const tContext = deps.now();
  const schema = replySchema(plan);
  // 사용자가 묻거나 설명을 원하면(위기 0단계) 짧은 감상 답을 다시 요청한다
  const wantExplain = levelMax === 0 && wantsExplanation(userMessage.content, plan.userAsked);
  const options = { allowCounterpoint: plan.counterpointAllowed, suggestStory: plan.suggestStory,
    allowedTypes: plan.allowedTypes as string[], wantExplain,
    memories: plan.connectionAllowed ? memories.map((m) => ({ id: m.id, said: m.said, bookTitle: m.bookTitle })) : [] };
  let parsed;
  let tokens = 0;
  try {
    const first = await deps.ai.json(deps.models.chat, prompt, schema);
    tokens += first.usage.totalTokens;
    parsed = parseReply(first.text, all, options);
  } catch (error) {
    if (!(error instanceof ReplyFormatError)) throw error;
    const reason = error.message.replace(/^대화 답 형식 오류: /u, '');
    logger.info('대화 답 형식 다시 요청', { reason });
    const retry = await deps.ai.json(deps.models.chat, `${prompt}\n방금 답은 형식이 틀렸어(${FORMAT_HINTS[reason] ?? reason}). ` +
      '출력 형식을 다시 확인해 줘. 설명 차례(kind=explain)는 충분히 자세히 2,500자 이하, 감상 차례(kind=talk)는 ' +
      '2~5문장 600자 이하·질문 하나, 앞에서 했던 질문 반복 금지, 정리 차례가 아니면 서로 다른 선택지 두 개(각 30자 이내). ' +
      `kind/reply/quote/choices/perspective/questionType${plan.connectionAllowed ? '/memoryId/memoryQuote' : ''} JSON.`, schema);
    tokens += retry.usage.totalTokens;
    try {
      parsed = parseReply(retry.text, all, { ...options, lenient: true });
    } catch (again) {
      if (again instanceof ReplyFormatError) {
        logger.warn('대화 답 형식 오류 두 번', { reason: again.message });
        throw new HttpsError('unavailable', '개굴이가 답을 정리하지 못했어. 한 번만 다시 보내 줘.');
      }
      throw again;
    }
  }
  const tGenerate = deps.now();
  const reply: ChatMessage = {
    role: 'assistant', kind: 'reply', answerKind: parsed.kind, order: order + 1, content: parsed.content, quote: parsed.quote,
    choices: parsed.choices, perspective: parsed.counterpoint ? 'opposite' : 'normal', counterpoint: parsed.counterpoint,
    suggestStory: plan.suggestStory, tone: input.tone, questionType: parsed.questionType,
    ...(parsed.connection ? { connection: parsed.connection } : {}),
  };

  // 저장
  const lastMaterial = [...all].reverse().find(isMaterial);
  const batch = db.batch();
  batch.set(db.doc(messagePath(uid, input.sessionId, order)), { ...userMessage, createdAt: now });
  batch.set(db.doc(messagePath(uid, input.sessionId, order + 1)), { ...reply, createdAt: now });
  batch.update(sessionRef, {
    nextOrder: order + 2, turnCount: (session.turnCount ?? 0) + 1, tone: input.tone, status: 'active',
    usedQuestionTypes: parsed.questionType === 'none' ? session.usedQuestionTypes ?? []
      : [...(session.usedQuestionTypes ?? []), parsed.questionType],
    counterpointUsed: !!session.counterpointUsed || parsed.counterpoint,
    crisisLevelMax: levelMax, summary, summarizedUpTo, updatedAt: now, materialCount, lastContinueAt,
    connectionUsed: !!session.connectionUsed || !!parsed.connection,
    ...(parsed.connection ? { connectionChunkId: parsed.connection } : {}),
    ...(memory ? { memorySearches: (session.memorySearches ?? 0) + 1 } : {}),
  });
  // 부정당한 연결은 다시 쓰지 않는다(서버 전용 memoryBlocks)
  if (deniedChunk) batch.set(db.doc(`${memoryBlocksPath(uid)}/${deniedChunk}`), { sessionId: input.sessionId, createdAt: now });
  // 홈 "이어서 이야기하기" 미리보기는 세션에 둔다
  batch.set(sessionRef, {
    preview: { ...(lastMaterial ? { lastUserWords: lastMaterial.content.slice(0, 200) } : {}),
      materialCount, lastTalkAt: now },
  }, { merge: true });
  await batch.commit();
  const tSave = deps.now();
  logger.info('chatTurn', {
    uid: uid.slice(0, 6), inputLength: text.length, inputKind: kind, replyLength: parsed.content.length,
    questionType: parsed.questionType, counterpoint: parsed.counterpoint, crisisLevel: crisis.level,
    crisisMethod: crisis.method, mode: context.mode, summarized: older.length > 0, tokens, loaded: messages.length,
    memory: memory ? { reason: memory.reason, candidates: memory.candidates, hits: memory.hits.length,
      top: memory.hits[0]?.score ?? null, ms: memory.ms } : null, connection: !!parsed.connection, denied: !!deniedChunk,
    msCrisis: tCrisis - t0, msContext: tContext - tCrisis, msGenerate: tGenerate - tContext, msSave: tSave - tGenerate,
    ms: tSave - t0,
  });
  return { sessionId: input.sessionId, messages: [userMessage, reply], locked: false, crisisLevel: levelMax };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 함수: stripUndefined
 * 목적: Firestore에 쓸 수 없는 undefined 필드를 뺀다.
 * 인자: value — 메시지
 * 반환: undefined 필드를 뺀 메시지
 */
function stripUndefined<T extends object>(value: T): T {
  return Object.fromEntries(Object.entries(value).filter(([, v]) => v !== undefined)) as T;
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 변수: END_SCHEMA
 * 목적: 세션 종료 출력 스키마(여운 질문, 최종 요약).
 */
const END_SCHEMA = {
  type: 'object',
  properties: { lingeringQuestion: { type: 'string' }, summary: { type: 'string' } },
  required: ['lingeringQuestion', 'summary'],
} as const;

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-01 02:02 · 박건준
 * 함수: endSession
 * 목적: 세션을 마친다. 여운 질문 1개와 최종 요약을 저장하고, 같은 책의 다음
 *       세션이 쓸 수 있게 여운 질문을 책 노트에도 적는다.
 *       - 실제 감상이 없거나 위기 2단계 이상 세션은 AI 없이 상태만 바꾼다
 *       - 이미 마친 세션이면 저장한 여운 질문을 돌려준다
 *       - 읽는 동안의 대화(daily)에 실제 감상이 있으면 하루 카드를 자동으로
 *         만든다(`buildDaily`, 감상이 지난번과 같으면 넘긴다). 실패해도 세션
 *         종료는 성공이다
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 *       deps — AI·모델·시계
 * 반환: 여운 질문(없으면 빈 문자열)과 하루 카드 결과(만들었으면)
 * 근거: 기획 — 최종기획서 4-1 "세션 종료 시 여운 질문 저장 → 다음 세션 시작점"
 */
export async function endSession(uid: string, sessionId: string, deps: ChatDeps):
    Promise<{ lingeringQuestion: string; card?: BuildResult }> {
  const result = await finishSession(uid, sessionId, deps);
  const session = (await getFirestore().doc(sessionPath(uid, sessionId)).get()).data() as SessionDoc | undefined;
  if (!session?.entryId || session.mode === 'completion' || session.crisisFlagged) return result;
  try {
    const card = await buildDaily(uid, session.entryId, { ai: deps.ai, model: deps.models.card ?? deps.models.chat,
      now: deps.now }, { auto: true });
    return { ...result, card };
  } catch (error) {
    // 하루 카드 자동 만들기가 실패해도 세션 종료는 성공이다(앱은 카드 화면에서 다시 만든다)
    logger.warn('세션 종료 하루 카드 실패', { error: error instanceof Error ? error.name : 'unknown' });
    return result;
  }
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: finishSession
 * 목적: 세션을 마치는 본체(여운 질문·최종 요약 저장). `endSession`이 부른다.
 * 인자: uid — 사용자 id
 *       sessionId — 세션 id
 *       deps — AI·모델·시계
 * 반환: 여운 질문(없으면 빈 문자열)
 */
async function finishSession(uid: string, sessionId: string, deps: ChatDeps): Promise<{ lingeringQuestion: string }> {
  const db = getFirestore();
  const sessionRef = db.doc(sessionPath(uid, sessionId));
  const snap = await sessionRef.get();
  if (!snap.exists) throw new HttpsError('not-found', '대화를 찾지 못했어.');
  const session = snap.data() as SessionDoc;
  const now = Timestamp.fromMillis(deps.now());
  if (session.status === 'ended' && session.lingeringQuestion) return { lingeringQuestion: session.lingeringQuestion };
  const messages = await loadMessages(uid, sessionId);
  if (session.crisisFlagged || !messages.some(isMaterial)) {
    await sessionRef.update({ status: 'ended', endedAt: now, updatedAt: now });
    return { lingeringQuestion: '' };
  }
  const recent = messages.filter((m) => m.order > (session.summarizedUpTo ?? -1));
  const prompt = `독서 대화를 마무리한다. 다음 두 가지를 JSON으로 만들어.
- lingeringQuestion: 다음에 같은 책으로 이야기할 때 꺼낼 여운 질문 하나. 사용자가 말한 생각에서 이어지는 질문, 80자 이하, 물음표 하나. 개굴이 말투의 편한 반말로 써(예: "~일까?", "~했어?"). "~요", "~니까" 같은 존댓말은 쓰지 마.
  사용자의 생활·감정을 캐묻지 말고 책과 생각에 대해서만 묻는다.
- summary: 사용자가 실제로 한 말(생각·느낌·장면)만 600자 이하로 정리. 개굴이 말이나 고르지 않은 선택지는 사용자 생각으로 쓰지 않는다.

[지난 대화 메모]
${session.summary || '(없음)'}

[대화]
${transcript(recent)}`;
  let lingeringQuestion = '';
  let summary = session.summary ?? '';
  try {
    const result = await deps.ai.json(deps.models.chat, prompt, END_SCHEMA);
    const parsed = JSON.parse(result.text) as { lingeringQuestion?: unknown; summary?: unknown };
    if (typeof parsed.lingeringQuestion === 'string') lingeringQuestion = parsed.lingeringQuestion.trim().slice(0, 120);
    // 존댓말 여운 질문은 개굴이 말투가 아니라 버린다(11단계, 존댓말 사례)
    if (/(요|니까|세요|십시오)\s*[?？]?\s*$/u.test(lingeringQuestion)) lingeringQuestion = '';
    if (typeof parsed.summary === 'string' && parsed.summary.trim()) summary = parsed.summary.trim().slice(0, 800);
  } catch (error) {
    // 마무리 생성이 실패해도 세션은 마친다(앱 흐름을 막지 않는다)
    logger.warn('여운 질문 만들기 실패', { error: error instanceof Error ? error.name : 'unknown' });
  }
  const batch = db.batch();
  batch.update(sessionRef, { status: 'ended', lingeringQuestion, summary,
    summarizedUpTo: messages[messages.length - 1].order, endedAt: now, updatedAt: now });
  if (lingeringQuestion) {
    batch.set(db.doc(`users/${uid}/bookNotes/${session.bookId}`),
      { lingeringQuestion, lingeringFrom: sessionId, updatedAt: now }, { merge: true });
  }
  await batch.commit();
  logger.info('endSession', { uid: uid.slice(0, 6), lingering: !!lingeringQuestion, messages: messages.length });
  return { lingeringQuestion };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 함수: normalizeTone
 * 목적: 성격 id를 검사한다. 모르는 값(지운 `mirror` 포함)은 basic이다.
 * 인자: tone — 받은 값
 * 반환: 성격 id
 */
export function normalizeTone(tone: unknown): string {
  return typeof tone === 'string' && TONES.includes(tone) ? tone : 'basic';
}
