import { FieldValue, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { AiClient, AiError, AiResult, AiUsage, vertexClient } from '../ai/gemini';
import { isKilled } from '../core/kill_switch';
import {
  DOSSIER_DAILY_PER_USER, DOSSIER_MAX_INSTANCES, DOSSIER_PENDING_STALE_MS, DOSSIER_RETRY_AFTER_MS,
  EMBEDDING_DIMENSIONS, REGION,
} from '../core/limits';
import { readAiModels, readSettings } from '../core/params';
import { kstDateKey, rateLimitDoc } from '../core/paths';
import { recordUsage } from '../core/usage';
import { lookupSeoji, NL_CERT_KEY, SeojiBook } from './nl_seoji';
import { DOSSIER_SCHEMA, researchPrompt, structurePrompt } from './prompts/dossier';

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-01 14:23 · 박건준
 * 변수: DOSSIER_VERSION
 * 목적: dossier 문서 모양·프롬프트 버전. 바꾸면 올린다.
 *       - 1: 첫 버전(06)
 *       - 2: 구간 결말 금지, 검색 강제(두 번 호출), 출처 0개면 확신도 하향,
 *         서재 제목·저자 입력(07)
 *       - 3: 스포일러 없는 소개 `intro`(10). 예전 판은 일부러 다시 만들지
 *         않는다(대화는 intro 없이 인물·주제·분위기만 쓴다)
 */
export const DOSSIER_VERSION = 3;

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-01 14:23 · 박건준
 * 변수: LIMITS
 * 목적: AI 출력 글자 수·개수 상한. 넘으면 검증에 실패한다.
 * 근거: 미확인 — 화면과 대화 자료에 쓰기 알맞은 길이로 정한 값
 */
const LIMITS = {
  title: 300, author: 100, authors: 10, publisher: 200, summary: 1500, intro: 400,
  characters: 12, name: 60, role: 60, description: 200,
  words: 8, word: 20, segmentsMin: 5, segmentsMax: 10, segmentTitle: 80, segmentSummary: 600,
  spoilers: 10, spoiler: 600,
};

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-01 14:23 · 박건준
 * 클래스: DossierContent
 * 목적: 검증을 마친 AI 출력.
 *       - intro: 스포일러 없는 소개. 결말과 많이 겹쳐 버렸으면 빈 글
 *       - introDropped: intro를 버렸으면 true(로그용)
 */
export interface DossierContent {
  confidence: 'high' | 'medium' | 'low';
  title: string;
  authors: string[];
  publisher: string;
  summary: string;
  intro: string;
  introDropped: boolean;
  characters: { name: string; role: string; description: string }[];
  themes: string[];
  moods: string[];
  plotSegments: { order: number; approxStartPercent: number; title: string; summary: string }[];
  spoilers: string[];
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 클래스: DossierStatus
 * 목적: dossier 상태. pending(만드는 중), ready(완성), unknown(책을 모름),
 *       failed(실패), deferred(kill switch·한도로 미룸).
 */
export type DossierStatus = 'pending' | 'ready' | 'unknown' | 'failed' | 'deferred';

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 함수: isIsbn13
 * 목적: ISBN-13인지 확인한다(978·979로 시작, 검증 숫자 일치).
 * 인자: value — 책 id
 * 반환: ISBN-13이면 true
 * 식: 자리마다 1과 3을 번갈아 곱한 합이 10의 배수
 */
export function isIsbn13(value: unknown): value is string {
  if (typeof value !== 'string' || !/^97[89]\d{10}$/.test(value)) return false;
  const sum = [...value].reduce((total, digit, i) => total + Number(digit) * (i % 2 === 0 ? 1 : 3), 0);
  return sum % 10 === 0;
}

/**
 * 작성: 2026-12-01 14:23 · 박건준
 * 변수: INTRO_SHARED_RUN, INTRO_GRAM_SHARE
 * 목적: intro가 결말 쪽 글과 많이 겹치는지 보는 기준.
 *       - INTRO_SHARED_RUN: 공백·문장부호 뺀 글자가 이만큼 이어서 같으면 겹침
 *       - INTRO_GRAM_SHARE: 결말 쪽 글 한 개의 3글자 조각 중 이 비율 넘게
 *         intro에 있으면 겹침
 * 근거: 미확인 — 인물 이름·책 제목 정도의 짧은 겹침은 허용하고 결말 문장을
 *       바꿔 쓴 것은 잡도록 정한 값. 10단계 실제 확인(3권)으로 본다
 */
const INTRO_SHARED_RUN = 10;
const INTRO_GRAM_SHARE = 0.4;

/**
 * 작성: 2026-12-01 14:23 · 박건준
 * 함수: introOverlapsEnding
 * 목적: intro가 스포일러 문장이나 마지막 줄거리 구간 요약과 많이 겹치는지
 *       본다(공백·문장부호를 빼고 비교).
 *       - 10글자 넘게 이어서 같은 부분이 있거나
 *       - 결말 쪽 글 하나의 3글자 조각 40% 넘게가 intro에 있으면 겹침
 * 인자: intro — 소개
 *       endings — 스포일러 문장과 마지막 구간 요약
 * 반환: 겹치면 true
 * 근거: 결정(2026-12-01, 대표) — "intro에 private/spoilers 문장이나 마지막 구간
 *       요약과 많이 겹치는 내용이 있으면 버린다"
 */
export function introOverlapsEnding(intro: string, endings: string[]): boolean {
  const bare = (t: string) => [...t.replace(/[\s.,!?…~'"“”‘’「」『』()\-:;·]/gu, '')];
  const target = bare(intro).join('');
  for (const ending of endings) {
    const chars = bare(ending);
    for (let i = 0; i + INTRO_SHARED_RUN <= chars.length; i++) {
      if (target.includes(chars.slice(i, i + INTRO_SHARED_RUN).join(''))) return true;
    }
    const grams = new Set<string>();
    for (let i = 0; i + 3 <= chars.length; i++) grams.add(chars.slice(i, i + 3).join(''));
    const shared = [...grams].filter((g) => target.includes(g)).length;
    if (grams.size > 0 && shared / grams.size > INTRO_GRAM_SHARE) return true;
  }
  return false;
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-01 14:23 · 박건준
 * 함수: validateDossier
 * 목적: AI 출력을 검사한다.
 *       - 필수 필드와 타입, 확신도 값
 *       - 글자 수·개수 상한(`LIMITS`)
 *       - 확신도가 high·medium이면 줄거리 구간 5~10개, `order`가 1부터
 *         차례로, `approxStartPercent`가 0~100이고 줄지 않으며 첫 구간 0
 *       - 확신도가 low면 내용 검사는 하지 않는다(뒤에서 비운다)
 *       - intro는 없어도 된다. 결말 쪽 글(스포일러·마지막 구간 요약)과 많이
 *         겹치면 빈 글로 바꾼다(`introOverlapsEnding`)
 * 인자: raw — AI가 돌려준 JSON 값
 * 반환: 검증된 내용. 실패하면 이유를 담은 `Error`
 */
export function validateDossier(raw: unknown): DossierContent {
  const fail = (reason: string): never => { throw new Error(`dossier 검증 실패: ${reason}`); };
  if (typeof raw !== 'object' || raw === null) fail('객체가 아니다');
  const o = raw as Record<string, unknown>;
  const str = (key: string, max: number, value: unknown = o[key]): string => {
    if (typeof value !== 'string') fail(`${key} 문자열 아님`);
    const text = (value as string).trim();
    if (text.length > max) fail(`${key} ${max}자 초과`);
    return text;
  };
  const list = (key: string, maxItems: number, maxLen: number): string[] => {
    const value = o[key];
    if (!Array.isArray(value)) fail(`${key} 목록 아님`);
    const items = (value as unknown[]).map((v) => str(key, maxLen, v)).filter(Boolean);
    if (items.length > maxItems) fail(`${key} ${maxItems}개 초과`);
    return items;
  };
  const confidence = o.confidence;
  if (confidence !== 'high' && confidence !== 'medium' && confidence !== 'low') fail('confidence 값');
  const base = {
    confidence: confidence as DossierContent['confidence'],
    title: str('title', LIMITS.title),
    authors: list('authors', LIMITS.authors, LIMITS.author),
    publisher: str('publisher', LIMITS.publisher),
  };
  if (base.confidence === 'low') {
    return { ...base, summary: '', intro: '', introDropped: false, characters: [], themes: [], moods: [], plotSegments: [],
      spoilers: [] };
  }
  const characters = Array.isArray(o.characters) ? o.characters : fail('characters 목록 아님');
  if ((characters as unknown[]).length > LIMITS.characters) fail('characters 개수');
  const segments = Array.isArray(o.plotSegments) ? o.plotSegments : fail('plotSegments 목록 아님');
  const plot = (segments as unknown[]).map((s) => {
    const seg = (typeof s === 'object' && s !== null ? s : {}) as Record<string, unknown>;
    return {
      order: Number(seg.order), approxStartPercent: Number(seg.approxStartPercent),
      title: str('plotSegments.title', LIMITS.segmentTitle, seg.title),
      summary: str('plotSegments.summary', LIMITS.segmentSummary, seg.summary),
    };
  });
  if (plot.length < LIMITS.segmentsMin || plot.length > LIMITS.segmentsMax) fail('plotSegments 개수');
  plot.forEach((seg, i) => {
    if (seg.order !== i + 1) fail('plotSegments 순서');
    if (!Number.isInteger(seg.approxStartPercent) || seg.approxStartPercent < 0 || seg.approxStartPercent > 100) {
      fail('approxStartPercent 범위');
    }
    if (i === 0 && seg.approxStartPercent !== 0) fail('첫 구간은 0');
    if (i > 0 && seg.approxStartPercent < plot[i - 1].approxStartPercent) fail('approxStartPercent 순서');
    if (!seg.title || !seg.summary) fail('구간 내용 없음');
  });
  const summary = str('summary', LIMITS.summary);
  if (!summary) fail('summary 없음');
  const spoilers = list('spoilers', LIMITS.spoilers, LIMITS.spoiler);
  const rawIntro = o.intro === undefined ? '' : str('intro', LIMITS.intro);
  const introDropped = !!rawIntro && introOverlapsEnding(rawIntro, [...spoilers, plot[plot.length - 1].summary]);
  return {
    ...base,
    summary,
    intro: introDropped ? '' : rawIntro,
    introDropped,
    characters: (characters as unknown[]).map((c) => {
      const ch = (typeof c === 'object' && c !== null ? c : {}) as Record<string, unknown>;
      return { name: str('characters.name', LIMITS.name, ch.name), role: str('characters.role', LIMITS.role, ch.role),
        description: str('characters.description', LIMITS.description, ch.description) };
    }).filter((c) => c.name),
    themes: list('themes', LIMITS.words, LIMITS.word),
    moods: list('moods', LIMITS.words, LIMITS.word),
    plotSegments: plot,
    spoilers,
  };
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-11-30 19:01 · 박건준
 * 클래스: BuiltDossier
 * 목적: `buildDossier` 결과. Firestore에 쓰기 전의 값이다.
 *       `searched`는 검색 출처를 하나라도 받았는지다.
 */
export interface BuiltDossier {
  status: 'ready' | 'unknown';
  content: DossierContent;
  seoji: SeojiBook | null;
  sources: string[];
  searched: boolean;
  embedding: number[] | null;
  usage: AiUsage;
  calls: number;
}

/**
 * 작성: 2026-11-30 19:01 · 박건준
 * 클래스: ShelfTitle
 * 목적: 사용자 서재 문서의 제목·저자. 카카오 값 중 AI에 넣는 것은 이 둘뿐이다.
 * 근거: 결정(2026-11-30, 대표) — 카카오 값 중 제목·저자는 AI에 넣는다
 */
export interface ShelfTitle {
  title: string;
  author: string;
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-11-30 19:01 · 박건준
 * 클래스: BuildDeps
 * 목적: dossier를 만드는 데 쓰는 외부 기능. 테스트에서 가짜로 바꾼다.
 *       `shelf`는 등록 문서의 제목·저자(없으면 null)다.
 */
export interface BuildDeps {
  ai: AiClient;
  seoji: (isbn: string) => Promise<SeojiBook | null>;
  models: { dossier: string; embedding: string };
  shelf?: ShelfTitle | null;
}

/**
 * 작성: 2026-11-30 19:01 · 박건준
 * 함수: lowerConfidence
 * 목적: 검색 출처가 하나도 없으면 확신도를 한 단계 낮춘다(high → medium,
 *       medium → low). 모델 기억만으로 쓴 내용을 덜 믿게 한다.
 * 인자: confidence — AI가 정한 확신도
 * 반환: 낮춘 확신도
 * 근거: 기획 — 07단계 결정 "출처가 0개면 확신도를 낮춘다"
 */
export function lowerConfidence(confidence: DossierContent['confidence']): DossierContent['confidence'] {
  return confidence === 'high' ? 'medium' : 'low';
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-11-30 19:01 · 박건준
 * 함수: buildDossier
 * 목적: ISBN 하나로 dossier 내용을 만든다(Firestore에는 쓰지 않는다).
 *       1. 국립중앙도서관 서지정보(키가 없거나 실패하면 null)
 *       2. 검색 요약: Google Search grounding으로 책을 찾아 정리한다. 이
 *          호출에서 출처 주소를 받는다
 *       3. 구조화: 검색 요약만 자료로 JSON 스키마에 맞춰 쓴다
 *       4. 스키마 검증(`validateDossier`). 검색 출처가 0개면 확신도를 한 단계
 *          낮추고, low면 unknown으로 두고 내용을 비운다
 *       5. ready면 `요약 + 주제 + 분위기` 한 덩어리를 1536차원으로 임베딩
 *       AI 입력은 ISBN, 국립중앙도서관 값, 서재 문서의 제목·저자뿐이다.
 * 인자: isbn — ISBN-13
 *       deps — AI·서지정보·모델 이름·서재 제목과 저자
 * 반환: 만든 내용. AI 실패·검증 실패는 예외
 * 근거: 미확인 — 검색과 JSON 스키마를 한 번에 부르면 검색은 하지만 출처가
 *       돌아오지 않았다(2026-11-30 확인). 그래서 늘 두 번으로 나눈다
 */
export async function buildDossier(isbn: string, deps: BuildDeps): Promise<BuiltDossier> {
  const seoji = await deps.seoji(isbn);
  const shelf = deps.shelf ?? null;
  const usage: AiUsage = { promptTokens: 0, outputTokens: 0, totalTokens: 0 };
  const add = (result: AiResult) => {
    usage.promptTokens += result.usage.promptTokens;
    usage.outputTokens += result.usage.outputTokens;
    usage.totalTokens += result.usage.totalTokens;
  };
  const research = await deps.ai.searchText(deps.models.dossier, researchPrompt(isbn, seoji, shelf));
  add(research);
  const result = await deps.ai.json(deps.models.dossier, structurePrompt(isbn, seoji, shelf, research.text),
    DOSSIER_SCHEMA);
  add(result);
  let calls = 2;
  let parsed: unknown;
  try {
    parsed = JSON.parse(result.text);
  } catch {
    throw new Error('dossier 검증 실패: JSON 아님');
  }
  const searched = research.sources.length > 0;
  let content = validateDossier(parsed);
  if (!searched && content.confidence !== 'low') {
    content = validateDossier({ ...(parsed as object), confidence: lowerConfidence(content.confidence) });
  }
  const status = content.confidence === 'low' ? 'unknown' : 'ready';
  let embedding: number[] | null = null;
  if (status === 'ready') {
    const chunk = [content.summary, `주제: ${content.themes.join(', ')}`, `분위기: ${content.moods.join(', ')}`].join('\n');
    calls++;
    embedding = await deps.ai.embed(deps.models.embedding, chunk, EMBEDDING_DIMENSIONS);
  }
  return { status, content, seoji, sources: status === 'ready' ? research.sources.slice(0, 5) : [], searched,
    embedding, usage, calls };
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 함수: dossierDoc
 * 목적: dossier 문서 경로를 만든다.
 * 인자: isbn — ISBN-13
 * 반환: `bookDossiers/{isbn}`
 */
export const dossierDoc = (isbn: string): string => `bookDossiers/${isbn}`;

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 함수: spoilerDoc
 * 목적: 스포일러 문서 경로를 만든다. 앱은 규칙으로 읽지 못한다.
 * 인자: isbn — ISBN-13
 * 반환: `bookDossiers/{isbn}/private/spoilers`
 */
export const spoilerDoc = (isbn: string): string => `bookDossiers/${isbn}/private/spoilers`;

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 함수: claimDossier
 * 목적: 트랜잭션으로 이 ISBN의 dossier를 만들 차례인지 정하고, 맞으면
 *       `pending`으로 표시한다.
 *       - 문서 없음 → 만든다
 *       - ready·unknown → 만들지 않는다
 *       - pending → 10분이 지났을 때만 새로 시작
 *       - failed·deferred → 1시간이 지났을 때만 다시 만든다
 * 인자: isbn — ISBN-13
 *       now — 지금 시각(밀리초)
 * 반환: 만들 차례면 true
 */
export async function claimDossier(isbn: string, now: number): Promise<boolean> {
  const db = getFirestore();
  const ref = db.doc(dossierDoc(isbn));
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) {
      const status = snap.get('status') as DossierStatus | undefined;
      const updated = (snap.get('updatedAt') as Timestamp | undefined)?.toMillis() ?? 0;
      if (status === 'ready' || status === 'unknown') return false;
      if (status === 'pending' && now - updated < DOSSIER_PENDING_STALE_MS) return false;
      if ((status === 'failed' || status === 'deferred') && now - updated < DOSSIER_RETRY_AFTER_MS) return false;
    }
    tx.set(ref, { status: 'pending', isbn, version: DOSSIER_VERSION, updatedAt: Timestamp.fromMillis(now),
      ...(snap.exists ? {} : { createdAt: Timestamp.fromMillis(now) }) }, { merge: true });
    return true;
  });
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 함수: consumeUserQuota
 * 목적: 사용자별 하루(한국 시간) 새 dossier 생성 수를 하나 늘린다.
 *       `rateLimits/{uid}`의 `createDossierDaily`(`date`, `count`)에 센다.
 * 인자: uid — 책을 등록한 사용자
 *       now — 지금 시각(밀리초)
 * 반환: 한도 안이면 true. 넘으면 늘리지 않고 false
 */
export async function consumeUserQuota(uid: string, now: number): Promise<boolean> {
  const db = getFirestore();
  const ref = db.doc(rateLimitDoc(uid));
  const date = kstDateKey(now);
  return db.runTransaction(async (tx) => {
    const current = (await tx.get(ref)).get('createDossierDaily') as { date?: string; count?: number } | undefined;
    const count = current?.date === date ? current.count ?? 0 : 0;
    if (count >= DOSSIER_DAILY_PER_USER) return false;
    tx.set(ref, { createDossierDaily: { date, count: count + 1 } }, { merge: true });
    return true;
  });
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 클래스: CreateDeps
 * 목적: `createDossierFor`가 쓰는 외부 기능과 시계·설정.
 */
export interface CreateDeps extends BuildDeps {
  now: () => number;
  dailyLimit: number;
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-01 14:23 · 박건준
 * 함수: createDossierFor
 * 목적: 책 등록 하나에 대해 dossier를 만든다.
 *       순서: ISBN 확인 → 중복 방지 트랜잭션 → kill switch·사용자 한도 →
 *       서지정보 → AI → 검증 → 임베딩 → 저장
 *       - kill switch가 켜졌거나 사용자 하루 30권을 넘으면 deferred
 *       - 일일 사용량에 `createDossier`로 센다
 *       - AI·검증 실패는 failed(다시 시도하지 않는다)
 *       - 스포일러는 `private/spoilers` 하위 문서에만 쓴다
 * 인자: bookId — 책 id(`users/{uid}/books`의 `bookId` 필드)
 *       uid — 책을 등록한 사용자
 *       deps — 외부 기능과 시계·설정
 * 반환: 처리 결과(skipped·exists·deferred·ready·unknown·failed)
 */
export async function createDossierFor(bookId: unknown, uid: string, deps: CreateDeps): Promise<string> {
  if (!isIsbn13(bookId)) return 'skipped';
  const isbn = bookId;
  if (!await claimDossier(isbn, deps.now())) return 'exists';
  const db = getFirestore();
  const ref = db.doc(dossierDoc(isbn));
  const mark = (status: DossierStatus, extra: Record<string, unknown> = {}) =>
    ref.set({ status, updatedAt: Timestamp.fromMillis(deps.now()), ...extra }, { merge: true });
  if (await isKilled(deps.now())) {
    await mark('deferred', { deferredReason: 'killed' });
    return 'deferred';
  }
  if (!await consumeUserQuota(uid, deps.now())) {
    await mark('deferred', { deferredReason: 'user-daily-limit' });
    return 'deferred';
  }
  await recordUsage('createDossier', deps.dailyLimit, deps.now());
  let built: BuiltDossier;
  try {
    built = await buildDossier(isbn, deps);
  } catch (error) {
    const kind = error instanceof AiError ? error.kind : 'invalid';
    logger.warn('dossier 만들기 실패', { isbnPrefix: isbn.slice(0, 3), kind,
      reason: error instanceof Error ? error.message.slice(0, 120) : 'unknown' });
    await mark('failed', { failedReason: kind });
    return 'failed';
  }
  const { content, seoji } = built;
  const now = Timestamp.fromMillis(deps.now());
  const batch = db.batch();
  batch.set(ref, {
    status: built.status,
    isbn,
    title: seoji?.title || content.title,
    authors: seoji?.authors.length ? seoji.authors : content.authors,
    publisher: seoji?.publisher || content.publisher,
    source: seoji ? 'nl' : 'ai',
    totalPages: seoji?.totalPages ?? null,
    summary: content.summary,
    intro: content.intro,
    characters: content.characters,
    themes: content.themes,
    moods: content.moods,
    plotSegments: content.plotSegments,
    confidence: content.confidence,
    sources: built.sources,
    searched: built.searched,
    embedding: built.embedding ? FieldValue.vector(built.embedding) : null,
    model: deps.models.dossier,
    embeddingModel: built.embedding ? deps.models.embedding : null,
    version: DOSSIER_VERSION,
    updatedAt: now,
    deferredReason: FieldValue.delete(),
    failedReason: FieldValue.delete(),
  }, { merge: true });
  batch.set(db.doc(spoilerDoc(isbn)), { spoilers: content.spoilers, model: deps.models.dossier,
    version: DOSSIER_VERSION, updatedAt: now });
  await batch.commit();
  logger.info('dossier 완성', { isbnPrefix: isbn.slice(0, 3), status: built.status, confidence: content.confidence,
    segments: content.plotSegments.length, intro: !!content.intro, introDropped: content.introDropped,
    totalPages: seoji?.totalPages ?? null, searched: built.searched,
    calls: built.calls, ...built.usage });
  return built.status;
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-11-30 19:01 · 박건준
 * 함수: createDossier
 * 목적: `users/{uid}/books/{bookId}` 문서가 생기면 그 책의 dossier를 만든다.
 *       - 책 id는 문서의 `bookId` 필드(ISBN-13이 아니면 건너뛴다)
 *       - 등록 문서에서는 `bookId`·`title`·`author`만 읽는다. 표지·출판사 등
 *         다른 카카오 값은 읽지 않는다
 *       - 인스턴스 5, 재시도 없음, 시간 제한 300초
 * 근거: 기획 — 06단계 결정 "트리거: users/{uid}/books/{bookId} 생성"
 */
export const createDossier = onDocumentCreated({
  document: 'users/{uid}/books/{bookId}', region: REGION, maxInstances: DOSSIER_MAX_INSTANCES,
  retry: false, secrets: [NL_CERT_KEY], timeoutSeconds: 300, memory: '512MiB',
}, async (event) => {
  const bookId = event.data?.get('bookId');
  const text = (value: unknown) => (typeof value === 'string' ? value.trim().slice(0, 500) : '');
  const shelf = { title: text(event.data?.get('title')), author: text(event.data?.get('author')) };
  const key = NL_CERT_KEY.value();
  const result = await createDossierFor(bookId, event.params.uid, {
    ai: vertexClient(),
    shelf: shelf.title ? shelf : null,
    seoji: (isbn) => lookupSeoji(isbn, key),
    models: readAiModels(),
    now: () => Date.now(),
    dailyLimit: readSettings().dailyLimit,
  });
  logger.info('createDossier', { uid: event.params.uid.slice(0, 6), result });
});
