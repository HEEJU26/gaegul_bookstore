import { BookMode } from './turn_policy';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-12-01 14:13 · 박건준
 * 클래스: ShelfBookInfo
 * 목적: 대화에 쓰는 서재 책 값. 카카오에서 온 값 중 AI에 넣는 것은 제목·저자
 *       뿐이다. `bookId`(ISBN)·`completed`는 dossier를 찾고 스포일러 범위를
 *       정하는 데만 쓴다(`completed`: 다 읽음 상태이거나 완독일이 있음).
 * 근거: 결정(2026-11-30, 대표) — 카카오 값 중 제목·저자만 AI에 넣는다
 */
export interface ShelfBookInfo {
  title: string;
  author: string;
  isbn: string | null;
  completed: boolean;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 클래스: DossierView
 * 목적: 대화에 쓰는 dossier 값(서버가 읽은 `bookDossiers/{isbn}`). 총
 *       쪽수(`totalPages`)는 책갈피를 뺀 뒤로 대화에 쓰지 않는다. `intro`는
 *       v3부터, 작가·시대 배경·개념·해석·읽기 안내는 v4부터 있다(스포일러
 *       없음, 없을 수 있다).
 */
export interface DossierView {
  status: string;
  confidence: string;
  summary: string;
  intro?: string;
  characters: { name: string; role: string; description: string }[];
  themes: string[];
  moods: string[];
  plotSegments: { order: number; approxStartPercent: number; title: string; summary: string }[];
  authorContext?: string;
  historicalContext?: string;
  keyConcepts?: { term: string; explanation: string }[];
  interpretations?: string[];
  readingGuide?: string[];
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-12-01 14:13 · 박건준
 * 클래스: BookContext
 * 목적: 이번 차례 프롬프트에 넣을 책 맥락.
 *       - mode: high·medium·title(제목 기반 모드)
 *       - data: 프롬프트에 넣을 JSON 값
 */
export interface BookContext {
  mode: BookMode;
  data: Record<string, unknown>;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: bookMode
 * 목적: dossier 상태와 확신도로 대화 방식을 정한다.
 *       - ready + high → high(해석·작가 의도 허용)
 *       - ready + medium → medium(해석은 가능성 표현, 작가 의도 피함)
 *       - 그 밖(unknown·low·없음·failed·pending·deferred) → title(제목 기반)
 * 인자: dossier — dossier. 없으면 null
 * 반환: 대화 방식
 * 근거: 기획 — 07단계 결정 "dossier 상태에 따른 대화 방식"
 */
export function bookMode(dossier: DossierView | null): BookMode {
  if (!dossier || dossier.status !== 'ready') return 'title';
  if (dossier.confidence === 'high') return 'high';
  if (dossier.confidence === 'medium') return 'medium';
  return 'title';
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: loreFor
 * 목적: 로어북. 최근 사용자 말에 이름이 나온 인물 항목만 고른다.
 * 인자: characters — dossier 인물 목록
 *       recentUserText — 최근 사용자 말(이어 붙인 글)
 * 반환: 이름이 나온 인물 항목
 * 근거: 기획 — 07단계 결정 "로어북: 사용자 말에 나온 인물만 맥락에"
 */
export function loreFor(characters: DossierView['characters'], recentUserText: string): DossierView['characters'] {
  return characters.filter((c) => {
    const name = c.name.replace(/\s*\(.*\)\s*/u, '').trim();
    return name.length >= 1 && recentUserText.includes(name);
  });
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 함수: buildBookContext
 * 목적: 이번 차례 책 맥락을 만든다.
 *       - 제목 기반 모드: 제목·저자만. 책 내용 지식 없이 사용자가 말한 장면·인물
 *         안에서만 대화
 *       - 다 읽기 전: 스포일러 없는 소개(`intro`, 없으면 뺀다)·주제·분위기와
 *         로어북 인물만. 줄거리 구간·결말·책 전체 요약은 주지 않는다
 *       - 다 읽은 뒤: 요약·줄거리 구간 전부·결말(spoilers)까지 준다
 *       - 인물은 로어북으로 이름이 나온 인물만
 *       - v4(12d): 작가·시대 배경·개념·해석·읽기 안내(스포일러 없음)는 다 읽기
 *         전에도 준다. 작가만 아는 책(partial)은 제목 기반 모드에 배경만, 모르는
 *         책(limited)은 `limited` 표시만 준다
 * 인자: book — 서재 책(제목·저자·완독 여부)
 *       dossier — dossier. 없으면 null
 *       spoilers — 결말 목록(다 읽었을 때만 서버가 읽어 넘긴다)
 *       recentUserText — 최근 사용자 말
 * 반환: 책 맥락
 * 근거: 결정(2026-12-01, 대표) — 책갈피(읽은 쪽) 삭제. 줄거리 구간 위치는
 *       대략값이라 쪽수로 스포일러를 정확히 막지 못해, 다 읽기 전에는 줄거리
 *       구간·결말·전체 요약을 쓰지 않는다. 최종기획서 4-4 "완독 후 제한 없음"
 */
export function buildBookContext(book: ShelfBookInfo, dossier: DossierView | null, spoilers: string[],
    recentUserText: string): BookContext {
  const mode = bookMode(dossier);
  const base: Record<string, unknown> = { title: book.title, author: book.author, mode,
    readState: book.completed ? 'completed' : 'reading' };
  // 모르는 책(v4 limited)은 아는 척하지 않게 표시만 한다
  if (dossier?.status === 'limited') return { mode, data: { ...base, limited: true } };
  // 배경(스포일러 없음): 작가·시대·개념·해석·읽기 안내. 있는 것만 넣는다
  const background: Record<string, unknown> = {};
  if (dossier?.status === 'ready') {
    if (dossier.authorContext) background.authorContext = dossier.authorContext;
    if (dossier.historicalContext) background.historicalContext = dossier.historicalContext;
    if (dossier.keyConcepts?.length) background.keyConcepts = dossier.keyConcepts;
    if (dossier.interpretations?.length) background.interpretations = dossier.interpretations;
    if (dossier.readingGuide?.length) background.readingGuide = dossier.readingGuide;
  }
  // 작가만 아는 책(v4 partial, 확신도 low)은 제목 기반 모드에 배경만 더한다
  if (mode === 'title' || !dossier) {
    return { mode, data: { ...base, ...background, ...(dossier?.status === 'ready' && dossier.themes?.length
      ? { themes: dossier.themes, moods: dossier.moods } : {}) } };
  }
  const data: Record<string, unknown> = {
    ...base,
    confidence: dossier.confidence,
    themes: dossier.themes,
    moods: dossier.moods,
    characters: loreFor(dossier.characters, recentUserText),
    ...background,
  };
  const intro = typeof dossier.intro === 'string' ? dossier.intro.trim() : '';
  if (intro) data.intro = intro;
  if (book.completed) {
    data.summary = dossier.summary;
    data.readSegments = dossier.plotSegments;
    data.ending = spoilers;
  }
  return { mode, data };
}
