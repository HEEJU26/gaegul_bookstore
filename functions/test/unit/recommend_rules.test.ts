import { describe, expect, it } from 'vitest';
import { isSpecialEdition, sameWork, splitAuthors, workTitleKey } from '../../src/recommend/edition';
import { parseSuggestions, recommendPrompt } from '../../src/recommend/prompts/recommend';
import { isbnOf, verifySuggestion } from '../../src/recommend/service';

// 작성: 2026-12-01 15:15 · 박건준
// 목적: 추천 판본 규칙(앱에서 옮긴 것), AI 출력 읽기, 프롬프트 자료를 확인한다.

describe('판본 규칙', () => {
  it('특별판·묶음은 추천하지 않는다(보통 판본·부제는 그대로)', () => {
    for (const t of ['흰 (리커버 특별판)', '데미안 한정판', '해리 포터 세트 (전7권)', '큰글자책 채식주의자', 'Special Edition 소설',
      '82년생 김지영(e오디오북)', '아몬드 (전자책)', 'Demian eBook']) {
      expect(isSpecialEdition(t)).toBe(true);
    }
    for (const t of ['채식주의자', '세트장에서 생긴 일', '데미안: 에밀 싱클레어의 젊은 시절']) expect(isSpecialEdition(t)).toBe(false);
  });

  it('판본 메모만 다른 같은 작품을 같은 책으로 본다', () => {
    expect(workTitleKey('데미안 (개정판)')).toBe(workTitleKey('데미안'));
    expect(sameWork({ title: '채식주의자 (양장본)', author: '한강' }, { title: '채식주의자', author: '한강' })).toBe(true);
    expect(sameWork({ title: '채식주의자', author: '한강' }, { title: '채식주의자', author: '다른 사람' })).toBe(false);
    expect(sameWork({ isbn: '9788936433598', title: 'A', author: '' }, { isbn: '9788936433598', title: 'B', author: '' })).toBe(true);
    expect(sameWork({ title: '1권', author: '' }, { title: '2권', author: '' })).toBe(false);
    expect(splitAuthors('한강, 외국 작가; 한강')).toEqual(['한강', '외국 작가']);
    expect(isbnOf('8936433598 9788936433598')).toBe('9788936433598');
  });
});

describe('카카오 검증', () => {
  it('저자가 맞는 판본 중 제목이 정확히 같은 판본을 먼저 고르고, 저자가 다르면 버린다', async () => {
    const doc = (title: string, author: string, isbn: string) => ({ title, authors: [author], publisher: '', isbn: `x ${isbn}`,
      thumbnail: 'https://t', contents: '', url: '' });
    const search = async () => ({ meta: { is_end: true, total_count: 3 }, documents: [
      doc('82년생 김지영(오늘의 젊은 작가 13)(양장본 HardCover)', '조남주', '9788937473135'),
      doc('82년생 김지영', '조남주', '9788937473401'), doc('82년생 김지영 (리커버 특별판)', '조남주', '9788937473142')] });
    const deps = { ai: {} as never, model: '', search, now: () => 0 };
    expect((await verifySuggestion({ title: '82년생 김지영', author: '조남주', reason: '' }, deps))?.title).toBe('82년생 김지영');
    expect(await verifySuggestion({ title: '82년생 김지영', author: '다른 사람', reason: '' }, deps)).toBeNull();
  });
});

describe('AI 출력과 프롬프트', () => {
  it('형식이 맞는 책만, 같은 제목은 한 번, 최대 권수까지 읽는다', () => {
    const raw = JSON.stringify({ books: [{ title: '아몬드', author: '손원평', reason: '좋아' }, { title: '아몬드', author: 'x', reason: 'y' },
      { title: '', author: 'a', reason: 'b' }, { title: '파친코', author: '이민진', reason: 'r' }, { title: '흰', author: '한강', reason: 'r' }] });
    expect(parseSuggestions(raw, 2).map((s) => s.title)).toEqual(['아몬드', '파친코']);
    expect(parseSuggestions('not json', 8)).toEqual([]);
  });

  it('프롬프트 자료는 기준 책 제목·저자·dossier 값, 취향, 제외 목록뿐이다', () => {
    const prompt = recommendPrompt({ mode: 'taste', base: { title: '채식주의자', author: '한강', intro: '소개', themes: ['폭력'], moods: [] },
      taste: { genres: ['소설'], topics: [] }, exclude: [{ title: '아몬드', author: '손원평' }] }, { min: 5, max: 8 });
    expect(prompt).toContain('5~8권');
    expect(prompt).toContain('"제외":[{"title":"아몬드","author":"손원평"}]');
    expect(prompt).toContain('지어낸 제목');
  });
});
