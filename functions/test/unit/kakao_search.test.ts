import { HttpsError } from 'firebase-functions/v2/https';
import { describe, expect, it } from 'vitest';
import { searchKakao, validateSearch } from '../../src/kakao/search';

// 작성: 2026-11-29 17:15 · 박건준
// 목적: 카카오 검색 프록시의 입력 검사, 응답 상태별 오류 변환, 필드 고르기를
//       확인한다. 카카오 호출은 가짜 fetch로 바꾼다.

const KEY = 'test-key';

/** 정해진 상태와 본문을 돌려주는 가짜 fetch */
function fakeFetch(status: number, body: unknown, seen?: { url?: string; auth?: string }): typeof fetch {
  return (async (url: string | URL | Request, init?: RequestInit) => {
    if (seen) {
      seen.url = String(url);
      seen.auth = (init?.headers as Record<string, string>)?.Authorization;
    }
    return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
  }) as typeof fetch;
}

/** 오류 코드를 꺼낸다 */
async function codeOf(promise: Promise<unknown>): Promise<string> {
  try {
    await promise;
    return 'ok';
  } catch (error) {
    return error instanceof HttpsError ? error.code : 'not-https-error';
  }
}

const input = { query: '어린 왕자', page: 1 };

describe('kakaoSearch 입력 검사', () => {
  it('검색어는 공백을 지운 1~100자다', () => {
    expect(validateSearch({ query: '  어린 왕자  ' }).query).toBe('어린 왕자');
    expect(() => validateSearch({ query: '   ' })).toThrow(HttpsError);
    expect(() => validateSearch({ query: 'a'.repeat(101) })).toThrow('100자');
    expect(() => validateSearch({})).toThrow(HttpsError);
  });

  it('쪽 번호는 정수 1~50이고 없으면 1이다', () => {
    expect(validateSearch({ query: 'a' }).page).toBe(1);
    expect(validateSearch({ query: 'a', page: 50 }).page).toBe(50);
    for (const page of [0, 51, 1.5, '2']) {
      expect(() => validateSearch({ query: 'a', page })).toThrow('페이지');
    }
  });

  it('검색 대상은 없음 또는 title·isbn·publisher·person만 받는다', () => {
    expect(validateSearch({ query: 'a', target: 'isbn' }).target).toBe('isbn');
    expect(validateSearch({ query: 'a', target: null }).target).toBeUndefined();
    expect(() => validateSearch({ query: 'a', target: 'author' })).toThrow('검색 방식');
  });
});

describe('kakaoSearch 카카오 호출', () => {
  it('size 20, 정확도순으로 부르고 키는 Authorization 헤더로만 보낸다', async () => {
    const seen: { url?: string; auth?: string } = {};
    await searchKakao({ query: '모순', page: 2, target: 'title' }, KEY,
      fakeFetch(200, { documents: [], meta: { is_end: true, total_count: 0 } }, seen));
    const url = new URL(seen.url!);
    expect(url.origin + url.pathname).toBe('https://dapi.kakao.com/v3/search/book');
    expect(Object.fromEntries(url.searchParams)).toEqual({ query: '모순', size: '20', page: '2', sort: 'accuracy', target: 'title' });
    expect(seen.auth).toBe(`KakaoAK ${KEY}`);
    expect(seen.url).not.toContain(KEY);
  });

  it('앱이 쓰는 필드와 옮긴이·나온 날(책 자료 확인용)만 골라 돌려준다', async () => {
    const result = await searchKakao(input, KEY, fakeFetch(200, {
      documents: [{ title: '어린 왕자', authors: ['생텍쥐페리', 7], publisher: '민음사', isbn: '8937460440 9788937460449',
        thumbnail: 'http://img', contents: '소개', url: 'https://book', price: 9000, translators: ['역자'],
        datetime: '2000-01-01', status: '정상판매' }],
      meta: { is_end: false, total_count: 42, pageable_count: 40 },
    }));
    expect(result).toEqual({
      documents: [{ title: '어린 왕자', authors: ['생텍쥐페리'], publisher: '민음사', isbn: '8937460440 9788937460449',
        thumbnail: 'http://img', contents: '소개', url: 'https://book', translators: ['역자'], datetime: '2000-01-01' }],
      meta: { is_end: false, total_count: 42 },
    });
  });

  it('카카오 401·403은 failed-precondition, 429는 resource-exhausted, 그 밖은 unavailable이다', async () => {
    expect(await codeOf(searchKakao(input, KEY, fakeFetch(401, {})))).toBe('failed-precondition');
    expect(await codeOf(searchKakao(input, KEY, fakeFetch(403, {})))).toBe('failed-precondition');
    expect(await codeOf(searchKakao(input, KEY, fakeFetch(429, {})))).toBe('resource-exhausted');
    expect(await codeOf(searchKakao(input, KEY, fakeFetch(500, {})))).toBe('unavailable');
    expect(await codeOf(searchKakao(input, KEY, fakeFetch(200, { documents: 'x' })))).toBe('unavailable');
  });

  it('연결 실패와 시간 초과는 unavailable이고 키가 비면 failed-precondition이다', async () => {
    const broken = (async () => { throw new TypeError('fetch failed'); }) as typeof fetch;
    const slow = (async () => { throw Object.assign(new Error('timeout'), { name: 'TimeoutError' }); }) as typeof fetch;
    expect(await codeOf(searchKakao(input, KEY, broken))).toBe('unavailable');
    expect(await codeOf(searchKakao(input, KEY, slow))).toBe('unavailable');
    expect(await codeOf(searchKakao(input, ' ', fakeFetch(200, {})))).toBe('failed-precondition');
  });
});
