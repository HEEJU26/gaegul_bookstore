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
import { KAKAO_REST_API_KEY, searchKakao } from '../kakao/search';
import { lookupSeoji, NL_CERT_KEY, SeojiBook } from './nl_seoji';
import { contentPrompt, DOSSIER_SCHEMA, RECOGNITION_SCHEMA, recognitionPrompt, researchPrompt } from './prompts/dossier';

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-02 08:20 · 박건준
 * 변수: DOSSIER_VERSION
 * 목적: dossier 문서 모양·프롬프트 버전. 바꾸면 올린다.
 *       - 1: 첫 버전(06)
 *       - 2: 구간 결말 금지, 검색 강제(두 번 호출), 출처 0개면 확신도 하향,
 *         서재 제목·저자 입력(07)
 *       - 3: 스포일러 없는 소개 `intro`(10). 예전 판은 일부러 다시 만들지
 *         않는다(대화는 intro 없이 인물·주제·분위기만 쓴다)
 *       - 4: 모델 지식으로 직접 만들기, 알아보기 검사(known·partial·unknown),
 *         작가·시대 배경·개념·해석·읽기 안내 필드, 모르는 책은 limited(12d).
 *         예전 판은 다시 만든다(대화 시작·등록 때, 관리 스크립트)
 */
export const DOSSIER_VERSION = 4;

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-02 08:20 · 박건준
 * 변수: LIMITS
 * 목적: AI 출력 글자 수·개수 상한. 넘으면 검증에 실패한다.
 * 근거: 미확인 — 화면과 대화 자료에 쓰기 알맞은 길이로 정한 값
 */
const LIMITS = {
  title: 300, author: 100, authors: 10, publisher: 200, summary: 1500, intro: 400,
  characters: 12, name: 60, role: 60, description: 200,
  words: 8, word: 20, segmentsMin: 5, segmentsMax: 10, segmentTitle: 80, segmentSummary: 600,
  spoilers: 10, spoiler: 600,
  context: 1200, concepts: 8, term: 40, explanation: 400, interpretations: 5, interpretation: 400,
  guide: 5, guideItem: 200,
};

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-02 08:20 · 박건준
 * 클래스: DossierContent
 * 목적: 검증을 마친 AI 출력.
 *       - intro: 스포일러 없는 소개. 결말과 많이 겹쳐 버렸으면 빈 글
 *       - introDropped: intro를 버렸으면 true(로그용)
 *       - authorContext·historicalContext·keyConcepts·interpretations·
 *         readingGuide: v4 대화용 배경(스포일러 없음)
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
  authorContext: string;
  historicalContext: string;
  keyConcepts: { term: string; explanation: string }[];
  interpretations: string[];
  readingGuide: string[];
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 클래스: DossierStatus
 * 목적: dossier 상태. pending(만드는 중), ready(완성. 알아보기 partial이면
 *       확신도 low), limited(v4: 모델이 모르는 책. 제목·지은이·출판 정보만),
 *       unknown(v3까지의 책을 모름), failed(실패), deferred(kill switch·한도로
 *       미룸).
 */
export type DossierStatus = 'pending' | 'ready' | 'limited' | 'unknown' | 'failed' | 'deferred';

/**
 * 작성: 2026-12-02 08:18 · 박건준
 * 클래스: Recognition
 * 목적: 알아보기 검사 결과(모델 답을 서버가 확인한 값).
 *       - level: known(전체 자료), partial(작가·시대만), unknown(거름)
 *       - reasons: 서버가 낮춘 이유(author·year·translation·no-author)
 *       - mainCharacters: 모델이 댄 주요 인물(자료의 인물 이름과 맞춰 본다)
 */
export interface Recognition {
  level: 'known' | 'partial' | 'unknown';
  modelLevel: 'known' | 'partial' | 'unknown';
  reasons: string[];
  author: string;
  originalLanguage: string;
  firstPublishedYear: number;
  mainCharacters: string[];
}

/**
 * 작성: 2026-12-02 08:18 · 박건준
 * 클래스: EditionFacts
 * 목적: 카카오로 확인한 판 정보(서버 확인용. AI에 넣지 않는다).
 *       지은이, 이 판이 나온 해, 번역서인지(옮긴이가 있는지).
 */
export interface EditionFacts {
  authors: string[];
  year: number | null;
  translated: boolean | null;
}

/**
 * 작성: 2026-12-02 08:18 · 박건준
 * 함수: sameAuthor
 * 목적: 모델이 댄 지은이가 책의 지은이와 같은 사람으로 보이는지 본다
 *       (공백·문장부호를 빼고, 한쪽이 다른 쪽을 품거나 두 글자 조각을
 *       하나라도 같이 가지면 같다고 본다. 표기 차이 "도스토옙스키/도스토예프스키"를
 *       허용한다).
 * 인자: name — 모델이 댄 지은이
 *       authors — 책의 지은이(서지정보·서재 값)
 */
export function sameAuthor(name: string, authors: string[]): boolean {
  const bare = (t: string) => t.toLowerCase().replace(/[\s.,·()\-'"]/gu, '');
  const a = bare(name);
  if (!a) return false;
  return authors.map(bare).filter(Boolean).some((b) => {
    if (a.includes(b) || b.includes(a)) return true;
    for (let i = 0; i + 2 <= a.length; i++) if (b.includes(a.slice(i, i + 2))) return true;
    return false;
  });
}

/**
 * 작성: 2026-12-02 08:18 · 박건준
 * 함수: checkRecognition
 * 목적: 알아보기 검사 모델 답을 서버가 확인한다.
 *       - 모델이 unknown이면 unknown
 *       - 지은이를 다른 사람으로 알면 unknown, 지은이를 못 대면 known → partial
 *       - 처음 나온 해가 이 판이 나온 해보다 2년 넘게 늦으면 partial
 *       - 옮긴이가 있는 번역서인데 원래 언어를 한국어로 알면 partial
 * 인자: raw — 모델 답(JSON 글)
 *       authors — 책의 지은이(서지정보·서재 값)
 *       facts — 카카오 판 정보. 없으면 null
 * 반환: 확인한 결과. 답을 읽지 못하면 unknown
 * 근거: 기획 — 12d 결정 "서버 확인: 원제·연도가 카카오 값과 크게 어긋나면
 *       partial, 지은이를 다른 사람으로 알면 unknown"
 */
export function checkRecognition(raw: string, authors: string[], facts: EditionFacts | null): Recognition {
  let o: Record<string, unknown> = {};
  try { o = JSON.parse(raw) as Record<string, unknown>; } catch { o = {}; }
  const text = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
  const modelLevel = o.status === 'known' || o.status === 'partial' ? o.status : 'unknown';
  const rec: Recognition = { level: modelLevel, modelLevel, reasons: [], author: text(o.author),
    originalLanguage: text(o.originalLanguage),
    firstPublishedYear: Number.isInteger(o.firstPublishedYear) ? o.firstPublishedYear as number : 0,
    mainCharacters: Array.isArray(o.mainCharacters) ? o.mainCharacters.map(text).filter(Boolean).slice(0, 5) : [] };
  const lower = (to: 'partial' | 'unknown', reason: string) => {
    if (rec.level === 'unknown' || (rec.level === 'partial' && to === 'partial')) return;
    rec.level = to;
    rec.reasons.push(reason);
  };
  if (rec.level === 'unknown') return rec;
  const known = [...authors, ...(facts?.authors ?? [])].filter(Boolean);
  if (!rec.author) lower('partial', 'no-author');
  else if (known.length && !sameAuthor(rec.author, known)) lower('unknown', 'author');
  if (facts?.year && rec.firstPublishedYear > facts.year + 1) lower('partial', 'year');
  if (facts?.translated === true && /한국어|korean/iu.test(rec.originalLanguage)) lower('partial', 'translation');
  return rec;
}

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
 * 작성: 2026-12-02 08:18 · 박건준
 * 함수: quotedPassage
 * 목적: 글에 따옴표로 묶은 긴 인용(15글자 이상)이 있는지 본다. 책 제목처럼
 *       짧은 『』는 허용한다.
 * 인자: text — 볼 글
 * 반환: 인용이 있으면 true
 */
export function quotedPassage(text: string): boolean {
  return /[“"「『]([^”"」』]{15,})[”"」』]/u.test(text);
}

/**
 * 작성: 2026-12-02 08:18 · 박건준
 * 클래스: ValidateOptions
 * 목적: 자료 검사 조건(v4).
 *       - level: full(전체)·partial(작가·시대만)
 *       - mainCharacters: 알아보기 검사의 주요 인물(full이면 자료에 나와야 한다)
 *       - maxYear: 이 판이 나온 해. 글에 이보다 2년 넘게 늦은 해가 있으면 실패
 */
export interface ValidateOptions {
  level?: 'full' | 'partial';
  mainCharacters?: string[];
  maxYear?: number | null;
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-02 08:20 · 박건준
 * 함수: validateDossier
 * 목적: AI 출력을 검사한다.
 *       - 필수 필드와 타입, 확신도 값
 *       - 글자 수·개수 상한(`LIMITS`)
 *       - 확신도가 high·medium이면 줄거리 구간 5~10개, `order`가 1부터
 *         차례로, `approxStartPercent`가 0~100이고 줄지 않으며 첫 구간 0
 *       - 확신도가 low면 내용 검사는 하지 않는다(뒤에서 비운다)
 *       - intro는 없어도 된다. 결말 쪽 글(스포일러·마지막 구간 요약)과 많이
 *         겹치면 빈 글로 바꾼다(`introOverlapsEnding`)
 *       - v4: 배경 필드(작가·시대·개념·해석·읽기 안내) 상한, 따옴표로 묶은 긴
 *         인용 금지, 이 판보다 2년 넘게 늦은 해 금지, full이면 알아보기 검사의
 *         주요 인물이 자료 인물·요약·스포일러에 한 명 이상 나와야 한다.
 *         partial(확신도 low)은 배경만 남기고 줄거리 쪽은 비운다
 * 인자: raw — AI가 돌려준 JSON 값
 *       options — 검사 조건(`ValidateOptions`)
 * 반환: 검증된 내용. 실패하면 이유를 담은 `Error`
 */
export function validateDossier(raw: unknown, options: ValidateOptions = {}): DossierContent {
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
  const confidence = options.level === 'partial' ? 'low' : o.confidence;
  if (confidence !== 'high' && confidence !== 'medium' && confidence !== 'low') fail('confidence 값');
  const optional = (key: string, max: number) => (o[key] === undefined ? '' : str(key, max));
  const optionalList = (key: string, maxItems: number, maxLen: number) => (o[key] === undefined ? []
    : list(key, maxItems, maxLen));
  const concepts = o.keyConcepts === undefined ? [] : Array.isArray(o.keyConcepts) ? o.keyConcepts : fail('keyConcepts 목록 아님');
  if ((concepts as unknown[]).length > LIMITS.concepts) fail('keyConcepts 개수');
  const base = {
    confidence: confidence as DossierContent['confidence'],
    title: str('title', LIMITS.title),
    authors: list('authors', LIMITS.authors, LIMITS.author),
    publisher: str('publisher', LIMITS.publisher),
    authorContext: optional('authorContext', LIMITS.context),
    historicalContext: optional('historicalContext', LIMITS.context),
    keyConcepts: (concepts as unknown[]).map((c) => {
      const k = (typeof c === 'object' && c !== null ? c : {}) as Record<string, unknown>;
      return { term: str('keyConcepts.term', LIMITS.term, k.term), explanation: str('keyConcepts.explanation', LIMITS.explanation, k.explanation) };
    }).filter((k) => k.term && k.explanation),
    readingGuide: optionalList('readingGuide', LIMITS.guide, LIMITS.guideItem),
  };
  // 따옴표 인용·늦은 해 검사(모든 글)
  const check = (texts: string[]) => {
    for (const t of texts) {
      if (quotedPassage(t)) fail('따옴표 인용');
      if (options.maxYear) {
        for (const m of t.matchAll(/(1[5-9]\d{2}|20\d{2})년/gu)) {
          if (Number(m[1]) > options.maxYear + 1) fail(`늦은 해 ${m[1]}`);
        }
      }
    }
  };
  if (base.confidence === 'low') {
    check([base.authorContext, base.historicalContext, ...base.keyConcepts.map((k) => k.explanation), ...base.readingGuide]);
    return { ...base, themes: optionalList('themes', LIMITS.words, LIMITS.word), moods: optionalList('moods', LIMITS.words, LIMITS.word),
      summary: '', intro: '', introDropped: false, characters: [], plotSegments: [], spoilers: [], interpretations: [] };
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
  const interpretations = optionalList('interpretations', LIMITS.interpretations, LIMITS.interpretation);
  const people = (characters as unknown[]).map((c) => {
    const ch = (typeof c === 'object' && c !== null ? c : {}) as Record<string, unknown>;
    return typeof ch.name === 'string' ? ch.name : '';
  });
  check([summary, rawIntro, base.authorContext, base.historicalContext, ...spoilers, ...interpretations, ...base.readingGuide,
    ...base.keyConcepts.map((k) => k.explanation), ...plot.map((p) => p.summary)]);
  // 알아보기 검사에서 댄 주요 인물이 자료 어디에도 없으면 다른 책과 헷갈린 것으로 본다
  const named = (options.mainCharacters ?? []).map((n) => n.replace(/\s*\(.*\)\s*/u, '').trim()).filter((n) => n.length >= 2);
  const everywhere = [summary, rawIntro, ...spoilers, ...people].join(' ');
  if (named.length && !named.some((n) => everywhere.includes(n) || everywhere.includes(n.slice(0, 2)))) fail('인물 불일치');
  return {
    ...base,
    interpretations,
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
 * 수정: 2026-12-02 08:20 · 박건준
 * 클래스: BuiltDossier
 * 목적: `buildDossier` 결과. Firestore에 쓰기 전의 값이다.
 *       `searched`는 검색 보강 출처를 하나라도 받았는지다. limited면
 *       `content`가 null이다.
 */
export interface BuiltDossier {
  status: 'ready' | 'limited';
  recognition: Recognition;
  content: DossierContent | null;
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
 * 수정: 2026-12-02 08:20 · 박건준
 * 클래스: BuildDeps
 * 목적: dossier를 만드는 데 쓰는 외부 기능. 테스트에서 가짜로 바꾼다.
 *       `shelf`는 등록 문서의 제목·저자(없으면 null), `edition`은 카카오 판
 *       정보(서버 확인용, 없으면 확인하지 않는다)다.
 */
export interface BuildDeps {
  ai: AiClient;
  seoji: (isbn: string) => Promise<SeojiBook | null>;
  models: { dossier: string; embedding: string };
  shelf?: ShelfTitle | null;
  edition?: (isbn: string) => Promise<EditionFacts | null>;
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
 * 수정: 2026-12-02 08:18 · 박건준
 * 함수: buildDossier
 * 목적: ISBN 하나로 dossier 내용을 만든다(Firestore에는 쓰지 않는다, v4).
 *       1. 국립중앙도서관 서지정보·카카오 판 정보(서버 확인용)
 *       2. 알아보기 검사(모델 지식) → 서버 확인(`checkRecognition`)
 *       3. unknown이면 검색 보강을 한 번 해서 다시 묻는다. 확인되면 partial
 *          까지만 올린다(덜 알려진 책에만 검색을 쓴다)
 *       4. known은 전체 자료, partial은 작가·시대만 만든다(모델 지식,
 *          `json`). 검증에 걸리면 이유를 붙여 한 번 다시 만든다
 *       5. known(확신도 high·medium)만 `요약 + 주제 + 분위기`를 임베딩
 *       unknown은 내용 없이 limited다. AI 입력은 ISBN, 국립중앙도서관 값,
 *       서재 문서의 제목·저자뿐이다.
 * 인자: isbn — ISBN-13
 *       deps — AI·서지정보·판 정보·모델 이름·서재 제목과 저자
 * 반환: 만든 내용. AI 실패·두 번 검증 실패는 예외
 * 근거: 기획 — 12d 결정 "책 자료 v4: 모델 지식으로 직접 만들고, 모르는 책은 거른다"
 */
export async function buildDossier(isbn: string, deps: BuildDeps): Promise<BuiltDossier> {
  const seoji = await deps.seoji(isbn);
  const facts = deps.edition ? await deps.edition(isbn).catch(() => null) : null;
  const shelf = deps.shelf ?? null;
  const authors = seoji?.authors.length ? seoji.authors : shelf?.author ? [shelf.author] : [];
  const usage: AiUsage = { promptTokens: 0, outputTokens: 0, thoughtTokens: 0, totalTokens: 0 };
  let calls = 0;
  const add = (result: AiResult) => {
    calls++;
    usage.promptTokens += result.usage.promptTokens;
    usage.outputTokens += result.usage.outputTokens;
    usage.thoughtTokens = (usage.thoughtTokens ?? 0) + (result.usage.thoughtTokens ?? 0);
    usage.totalTokens += result.usage.totalTokens;
  };
  const recognize = async (research = '') => {
    const result = await deps.ai.json(deps.models.dossier, recognitionPrompt(isbn, seoji, shelf, research), RECOGNITION_SCHEMA);
    add(result);
    return checkRecognition(result.text, authors, facts);
  };
  let recognition = await recognize();
  let research = '';
  let sources: string[] = [];
  if (recognition.level === 'unknown') {
    const searched = await deps.ai.searchText(deps.models.dossier, researchPrompt(isbn, seoji, shelf));
    add(searched);
    if (searched.sources.length) {
      const again = await recognize(searched.text);
      if (again.level !== 'unknown') {
        recognition = { ...again, level: 'partial', reasons: [...again.reasons, 'search'] };
        research = searched.text;
        sources = searched.sources.slice(0, 5);
      }
    }
  }
  if (recognition.level === 'unknown') {
    return { status: 'limited', recognition, content: null, seoji, sources: [], searched: false, embedding: null, usage, calls };
  }
  const level = recognition.level === 'known' ? 'full' : 'partial';
  const options: ValidateOptions = { level, mainCharacters: recognition.mainCharacters, maxYear: facts?.year ?? null };
  const prompt = contentPrompt(isbn, seoji, shelf, level, research);
  let content: DossierContent;
  try {
    const first = await deps.ai.json(deps.models.dossier, prompt, DOSSIER_SCHEMA);
    add(first);
    content = validateDossier(parseJson(first.text), options);
  } catch (error) {
    if (!(error instanceof Error) || !error.message.startsWith('dossier 검증 실패')) throw error;
    const retry = await deps.ai.json(deps.models.dossier,
      `${prompt}\n\n방금 답은 검사에 걸렸어(${error.message.replace('dossier 검증 실패: ', '')}). 고쳐서 다시 써.`, DOSSIER_SCHEMA);
    add(retry);
    content = validateDossier(parseJson(retry.text), options);
  }
  let embedding: number[] | null = null;
  if (content.confidence !== 'low') {
    const chunk = [content.summary, `주제: ${content.themes.join(', ')}`, `분위기: ${content.moods.join(', ')}`].join('\n');
    calls++;
    embedding = await deps.ai.embed(deps.models.embedding, chunk, EMBEDDING_DIMENSIONS);
  }
  return { status: 'ready', recognition, content, seoji, sources, searched: sources.length > 0, embedding, usage, calls };
}

/**
 * 작성: 2026-12-02 08:18 · 박건준
 * 함수: parseJson
 * 목적: AI 답 JSON을 읽는다. 읽지 못하면 검증 실패다.
 * 인자: text — AI 답
 */
function parseJson(text: string): unknown {
  try {
    return JSON.parse(text);
  } catch {
    throw new Error('dossier 검증 실패: JSON 아님');
  }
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
 * 수정: 2026-12-02 08:20 · 박건준
 * 함수: claimDossier
 * 목적: 트랜잭션으로 이 ISBN의 dossier를 만들 차례인지 정하고, 맞으면
 *       `pending`으로 표시한다.
 *       - 문서 없음 → 만든다
 *       - 지금 판(v4)의 ready·limited → 만들지 않는다. 예전 판(v3 이하)은 다시
 *         만든다(12d)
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
      const current = Number(snap.get('version') ?? 0) >= DOSSIER_VERSION;
      // 지금 판(v4)의 완성·limited는 그대로 두고, 예전 판은 다시 만든다
      if ((status === 'ready' || status === 'unknown' || status === 'limited') && current) return false;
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
 * 수정: 2026-12-02 08:42 · 박건준
 * 클래스: CreateDeps
 * 목적: `createDossierFor`가 쓰는 외부 기능과 시계·설정. `skipQuota`는 관리
 *       스크립트(예전 판 다시 만들기)가 사용자 하루 한도를 세지 않게 할 때만
 *       true다.
 */
export interface CreateDeps extends BuildDeps {
  now: () => number;
  dailyLimit: number;
  skipQuota?: boolean;
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-02 08:42 · 박건준
 * 함수: createDossierFor
 * 목적: 책 등록 하나에 대해 dossier를 만든다.
 *       순서: ISBN 확인 → 중복 방지 트랜잭션 → kill switch·사용자 한도 →
 *       서지정보 → AI → 검증 → 임베딩 → 저장
 *       - kill switch가 켜졌거나 사용자 하루 30권을 넘으면 deferred
 *       - 일일 사용량에 `createDossier`로 센다
 *       - AI·검증 실패는 failed(다시 시도하지 않는다)
 *       - 스포일러는 `private/spoilers` 하위 문서에만 쓴다
 *       - v4: 알아보기 결과(`recognition`)와 배경 필드를 쓴다. 모르는 책은
 *         limited로 내용 없이 저장한다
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
  if (!deps.skipQuota && !await consumeUserQuota(uid, deps.now())) {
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
  const { seoji, recognition } = built;
  // limited(모르는 책)는 제목·지은이·출판 정보만 남기고 내용을 비운다
  const content = built.content ?? { confidence: 'low' as const, title: deps.shelf?.title ?? '',
    authors: deps.shelf?.author ? [deps.shelf.author] : [], publisher: '', summary: '', intro: '', introDropped: false,
    characters: [], themes: [], moods: [], plotSegments: [], spoilers: [], authorContext: '', historicalContext: '',
    keyConcepts: [], interpretations: [], readingGuide: [] };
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
    authorContext: content.authorContext,
    historicalContext: content.historicalContext,
    keyConcepts: content.keyConcepts,
    interpretations: content.interpretations,
    readingGuide: content.readingGuide,
    recognition: recognition.level,
    recognitionModel: recognition.modelLevel,
    recognitionReasons: recognition.reasons,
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
    recognition: recognition.level, recognitionModel: recognition.modelLevel, reasons: recognition.reasons,
    segments: content.plotSegments.length, intro: !!content.intro, introDropped: content.introDropped,
    totalPages: seoji?.totalPages ?? null, searched: built.searched,
    calls: built.calls, ...built.usage });
  return built.status;
}

/**
 * 작성: 2026-12-02 08:18 · 박건준
 * 함수: kakaoEdition
 * 목적: 카카오 ISBN 검색으로 판 정보(지은이·나온 해·옮긴이 유무)를 읽는다.
 *       서버 확인용이라 AI에 넣지 않는다. 실패하면 null(확인하지 않는다).
 * 인자: isbn — ISBN-13
 *       key — 카카오 REST 키(없으면 함수 비밀값). 확인 스크립트가 넘긴다
 */
export async function kakaoEdition(isbn: string, key?: string): Promise<EditionFacts | null> {
  try {
    // → 외부 API: 카카오 책 검색(ISBN)
    const result = await searchKakao({ query: isbn, page: 1, target: 'isbn' }, key ?? KAKAO_REST_API_KEY.value());
    const book = result.documents.find((b) => b.isbn.split(/\s+/u).includes(isbn)) ?? result.documents[0];
    if (!book) return null;
    const year = Number((book.datetime ?? '').slice(0, 4));
    return { authors: book.authors, year: Number.isInteger(year) && year > 1000 ? year : null,
      translated: book.translators ? book.translators.length > 0 : null };
  } catch {
    return null;
  }
}

/**
 * 작성: 2026-11-30 15:05 · 박건준
 * 수정: 2026-12-02 08:18 · 박건준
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
  retry: false, secrets: [NL_CERT_KEY, KAKAO_REST_API_KEY], timeoutSeconds: 300, memory: '512MiB',
}, async (event) => {
  const bookId = event.data?.get('bookId');
  const text = (value: unknown) => (typeof value === 'string' ? value.trim().slice(0, 500) : '');
  const shelf = { title: text(event.data?.get('title')), author: text(event.data?.get('author')) };
  const key = NL_CERT_KEY.value();
  const result = await createDossierFor(bookId, event.params.uid, {
    ai: vertexClient(),
    shelf: shelf.title ? shelf : null,
    seoji: (isbn) => lookupSeoji(isbn, key),
    edition: (isbn) => kakaoEdition(isbn),
    models: readAiModels(),
    now: () => Date.now(),
    dailyLimit: readSettings().dailyLimit,
  });
  logger.info('createDossier', { uid: event.params.uid.slice(0, 6), result });
});
