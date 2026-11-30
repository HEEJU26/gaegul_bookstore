import { logger } from 'firebase-functions/v2';
import { defineSecret } from 'firebase-functions/params';
import { NL_TIMEOUT_MS } from '../core/limits';

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 변수: NL_CERT_KEY, NL_KEY_UNSET
 * 목적: 국립중앙도서관 ISBN 서지정보 API 인증키(Secret Manager). 키를 받기
 *       전에는 `UNSET`을 넣어 두고, 이 값이면 키 없음으로 본다.
 * 근거: 기획 — 06단계 결정 "키가 없으면 미설정 표시값"
 */
export const NL_CERT_KEY = defineSecret('NL_CERT_KEY');
export const NL_KEY_UNSET = 'UNSET'; // 키가 아직 없음을 뜻하는 표시값

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 클래스: SeojiBook
 * 목적: 국립중앙도서관 서지정보에서 읽은 책 정보.
 */
export interface SeojiBook {
  title: string;
  authors: string[];
  publisher: string;
  totalPages: number | null;
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 함수: hasNlKey
 * 목적: 쓸 수 있는 인증키인지 본다.
 * 인자: key — 비밀값
 * 반환: 비었거나 `UNSET`이면 false
 */
export function hasNlKey(key: string | undefined): key is string {
  const value = (key ?? '').trim();
  return value.length > 0 && value !== NL_KEY_UNSET;
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 함수: parseTotalPages
 * 목적: 서지정보 `PAGE` 문자열에서 총 쪽수를 읽는다.
 *       - "320 p.", "280p", "320쪽"처럼 숫자 뒤에 p·쪽·면이 붙은 값을 쓴다
 *       - 로마 숫자 서문 쪽("xii, 280p")은 빼고, 숫자가 여럿이면 가장 큰 값
 *       - 숫자만 있으면 그 값
 *       - "1책"처럼 권수만 있거나 비었으면 null
 *       - 1~20000 밖이면 null
 * 인자: page — `PAGE` 값
 * 반환: 총 쪽수 또는 null
 * 근거: 미확인 — `PAGE` 값 형식은 KORMARC 형태사항 관례로 추정했다. 키를
 *       받으면 실제 응답으로 다시 확인한다
 */
export function parseTotalPages(page: unknown): number | null {
  if (typeof page !== 'string') return null;
  const text = page.trim();
  if (!text) return null;
  const marked = [...text.matchAll(/(\d[\d,]*)\s*(?:p\b|p\.|쪽|면|페이지)/gi)]
    .map((m) => Number(m[1].replace(/,/g, '')));
  const values = marked.length > 0 ? marked : /^\d+$/.test(text) ? [Number(text)] : [];
  const pages = values.filter((n) => Number.isInteger(n) && n >= 1 && n <= 20000);
  return pages.length > 0 ? Math.max(...pages) : null;
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 함수: parseSeojiResponse
 * 목적: 서지정보 API 응답(JSON)에서 첫 책을 읽는다.
 * 인자: body — 응답 본문(JSON을 해석한 값)
 * 반환: 책 정보. 결과가 없거나 모양이 다르면 null
 */
export function parseSeojiResponse(body: unknown): SeojiBook | null {
  const docs = (body as { docs?: unknown } | null)?.docs;
  if (!Array.isArray(docs) || docs.length === 0) return null;
  const doc = docs[0] as Record<string, unknown>;
  const text = (key: string) => (typeof doc[key] === 'string' ? (doc[key] as string).trim() : '');
  const title = text('TITLE');
  if (!title) return null;
  const authors = text('AUTHOR').split(/[;,]/).map((a) => a.trim()).filter(Boolean);
  return { title, authors, publisher: text('PUBLISHER'), totalPages: parseTotalPages(doc.PAGE) };
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 함수: lookupSeoji
 * 목적: ISBN으로 국립중앙도서관 서지정보를 조회한다.
 *       - 키가 없거나 실패(시간 초과 8초·응답 오류·형식 오류)하면 null을
 *         돌려주고 dossier 만들기는 계속한다
 *       - 로그에는 ISBN 앞 3자리와 상태만 남긴다(키는 남기지 않는다)
 * 인자: isbn — ISBN-13
 *       key — 인증키
 *       fetchImpl — HTTP 요청 함수. 테스트에서만 바꾼다
 * 반환: 책 정보 또는 null
 * 근거: 표준 — 국립중앙도서관 ISBN 서지정보 API(`SearchApi.do`,
 *       `result_style=json`)
 */
export async function lookupSeoji(isbn: string, key: string | undefined,
    fetchImpl: typeof fetch = fetch): Promise<SeojiBook | null> {
  if (!hasNlKey(key)) return null;
  const params = new URLSearchParams({ cert_key: key.trim(), result_style: 'json', page_no: '1', page_size: '1', isbn });
  try {
    // → 외부 API: 국립중앙도서관 ISBN 서지정보
    const response = await fetchImpl(`https://www.nl.go.kr/seoji/SearchApi.do?${params}`,
      { signal: AbortSignal.timeout(NL_TIMEOUT_MS) });
    if (!response.ok) {
      logger.warn('서지정보 응답 오류', { status: response.status, isbnPrefix: isbn.slice(0, 3) });
      return null;
    }
    return parseSeojiResponse(await response.json());
  } catch (error) {
    logger.warn('서지정보 조회 실패', { error: error instanceof Error ? error.name : 'unknown',
      isbnPrefix: isbn.slice(0, 3) });
    return null;
  }
}
