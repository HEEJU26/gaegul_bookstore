import { FieldValue, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { HttpsError } from 'firebase-functions/v2/https';
import { AiClient } from '../ai/gemini';
import { isIsbn13 } from '../books/dossier';
import { KakaoBook, KakaoSearchInput, KakaoSearchResult } from '../kakao/search';
import { RECOMMEND_CONFIG, RecommendConfig } from './config';
import { isExcludedEdition, isSpecialEdition, sameWork, specialEdition, splitAuthors, textKey, WorkRef,
  workTitleKey } from './edition';
import { KNN_REASON_SCHEMA, knnReasonPrompt, parseSuggestions, parseSummary, RECOMMEND_SCHEMA, RecommendContext,
  recommendPrompt, ruleSummary, SIGNUP_SCHEMA, Suggestion } from './prompts/recommend';
import { cleanTags } from './tags';

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 목적: 책 추천(`recommend` callable 본체). 서버만 추천을 만든다.
 *       - 같은 작가 탭: AI 없이 카카오 저자 검색
 *       - 비슷한 장르 탭·레시피: AI 5~8권 제안 → 카카오 병렬 검증(실존·표지·
 *         ISBN) → 거르기(책장·읽음·"이 책 말고"·이번 화면에서 본 책·판본) →
 *         3권 미만이면 한 번 더 → dossier 벡터 검색 보완(최대 2권)
 *       - 이력 `users/{uid}/recommendations/{requestId}`(책 키·제목·저자·이유·
 *         출처만. 카카오 응답은 저장하지 않는다). 같은 requestId로 다시 부르면
 *         AI 없이 이력의 ISBN으로 카카오 표시 값만 다시 찾는다
 *       - 최근 30일 안에 추천했던 책은 `seenBefore`
 *       - 책마다 주제 태그 0~3개(`tags`, 15c. `tags.ts`)
 *       로그에는 제목·칩·태그 원문 없이 개수·단계·시간·토큰만 남긴다.
 * 근거: 기획 — 최종기획서 5장 "추천"·"카카오 사용 원칙", 11단계 결정
 */

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 클래스: RecipeChips
 * 목적: 레시피 칩 값. recentBookIds는 서재 책 문서 id(최근 읽은 책 칩),
 *       나머지는 고른 칩 글자.
 */
export interface RecipeChips {
  recentBookIds: string[];
  kinds: string[];
  moods: string[];
  reasons: string[];
  length: string;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-08 23:10 · 박건준
 * 클래스: RecommendInput
 * 목적: 검사를 마친 추천 입력.
 *       - mode: taste(취향 저격)·recipe(레시피)·signup(가입 추천: 요즘 감정·관심
 *         분야로 성향 문장과 첫 책 4권)
 *       - baseBookId: 기준 책(서재 책 문서 id). 서재에 없는 책(검색으로 고른
 *         책)이면 base(제목·저자·ISBN)
 *       - tab: sameAuthor(같은 작가)·similar(비슷한 장르)
 *       - excludeKeys: 이번 화면에서 이미 본 책 키("다른 책 추천받기")
 */
export interface RecommendInput {
  mode: 'taste' | 'recipe' | 'signup';
  baseBookId?: string;
  base?: { title: string; author: string; isbn: string | null };
  tab?: 'sameAuthor' | 'similar';
  chips?: RecipeChips;
  signup?: { emotions: string[]; interests: string[] };
  excludeKeys: string[];
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-14 00:47 · 박건준
 * 클래스: RecommendedBook
 * 목적: 앱에 돌려주는 추천 책 하나. 표지·출판사·소개·주소는 카카오 값으로
 *       화면 표시에만 쓴다(저장하지 않고 AI에 넣지 않는다).
 *       - bookKey: ISBN-13(반응·"이 책 말고" 키)
 *       - source: ai(AI 제안)·knn(dossier 보완)·author(같은 작가 검색)
 *       - seenBefore: 최근 30일 안에 추천했던 책
 *       - edition·editionLabel: 특별판이면 'special'과 표시 이름(카카오
 *         제목으로 정한다)
 *       - tags: 그 책의 주제 태그 0~3개(# 없이, 15c)
 */
export interface RecommendedBook {
  bookKey: string;
  isbn: string;
  title: string;
  author: string;
  authors: string[];
  publisher: string;
  thumbnail: string;
  contents: string;
  url: string;
  reason: string;
  source: 'ai' | 'knn' | 'author';
  seenBefore: boolean;
  tags: string[];
  /** 특별판이면 'special'과 표시 이름(예: 리커버판). 13단계 */
  edition?: 'special';
  editionLabel?: string;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-01 19:44 · 박건준
 * 클래스: RecommendOutput
 * 목적: 추천 결과(이력 id = 요청 id, 기준 책 제목·저자, 책, 안내, 가입
 *       추천의 성향 문장).
 */
export interface RecommendOutput {
  id: string;
  mode: string;
  tab: string | null;
  base: { title: string; author: string } | null;
  books: RecommendedBook[];
  note: string | null;
  summary?: string;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 클래스: RecommendDeps
 * 목적: 추천에 쓰는 AI·카카오 검색·시계·조정값. 테스트에서 가짜로 바꾼다.
 */
export interface RecommendDeps {
  ai: AiClient;
  model: string;
  search: (input: KakaoSearchInput) => Promise<KakaoSearchResult>;
  now: () => number;
  config?: RecommendConfig;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 변수: PENDING_MS
 * 목적: 같은 요청이 만드는 중으로 남아 있을 때 기다리는 시간(넘으면 새로
 *       만든다).
 * 근거: 미확인 — 함수 시간 제한(120초)보다 넉넉하게 정한 값
 */
const PENDING_MS = 3 * 60 * 1000;

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: isbnOf
 * 목적: 카카오 `isbn`("ISBN10 ISBN13")에서 ISBN-13을 꺼낸다.
 * 인자: raw — 카카오 isbn 글
 * 반환: ISBN-13. 없으면 빈 글
 */
export const isbnOf = (raw: string): string => raw.split(/\s+/u).find((v) => isIsbn13(v)) ?? '';

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: withTimeout
 * 목적: 작업에 시간 제한을 둔다. 넘으면 실패로 본다.
 * 인자: work — 작업
 *       ms — 시간 제한(밀리초)
 */
async function withTimeout<T>(work: Promise<T>, ms: number): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  try {
    return await Promise.race([work, new Promise<T>((_, reject) => {
      timer = setTimeout(() => reject(new Error('timeout')), ms);
    })]);
  } finally {
    if (timer) clearTimeout(timer);
  }
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-14 00:47 · 박건준
 * 함수: toBook
 * 목적: 카카오 책을 추천 책 값으로 바꾼다.
 * 인자: doc — 카카오 책
 *       reason — 추천 이유
 *       source — 출처
 *       tags — 주제 태그(정리한 값)
 */
function toBook(doc: KakaoBook, reason: string, source: RecommendedBook['source'], tags: string[] = []): RecommendedBook {
  const isbn = isbnOf(doc.isbn);
  const special = specialEdition(doc.title);
  return { bookKey: isbn, isbn, title: doc.title.trim(), author: doc.authors.join(', '), authors: doc.authors,
    publisher: doc.publisher, thumbnail: doc.thumbnail, contents: doc.contents, url: doc.url, reason, source,
    seenBefore: false, tags, ...(special ? { edition: 'special' as const, editionLabel: special.label } : {}) };
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-09 19:35 · 박건준
 * 함수: verifySuggestion
 * 목적: AI가 제안한 책이 실제로 있는지 카카오 제목 검색으로 확인하고 판본을
 *       고른다. 제목 열쇠가 같거나(부제가 붙은 것 포함) 저자가 겹치고,
 *       ISBN-13이 있으며 특별판·묶음이 아닌 판본 중 표지가 있는 것을 먼저
 *       고른다(제목이 정확히 같은 판본, 짧은 제목 순). 보통 판본이 없으면
 *       특별판을 고른다(큰글자 → 기념 → 그 밖 특별판 → 리커버, 13단계).
 *       카카오에는 제목만 보낸다.
 * 인자: s — 제안
 *       deps — 카카오 검색·조정값
 * 반환: 고른 카카오 책. 못 찾거나 실패하면 null(버린다)
 */
export async function verifySuggestion(s: Suggestion, deps: RecommendDeps): Promise<KakaoBook | null> {
  const config = deps.config ?? RECOMMEND_CONFIG;
  try {
    // → 외부 API: 카카오 책 검색(제목)
    const result = await withTimeout(deps.search({ query: s.title.slice(0, 100), page: 1, target: 'title' }),
      config.kakaoTimeoutMs);
    const want = workTitleKey(s.title);
    const wantAuthors = splitAuthors(s.author).map(textKey).filter(Boolean);
    const matches = result.documents.filter((d) => {
      const key = workTitleKey(d.title);
      const titleOk = key === want || (key.startsWith(want) && want.length >= 2);
      const authors = d.authors.map(textKey).filter(Boolean);
      const authorOk = authors.some((a) => wantAuthors.some((w) => a === w || a.includes(w) || w.includes(a)));
      return titleOk && authorOk && !!isbnOf(d.isbn) && !isExcludedEdition(d.title);
    });
    // 제목이 정확히 같은 판본 → 표지가 있는 판본 → 짧은 제목 순으로 고른다
    const rank = (d: KakaoBook) => (workTitleKey(d.title) === want ? 0 : 2) + (d.thumbnail ? 0 : 1);
    const best = (list: KakaoBook[]) =>
      [...list].sort((a, b) => rank(a) - rank(b) || a.title.length - b.title.length)[0] ?? null;
    const ordinary = matches.filter((d) => !isSpecialEdition(d.title));
    if (ordinary.length) return best(ordinary);
    // 보통 판본이 없으면 특별판 종류 순서를 먼저 본다
    const specials = matches.flatMap((d) => {
      const special = specialEdition(d.title);
      return special ? [{ d, order: special.rank }] : [];
    });
    if (!specials.length) return null;
    const first = Math.min(...specials.map((x) => x.order));
    return best(specials.filter((x) => x.order === first).map((x) => x.d));
  } catch {
    return null;
  }
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 클래스: Exclusions
 * 목적: 거를 책 모음(책장 책·"이 책 말고"·이번 화면에서 본 책·기준 책)과
 *       AI에 넘길 제외 목록. authors는 비슷한 장르 탭에서 뺄 기준 책 작가
 *       (같은 작가 책은 같은 작가 탭이 맡는다).
 */
interface Exclusions {
  refs: WorkRef[];
  keys: Set<string>;
  forAi: { title: string; author: string }[];
  authors?: Set<string>;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-09 19:35 · 박건준
 * 함수: excluded
 * 목적: 책이 걸러야 할 책인지 본다(키, 같은 작품, 특별판·묶음, 비슷한
 *       장르 탭의 기준 책 작가). AI 제안을 검증해 고른 특별판(보통 판본이
 *       없던 책)은 특별판이라는 이유로는 빼지 않는다.
 * 인자: book — 후보
 *       ex — 거를 책 모음
 *       chosen — 이미 고른 책
 *       allowSpecial — 고를 수 있는 특별판을 받을지(AI 제안 검증 뒤만 true)
 */
function excluded(book: RecommendedBook, ex: Exclusions, chosen: RecommendedBook[], allowSpecial = false): boolean {
  const ref = { isbn: book.isbn, title: book.title, author: book.author };
  if (ex.authors?.size && splitAuthors(book.author).some((a) => ex.authors!.has(textKey(a)))) return true;
  const edition = allowSpecial && book.edition === 'special' ? isExcludedEdition(book.title) : isSpecialEdition(book.title);
  return ex.keys.has(book.bookKey) || edition || ex.refs.some((r) => sameWork(r, ref)) ||
    chosen.some((c) => sameWork({ isbn: c.isbn, title: c.title, author: c.author }, ref));
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-01 19:44 · 박건준
 * 함수: loadUserData
 * 목적: 추천에 쓰는 사용자 자료를 읽는다.
 *       - 서재 책(제목·저자·ISBN·상태)
 *       - "이 책 말고" 모음(`recommendationBlocks`)
 *       - 최근 30일 추천 이력(이미 추천한 책 키, 책 키 → 제목·저자)
 *       - 가입 취향(요즘 감정·관심 분야). 성별·연령대는 읽지 않는다
 * 인자: uid — 사용자 id
 *       now — 지금 시각(밀리초)
 *       config — 조정값
 */
async function loadUserData(uid: string, now: number, config: RecommendConfig) {
  const db = getFirestore();
  const since = Timestamp.fromMillis(now - config.seenDays * 24 * 3600 * 1000);
  const [books, blocks, history, user] = await Promise.all([
    db.collection(`users/${uid}/books`).get(),
    db.collection(`users/${uid}/recommendationBlocks`).get(),
    db.collection(`users/${uid}/recommendations`).where('createdAt', '>=', since).get(),
    db.doc(`users/${uid}`).get(),
  ]);
  const text = (v: unknown) => (typeof v === 'string' ? v.trim().slice(0, 300) : '');
  const shelf = books.docs.map((d) => ({ id: d.id, title: text(d.get('title')), author: text(d.get('author')),
    isbn: isIsbn13(d.get('bookId')) ? d.get('bookId') as string : null, completed: d.get('status') === 'completed' }))
    .filter((b) => b.title);
  const seen = new Map<string, { title: string; author: string }>();
  for (const h of history.docs) {
    for (const r of (h.get('results') as { bookKey?: unknown; title?: unknown; author?: unknown }[] | undefined) ?? []) {
      if (typeof r.bookKey === 'string' && r.bookKey) seen.set(r.bookKey, { title: text(r.title), author: text(r.author) });
    }
  }
  const list = (v: unknown) => (Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string').slice(0, 5) : []);
  return {
    shelf,
    blocks: blocks.docs.map((d) => ({ key: d.id, title: text(d.get('title')), author: text(d.get('author')) })),
    seen,
    // 가입 취향(12단계 taste.emotions·interests, 예전 문서는 topics·genres). 성별·연령대(profile)는 읽지 않는다
    taste: { emotions: list(user.get('taste.emotions') ?? user.get('topics')),
      interests: list(user.get('taste.interests') ?? user.get('genres')) },
  };
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-14 00:47 · 박건준
 * 함수: dossierInfo
 * 목적: 책 dossier에서 AI에 넣을 소개·주제·분위기와 임베딩, 태그에서 거를
 *       인물 이름(AI에는 넣지 않는다)을 읽는다(ready만).
 * 인자: isbn — ISBN-13. 없으면 null
 * 반환: 소개·주제·분위기·임베딩·인물 이름. 없으면 null
 */
async function dossierInfo(isbn: string | null):
    Promise<{ intro: string; themes: string[]; moods: string[]; embedding: number[] | null; names: string[] } | null> {
  if (!isbn) return null;
  const d = await getFirestore().doc(`bookDossiers/${isbn}`).get();
  if (!d.exists || d.get('status') !== 'ready') return null;
  const words = (v: unknown) => (Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string').slice(0, 6) : []);
  const vector = d.get('embedding') as { toArray?: () => number[] } | null | undefined;
  return { intro: typeof d.get('intro') === 'string' ? d.get('intro') as string : '', themes: words(d.get('themes')),
    moods: words(d.get('moods')), embedding: vector?.toArray?.() ?? null, names: characterNames(d.get('characters')) };
}

/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 함수: characterNames
 * 목적: dossier `characters`에서 인물 이름만 꺼낸다(태그 거르기용).
 * 인자: raw — characters 값
 */
const characterNames = (raw: unknown): string[] => (Array.isArray(raw) ? raw : [])
  .map((c) => (typeof c === 'object' && c !== null ? (c as { name?: unknown }).name : null))
  .filter((n): n is string => typeof n === 'string' && !!n.trim());

/**
 * 작성: 2026-12-14 00:47 · 박건준
 * 함수: attachTags
 * 목적: 고른 책에 주제 태그를 단다(15c). 책 dossier(ready)를 한 번에 읽어
 *       AI 제안 책은 AI 태그를, dossier 보완·같은 작가 책은 dossier `themes`
 *       앞쪽을 `cleanTags`로 정리한다. 기준 책과 그 책 dossier의 인물 이름이
 *       든 태그는 버린다(다 읽기 전 책에도 보이므로). dossier를 못 읽으면
 *       인물 거르기 없이 AI 태그만 정리하고 나머지는 빈 목록으로 둔다.
 * 인자: books — 고른 책
 *       baseNames — 기준 책 dossier 인물 이름
 * 반환: 태그를 단 책
 */
async function attachTags(books: RecommendedBook[], baseNames: string[]): Promise<RecommendedBook[]> {
  const info = new Map<string, { themes: unknown; names: string[] }>();
  try {
    const isbns = [...new Set(books.map((b) => b.isbn).filter((v) => isIsbn13(v)))];
    if (isbns.length) {
      const db = getFirestore();
      // → 외부 API: Firestore(추천 책 dossier, 읽기만)
      const snaps = await db.getAll(...isbns.map((isbn) => db.doc(`bookDossiers/${isbn}`)));
      for (const d of snaps) {
        if (d.exists && d.get('status') === 'ready') {
          info.set(d.id, { themes: d.get('themes'), names: characterNames(d.get('characters')) });
        }
      }
    }
  } catch (error) {
    logger.warn('추천 태그 dossier 읽기 실패', { error: error instanceof Error ? error.name : 'unknown' });
  }
  return books.map((b) => {
    const dossier = info.get(b.isbn);
    const names = [...baseNames, ...(dossier?.names ?? [])];
    return { ...b, tags: cleanTags(b.source === 'ai' ? b.tags : dossier?.themes ?? [], names) };
  });
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: claimRequest
 * 목적: 이력 문서를 요청 id로 잡는다(트랜잭션). 이미 끝난 요청이면 그
 *       이력을, 다른 요청이 만드는 중이면 `aborted`를 돌려준다.
 * 인자: uid — 사용자 id
 *       id — 요청 id(이력 id)
 *       mode — 추천 방식
 *       now — 지금 시각(밀리초)
 * 반환: 끝난 이력의 결과. 새로 만들면 null
 */
async function claimRequest(uid: string, id: string, mode: string, now: number):
    Promise<FirebaseFirestore.DocumentData | null> {
  const db = getFirestore();
  const ref = db.doc(`users/${uid}/recommendations/${id}`);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists && snap.get('status') === 'done') return snap.data() ?? null;
    const started = (snap.get('startedAt') as Timestamp | undefined)?.toMillis() ?? 0;
    if (snap.exists && now - started < PENDING_MS) throw new HttpsError('aborted', '추천을 고르고 있어. 잠시만 기다려 줘.');
    tx.set(ref, { mode, status: 'pending', startedAt: Timestamp.fromMillis(now), createdAt: Timestamp.fromMillis(now) });
    return null;
  });
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-14 00:47 · 박건준
 * 함수: rehydrate
 * 목적: 끝난 이력으로 결과를 다시 만든다(같은 requestId). AI는 부르지 않고
 *       ISBN으로 카카오 표시 값만 다시 찾는다. 못 찾으면 표시 값 없이 둔다.
 *       태그는 이력에 저장한 값을 쓴다.
 * 인자: id — 이력 id
 *       data — 이력 문서
 *       deps — 카카오 검색
 */
async function rehydrate(id: string, data: FirebaseFirestore.DocumentData, deps: RecommendDeps): Promise<RecommendOutput> {
  const rows = (data.results as { bookKey: string; title: string; author: string; reason: string; source: RecommendedBook['source'];
    seenBefore?: boolean; tags?: unknown }[] | undefined) ?? [];
  const books = await Promise.all(rows.map(async (r) => {
    let doc: KakaoBook | undefined;
    try {
      // → 외부 API: 카카오 책 검색(ISBN, 표시용)
      doc = (await withTimeout(deps.search({ query: r.bookKey, page: 1, target: 'isbn' }),
        (deps.config ?? RECOMMEND_CONFIG).kakaoTimeoutMs)).documents[0];
    } catch {
      doc = undefined;
    }
    return { ...(doc ? toBook(doc, r.reason, r.source) : { bookKey: r.bookKey, isbn: r.bookKey, title: r.title, author: r.author,
      authors: splitAuthors(r.author), publisher: '', thumbnail: '', contents: '', url: '', reason: r.reason, source: r.source,
      seenBefore: false, tags: [] }), bookKey: r.bookKey, title: r.title, author: r.author, seenBefore: !!r.seenBefore,
      tags: cleanTags(r.tags) }; // 15c 전 이력은 태그가 없어 빈 목록
  }));
  return { id, mode: data.mode, tab: data.input?.tab ?? null, base: data.base ?? null, books, note: data.note ?? null,
    ...(typeof data.summary === 'string' ? { summary: data.summary } : {}) };
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: sameAuthorBooks
 * 목적: 같은 작가 탭. AI 없이 카카오 저자 검색(인물)으로 기준 책 대표
 *       저자의 다른 책을 찾는다. 저자가 정확히 같은 책만(번역자 빼기),
 *       판본·거를 책을 뺀다. 최대 authorMax권, 3쪽까지.
 * 인자: base — 기준 책
 *       ex — 거를 책
 *       deps — 카카오 검색·조정값
 */
async function sameAuthorBooks(base: { title: string; author: string }, ex: Exclusions,
    deps: RecommendDeps): Promise<RecommendedBook[]> {
  const config = deps.config ?? RECOMMEND_CONFIG;
  const author = splitAuthors(base.author)[0];
  if (!author) return [];
  const chosen: RecommendedBook[] = [];
  for (let page = 1; page <= config.authorPages && chosen.length < config.authorMax; page++) {
    let result: KakaoSearchResult;
    try {
      // → 외부 API: 카카오 책 검색(인물)
      result = await withTimeout(deps.search({ query: author.slice(0, 100), page, target: 'person' }), config.kakaoTimeoutMs);
    } catch {
      break;
    }
    for (const doc of result.documents) {
      if (!doc.authors.some((a) => textKey(a) === textKey(author)) || !isbnOf(doc.isbn)) continue;
      const book = toBook(doc, `「${base.title}」와 같은 작가 ${author}의 다른 책이야.`, 'author');
      if (excluded(book, ex, chosen)) continue;
      chosen.push(book);
      if (chosen.length >= config.authorMax) break;
    }
    if (result.meta.is_end) break;
  }
  return chosen;
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-14 00:47 · 박건준
 * 함수: knnBooks
 * 목적: dossier 벡터 검색 보완. 기준 dossier 임베딩으로 `bookDossiers`를
 *       COSINE 검색해, ready·확신도 high·medium이고 유사도 임계값 이상이며
 *       거르기를 통과한 책을 최대 knnMax권 고른다. 카카오 ISBN 검색으로
 *       표시 값을 얻고, 이유는 AI가 그 dossier의 소개·주제·분위기로 쓴다.
 * 인자: baseIsbn — 기준 책 ISBN(검색 결과에서 뺀다)
 *       embedding — 기준 dossier 임베딩
 *       context — 추천 자료(이유 프롬프트용)
 *       ex — 거를 책
 *       chosen — 이미 고른 책
 *       deps — AI·카카오·조정값
 * 반환: 보완 책과 토큰 수
 */
async function knnBooks(baseIsbn: string | null, embedding: number[], context: RecommendContext, ex: Exclusions,
    chosen: RecommendedBook[], deps: RecommendDeps): Promise<{ books: RecommendedBook[]; tokens: number }> {
  const config = deps.config ?? RECOMMEND_CONFIG;
  // → 외부 API: Firestore 벡터 검색(06 인덱스, 거르기는 코드에서)
  const snap = await getFirestore().collection('bookDossiers').findNearest({ vectorField: 'embedding',
    queryVector: embedding, limit: config.knnFetch, distanceMeasure: 'COSINE', distanceResultField: 'distance' }).get();
  const picks: { isbn: string; title: string; author: string; intro: string; themes: string[]; moods: string[] }[] = [];
  for (const d of snap.docs) {
    const similarity = 1 - Number(d.get('distance') ?? 1);
    const confidence = d.get('confidence');
    if (d.id === baseIsbn || d.get('status') !== 'ready' || (confidence !== 'high' && confidence !== 'medium') ||
        similarity < config.knnMinSimilarity) continue;
    const title = typeof d.get('title') === 'string' ? d.get('title') as string : '';
    const authors = Array.isArray(d.get('authors')) ? (d.get('authors') as unknown[]).filter((a): a is string => typeof a === 'string') : [];
    const probe: RecommendedBook = { bookKey: d.id, isbn: d.id, title, author: authors.join(', '), authors, publisher: '',
      thumbnail: '', contents: '', url: '', reason: '', source: 'knn', seenBefore: false, tags: [] };
    if (!title || excluded(probe, ex, chosen)) continue;
    picks.push({ isbn: d.id, title, author: authors.join(', '), intro: typeof d.get('intro') === 'string' ? d.get('intro') as string : '',
      themes: Array.isArray(d.get('themes')) ? d.get('themes') as string[] : [],
      moods: Array.isArray(d.get('moods')) ? d.get('moods') as string[] : [] });
    if (picks.length >= config.knnMax) break;
  }
  if (!picks.length) return { books: [], tokens: 0 };
  const docs = await Promise.all(picks.map(async (p) => {
    try {
      // → 외부 API: 카카오 책 검색(ISBN, 표시용)
      return (await withTimeout(deps.search({ query: p.isbn, page: 1, target: 'isbn' }), config.kakaoTimeoutMs)).documents[0] ?? null;
    } catch {
      return null;
    }
  }));
  const result = await deps.ai.json(deps.model, knnReasonPrompt(context, picks.map((p) => ({ id: p.isbn, title: p.title,
    author: p.author, intro: p.intro, themes: p.themes, moods: p.moods }))), KNN_REASON_SCHEMA);
  let reasons: Record<string, string> = {};
  try {
    const rows = (JSON.parse(result.text) as { reasons?: { id?: unknown; reason?: unknown }[] }).reasons ?? [];
    reasons = Object.fromEntries(rows.filter((r) => typeof r.id === 'string' && typeof r.reason === 'string' && r.reason.trim()
      && [...r.reason.trim()].length <= 200).map((r) => [r.id as string, (r.reason as string).trim()]));
  } catch {
    reasons = {};
  }
  const books = picks.flatMap((p, i) => {
    const doc = docs[i];
    const reason = reasons[p.isbn];
    return doc && reason ? [{ ...toBook(doc, reason, 'knn'), bookKey: p.isbn, isbn: p.isbn }] : [];
  });
  return { books, tokens: result.usage.totalTokens };
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-14 00:47 · 박건준
 * 함수: recommend
 * 목적: 추천을 만든다.
 *       1. 이력 문서를 요청 id로 잡는다(끝난 요청이면 다시 찾아 돌려준다)
 *       2. 사용자 자료(서재·"이 책 말고"·최근 이력·취향)와 기준 책(서재 문서 →
 *          dossier 소개·주제·분위기)을 읽고 거를 책을 모은다
 *       3. 같은 작가 탭: 카카오 저자 검색만. 가입 추천: 고른 감정·관심 분야로
 *          성향 문장과 `signupBooks`권(4권, 모자라면 한 번 더. dossier 보완
 *          없음, 성향 문장이 틀리면 규칙 문장)
 *          그 밖: AI 제안 → 카카오 병렬 검증 → 거르기 → 3권 미만이면 앞 결과를
 *          제외에 더해 한 번 더 → dossier 보완(최대 2권)
 *       4. 최근 30일 안에 추천했던 책은 `seenBefore`, 주제 태그를 단다
 *          (`attachTags`)
 *       5. 이력에 책 키·제목·저자·이유·출처·태그를 쓴다
 * 인자: uid — 사용자 id
 *       id — 요청 id(이력 id)
 *       input — 추천 입력
 *       deps — AI·카카오·시계·조정값
 * 반환: 추천 결과
 */
export async function recommend(uid: string, id: string, input: RecommendInput, deps: RecommendDeps): Promise<RecommendOutput> {
  const config = deps.config ?? RECOMMEND_CONFIG;
  const signup = input.mode === 'signup';
  const started = deps.now();
  const db = getFirestore();
  const done = await claimRequest(uid, id, input.mode, started);
  if (done) return rehydrate(id, done, deps);
  const ref = db.doc(`users/${uid}/recommendations/${id}`);
  try {
    const user = await loadUserData(uid, started, config);
    // 기준 책(취향 저격) 또는 최근 읽은 책 칩(레시피)
    const shelfBook = input.baseBookId ? user.shelf.find((b) => b.id === input.baseBookId) : undefined;
    if (input.mode === 'taste' && input.baseBookId && !shelfBook) {
      throw new HttpsError('failed-precondition', '책장에서 기준 책을 찾지 못했어.');
    }
    const base = input.mode === 'taste' ? (shelfBook ?? (input.base ? { ...input.base, id: '' } : null)) : null;
    if (input.mode === 'taste' && !base) throw new HttpsError('invalid-argument', '기준 책을 골라 줘.');
    const recent = input.mode === 'recipe'
      ? (input.chips?.recentBookIds ?? []).map((bid) => user.shelf.find((b) => b.id === bid)).filter((b): b is NonNullable<typeof b> => !!b)
      : [];
    const ex: Exclusions = {
      refs: [...user.shelf, ...user.blocks, ...(base ? [base] : []),
        ...input.excludeKeys.map((k) => user.seen.get(k)).filter((r): r is { title: string; author: string } => !!r)],
      keys: new Set([...user.blocks.map((b) => b.key), ...input.excludeKeys,
        ...user.shelf.map((b) => b.isbn).filter((v): v is string => !!v), ...(base?.isbn ? [base.isbn] : [])]),
      forAi: [],
    };
    ex.forAi = ex.refs.filter((r) => r.title).slice(0, 40).map((r) => ({ title: r.title, author: r.author }));
    if (input.mode === 'taste' && input.tab === 'similar' && base) {
      ex.authors = new Set(splitAuthors(base.author).map(textKey).filter(Boolean));
    }
    let books: RecommendedBook[] = [];
    let tokens = 0, aiCalls = 0, suggested = 0, verified = 0;
    let note: string | null = null;
    let summary = '';
    let baseNames: string[] = []; // 기준 책 인물 이름(태그 거르기)
    if (input.mode === 'taste' && input.tab === 'sameAuthor') {
      baseNames = (await dossierInfo(base?.isbn ?? null))?.names ?? [];
      books = await sameAuthorBooks(base!, ex, deps);
      if (!books.length) note = '같은 작가의 다른 책을 찾지 못했어. 비슷한 장르로 찾아볼까?';
    } else {
      const baseDossier = await dossierInfo(base?.isbn ?? recent[0]?.isbn ?? null);
      baseNames = baseDossier?.names ?? [];
      const context: RecommendContext = {
        mode: input.mode,
        ...(base ? { base: { title: base.title, author: base.author, ...(baseDossier ? { intro: baseDossier.intro || undefined,
          themes: baseDossier.themes, moods: baseDossier.moods } : {}) } } : {}),
        ...(input.mode === 'recipe' ? { recent: recent.map((b) => ({ title: b.title, author: b.author })),
          chips: { kinds: input.chips?.kinds ?? [], moods: input.chips?.moods ?? [], reasons: input.chips?.reasons ?? [],
            length: input.chips?.length ?? '보통' } } : {}),
        // 가입 추천은 이번에 고른 감정·관심 분야를 쓴다(아직 저장 전일 수 있다)
        taste: signup ? { emotions: input.signup?.emotions ?? [], interests: input.signup?.interests ?? [] } : user.taste,
        exclude: ex.forAi,
      };
      // 가입 추천도 넉넉히 받아(검증에서 떨어지는 책이 있다) 앞 `signupBooks`권만 쓴다
      const count = { min: config.aiMin, max: config.aiMax };
      for (let round = 0; round < 2 && books.length < (signup ? config.signupBooks : config.minResults); round++) {
        const result = await deps.ai.json(deps.model, recommendPrompt(context, count), signup ? SIGNUP_SCHEMA : RECOMMEND_SCHEMA);
        aiCalls++;
        tokens += result.usage.totalTokens;
        if (signup && !summary) summary = parseSummary(result.text);
        const suggestions = parseSuggestions(result.text, config.aiMax);
        suggested += suggestions.length;
        const docs = await Promise.all(suggestions.map((s) => verifySuggestion(s, deps)));
        suggestions.forEach((s, i) => {
          const doc = docs[i];
          if (!doc) return;
          verified++;
          const book = toBook(doc, s.reason, 'ai', s.tags);
          if (!excluded(book, ex, books, true)) books.push(book);
        });
        // 다음 차례에는 이번에 나온 책을 모두 제외에 넣는다(지어낸 책 포함)
        context.exclude = [...context.exclude, ...suggestions.map((s) => ({ title: s.title, author: s.author }))].slice(-60);
      }
      if (!signup && baseDossier?.embedding?.length) {
        try {
          const knn = await knnBooks(base?.isbn ?? recent[0]?.isbn ?? null, baseDossier.embedding, context, ex, books, deps);
          books.push(...knn.books);
          tokens += knn.tokens;
        } catch (error) {
          logger.warn('dossier 보완 실패', { error: error instanceof Error ? error.name : 'unknown' });
        }
      }
      if (!books.length) note = '지금은 딱 맞는 책을 찾지 못했어. 다른 책 추천받기를 눌러 볼래?';
      if (signup && !summary) summary = ruleSummary(input.signup?.emotions ?? [], input.signup?.interests ?? []);
    }
    books = books.slice(0, signup ? config.signupBooks : config.maxResults).map((b) => ({ ...b, seenBefore: user.seen.has(b.bookKey) }));
    books = await attachTags(books, baseNames);
    const stamp = Timestamp.fromMillis(deps.now());
    await ref.set({ mode: input.mode, status: 'done', startedAt: FieldValue.delete(),
      input: { ...(input.baseBookId ? { baseBookId: input.baseBookId } : {}), ...(input.tab ? { tab: input.tab } : {}),
        ...(input.mode === 'recipe' && input.chips ? { chips: input.chips } : {}),
        ...(signup && input.signup ? { signup: input.signup } : {}) },
      base: base ? { title: base.title, author: base.author } : null,
      results: books.map((b) => ({ bookKey: b.bookKey, title: b.title, author: b.author, reason: b.reason, source: b.source,
        seenBefore: b.seenBefore, tags: b.tags })),
      reactions: {}, note, ...(signup ? { summary } : {}), updatedAt: stamp }, { merge: true });
    logger.info('recommend', { uid: uid.slice(0, 6), mode: input.mode, tab: input.tab ?? null, aiCalls, suggested, verified,
      results: books.length, knn: books.filter((b) => b.source === 'knn').length,
      tags: books.reduce((n, b) => n + b.tags.length, 0), tokens, ms: deps.now() - started });
    return { id, mode: input.mode, tab: input.tab ?? null, base: base ? { title: base.title, author: base.author } : null,
      books, note, ...(signup ? { summary } : {}) };
  } catch (error) {
    await ref.delete().catch(() => undefined); // 실패하면 같은 요청 id로 다시 시도할 수 있게
    throw error;
  }
}
