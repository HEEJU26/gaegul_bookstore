import { BookMode } from './turn_policy';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: ShelfBookInfo
 * 목적: 대화에 쓰는 서재 책 값. 카카오에서 온 값 중 AI에 넣는 것은 제목·저자
 *       뿐이다. `bookId`(ISBN)·`completed`는 dossier를 찾고 스포일러 범위를
 *       정하는 데만 쓴다.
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
 * 클래스: DossierView
 * 목적: 대화에 쓰는 dossier 값(서버가 읽은 `bookDossiers/{isbn}`).
 */
export interface DossierView {
  status: string;
  confidence: string;
  summary: string;
  characters: { name: string; role: string; description: string }[];
  themes: string[];
  moods: string[];
  plotSegments: { order: number; approxStartPercent: number; title: string; summary: string }[];
  totalPages: number | null;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: BookContext
 * 목적: 이번 차례 프롬프트에 넣을 책 맥락.
 *       - mode: high·medium·title(제목 기반 모드)
 *       - position: 읽은 위치 %(모르면 null)
 *       - data: 프롬프트에 넣을 JSON 값
 */
export interface BookContext {
  mode: BookMode;
  position: number | null;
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
 * 함수: readingPosition
 * 목적: 책갈피로 읽은 위치 %를 계산한다. 총 쪽수는 책 노트의 `total`, 없으면
 *       dossier `totalPages`를 쓴다. 쪽이나 총 쪽수 중 하나라도 없으면 모른다.
 * 인자: page — 책갈피 쪽(책 노트 `page`)
 *       total — 책 노트 총 쪽수
 *       dossierPages — dossier 총 쪽수
 * 반환: 0~100 사이 위치 또는 null
 * 식: 위치 = 쪽 ÷ 총 쪽수 × 100(100을 넘으면 100)
 */
export function readingPosition(page: unknown, total: unknown, dossierPages: number | null): number | null {
  const p = Number(page);
  const t = Number(total) > 0 ? Number(total) : dossierPages ?? 0;
  if (!Number.isFinite(p) || p <= 0 || !Number.isFinite(t) || t <= 0) return null;
  return Math.min(100, Math.round((p / t) * 1000) / 10);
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
 * 작성: 2026-11-30 20:37 · 박건준
 * 함수: asksLaterPart
 * 목적: 사용자가 이번 말에서 책 내용을 직접 묻는지, 묻는 것이 결말인지 본다.
 *       뒷부분 자료(`askOnlySegments`)는 결말이 아닌 내용을 직접 물은 차례에만
 *       준다.
 * 인자: text — 사용자 말
 *       asked — 질문으로 판단했는지(`lastUserAsked`)
 * 반환: 뒷부분 자료를 줄 차례면 true
 * 근거: 기획 — 최종기획서 4-4 "책갈피 뒤 이야기: 사용자가 직접 물으면 허용",
 *       07단계 결정 "결말은 다 읽기 전에는 주지 않는다". 07단계 실제 확인에서
 *       뒷부분 자료를 늘 주면 묻지 않은 차례에도 뒷장면을 꺼냈다
 */
export function asksLaterPart(text: string, asked: boolean): boolean {
  const request = asked || /(알려|말해|정리해|설명해)\s*(줘|줄래|주라)/u.test(text);
  return request && !/(결말|마지막|끝에|끝나|끝은|엔딩|결국)/u.test(text);
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-11-30 20:41 · 박건준
 * 함수: buildBookContext
 * 목적: 이번 차례 책 맥락을 만든다.
 *       - 제목 기반 모드: 제목·저자만. 책 내용 지식 없이 사용자가 말한 장면·인물
 *         안에서만 대화
 *       - 책을 다 읽음: 줄거리 구간 전부 + 결말(spoilers)
 *       - 위치를 앎: 위치보다 앞 구간은 `readSegments`, 뒤 구간은
 *         `askOnlySegments`(사용자가 결말이 아닌 뒷내용을 직접 물은 차례에만,
 *         `askedLater`). 결말은 주지 않는다.
 *         마지막 구간은 결말에 가까워서, 읽은 위치가 그 앞이면 askOnly에도
 *         넣지 않는다. 책 전체 요약(`summary`)은 뒷부분이 들어 있어서 주지
 *         않는다
 *       - 위치를 모름: 구간 없이 요약·주제·분위기만(요약의 뒷부분은 먼저
 *         꺼내지 않도록 프롬프트가 막는다)
 *       - 인물은 로어북으로 이름이 나온 인물만
 * 인자: book — 서재 책(제목·저자·완독 여부)
 *       dossier — dossier. 없으면 null
 *       spoilers — 결말 목록(다 읽었을 때만 서버가 읽어 넘긴다)
 *       note — 책 노트(`page`, `total`)
 *       recentUserText — 최근 사용자 말
 *       askedLater — 이번 차례에 뒷부분 자료를 줄지(`asksLaterPart`)
 * 반환: 책 맥락
 * 근거: 기획 — 최종기획서 4-4 규칙 "책갈피 뒤 이야기는 개굴이가 먼저 꺼내지
 *       않음, 완독 후 제한 없음", 07단계 결정 표. 마지막 구간을 빼는 것은 07단계
 *       실제 확인에서 "결말 알려 줘"에 마지막 구간 요약으로 결말을 말해서 정한
 *       것이다(결말은 다 읽기 전에는 주지 않는다는 결정을 지키려고)
 */
export function buildBookContext(book: ShelfBookInfo, dossier: DossierView | null, spoilers: string[],
    note: { page?: unknown; total?: unknown } | null, recentUserText: string, askedLater = false): BookContext {
  const mode = bookMode(dossier);
  const base: Record<string, unknown> = { title: book.title, author: book.author, mode };
  if (mode === 'title' || !dossier) return { mode, position: null, data: base };
  const position = book.completed ? 100 : readingPosition(note?.page, note?.total, dossier.totalPages);
  const data: Record<string, unknown> = {
    ...base,
    confidence: dossier.confidence,
    themes: dossier.themes,
    moods: dossier.moods,
    characters: loreFor(dossier.characters, recentUserText),
    readingPosition: book.completed ? 'completed' : position === null ? 'unknown' : `${position}%`,
  };
  if (book.completed || position === null) data.summary = dossier.summary;
  if (book.completed) {
    data.readSegments = dossier.plotSegments;
    data.ending = spoilers;
  } else if (position !== null) {
    data.readSegments = dossier.plotSegments.filter((s) => s.approxStartPercent < position);
    const later = dossier.plotSegments.filter((s) => s.approxStartPercent >= position);
    if (askedLater) data.askOnlySegments = later.slice(0, Math.max(0, later.length - 1)); // 마지막 구간은 결말 쪽
  }
  return { mode, position, data };
}
