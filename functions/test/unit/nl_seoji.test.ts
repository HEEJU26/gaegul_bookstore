import { describe, expect, it } from 'vitest';
import { hasNlKey, lookupSeoji, parseSeojiResponse, parseTotalPages } from '../../src/books/nl_seoji';
import { AiError, toAiError } from '../../src/ai/gemini';
import { ApiError } from '@google/genai';

// 작성: 2026-11-30 14:57 · 박건준
// 목적: 국립중앙도서관 서지정보 읽기(쪽수 파싱, 응답 처리)와 AI 오류 변환을
//       확인한다. 외부 호출은 가짜로 바꾼다.

describe('총 쪽수 파싱', () => {
  it('숫자 뒤에 p·쪽이 붙은 값을 읽는다', () => {
    expect(parseTotalPages('320 p.')).toBe(320);
    expect(parseTotalPages('280p')).toBe(280);
    expect(parseTotalPages('412쪽')).toBe(412);
    expect(parseTotalPages('1,024 p.')).toBe(1024);
  });

  it('로마 숫자 서문 쪽은 빼고 본문 쪽수를 쓴다', () => {
    expect(parseTotalPages('xii, 280p')).toBe(280);
    expect(parseTotalPages('xiv, 512 p. ; 23 cm')).toBe(512);
  });

  it('숫자만 있으면 그 값을 쓴다', () => {
    expect(parseTotalPages('256')).toBe(256);
  });

  it('권수만 있거나 비었거나 범위를 벗어나면 null이다', () => {
    expect(parseTotalPages('1책')).toBeNull();
    expect(parseTotalPages('')).toBeNull();
    expect(parseTotalPages(undefined)).toBeNull();
    expect(parseTotalPages('0 p.')).toBeNull();
    expect(parseTotalPages('99999 p.')).toBeNull();
  });
});

describe('서지정보 조회', () => {
  const body = { TOTAL_COUNT: '1', docs: [{ TITLE: '채식주의자', AUTHOR: '한강 지음', PUBLISHER: '창비',
    PAGE: '247 p.', EA_ISBN: '9788936434120' }] };

  it('키가 없거나 UNSET이면 부르지 않고 null이다', async () => {
    let called = false;
    const fetchImpl = (async () => { called = true; return new Response('{}'); }) as typeof fetch;
    expect(hasNlKey('UNSET')).toBe(false);
    expect(await lookupSeoji('9788936434120', 'UNSET', fetchImpl)).toBeNull();
    expect(await lookupSeoji('9788936434120', undefined, fetchImpl)).toBeNull();
    expect(called).toBe(false);
  });

  it('첫 결과의 제목·저자·출판사·쪽수를 읽는다', async () => {
    let url = '';
    const fetchImpl = (async (u: string | URL | Request) => { url = String(u);
      return new Response(JSON.stringify(body)); }) as typeof fetch;
    expect(await lookupSeoji('9788936434120', 'key', fetchImpl)).toEqual(
      { title: '채식주의자', authors: ['한강 지음'], publisher: '창비', totalPages: 247 });
    const params = new URL(url).searchParams;
    expect(params.get('isbn')).toBe('9788936434120');
    expect(params.get('result_style')).toBe('json');
  });

  it('결과가 없거나 응답 오류·연결 실패면 null이다', async () => {
    expect(parseSeojiResponse({ docs: [] })).toBeNull();
    expect(parseSeojiResponse(null)).toBeNull();
    const error = (async () => new Response('x', { status: 500 })) as typeof fetch;
    const broken = (async () => { throw new TypeError('fetch failed'); }) as typeof fetch;
    expect(await lookupSeoji('9788936434120', 'key', error)).toBeNull();
    expect(await lookupSeoji('9788936434120', 'key', broken)).toBeNull();
  });
});

describe('AI 오류 변환', () => {
  it('429는 quota, 400은 unsupported, 시간 초과는 timeout이다', () => {
    expect(toAiError(new ApiError({ message: 'x', status: 429 })).kind).toBe('quota');
    expect(toAiError(new ApiError({ message: 'x', status: 400 })).kind).toBe('unsupported');
    expect(toAiError(new ApiError({ message: 'x', status: 504 })).kind).toBe('timeout');
    expect(toAiError(Object.assign(new Error('a'), { name: 'AbortError' })).kind).toBe('timeout');
    expect(toAiError(new Error('뭔가')).kind).toBe('failed');
    expect(toAiError(new AiError('quota')).kind).toBe('quota');
  });
});
