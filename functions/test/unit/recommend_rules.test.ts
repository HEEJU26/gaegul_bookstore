import { describe, expect, it } from 'vitest';
import { isExcludedEdition, isSpecialEdition, sameWork, specialEdition, splitAuthors, workTitleKey }
  from '../../src/recommend/edition';
import { knnReasonPrompt, parseSuggestions, parseSummary, recommendPrompt, ruleSummary } from '../../src/recommend/prompts/recommend';
import { isbnOf, verifySuggestion } from '../../src/recommend/service';
import { cleanTags, nameKeys } from '../../src/recommend/tags';

// 작성: 2026-12-01 15:15 · 박건준
// 수정: 2026-12-14 00:47 · 박건준
// 목적: 추천 판본 규칙(앱에서 옮긴 것, 13단계 특별판 고르기), AI 출력 읽기,
//       프롬프트 자료, 가입 추천 성향 문장(AI 문장 검사·규칙 문장), 주제
//       태그 정리(15c)를 확인한다.

describe('판본 규칙', () => {
  it('특별판·묶음은 추천하지 않는다(보통 판본·부제는 그대로)', () => {
    for (const t of ['흰 (리커버 특별판)', '데미안 한정판', '해리 포터 세트 (전7권)', '큰글자책 채식주의자', 'Special Edition 소설',
      '82년생 김지영(e오디오북)', '아몬드 (전자책)', 'Demian eBook']) {
      expect(isSpecialEdition(t)).toBe(true);
    }
    for (const t of ['채식주의자', '세트장에서 생긴 일', '데미안: 에밀 싱클레어의 젊은 시절']) expect(isSpecialEdition(t)).toBe(false);
  });

  it('필사집·"+클래식" 같은 특별판도 뺀다(12e 가입 추천 실제 예)', () => {
    for (const t of ['꽃을 보듯 너를 본다 필사집', '불편한 편의점 필사집', '어쩌면 별들이 너의 슬픔을 가져갈지도 몰라+클래식',
      '어린 왕자 + 클래식', '데미안 필사 노트', '나태주 필사본', '불편한 편의점(벚꽃 에디션)',
      '어쩌면 별들이 너의 슬픔을 가져갈지도 몰라+플러스(리커버)', '꽃을 보듯 너를 본다(100만 부 기념 에디션)(리커버:K)',
      '불편한 편의점 (중문판)  不便的便利店', '[대만판] 불편한 편의점 2 不便利的便利店 2',
      '불편한편의점 2 不便的便利店：人生充電站 : 인생 충전소', 'コンビニ人間']) {
      expect(isSpecialEdition(t)).toBe(true);
    }
    for (const t of ['꽃을 보듯 너를 본다', '어쩌면 별들이 너의 슬픔을 가져갈지도 몰라', '필사적인 하루',
      '클래식 음악 산책', '불편한 편의점', '논어(論語)', '바깥은 여름']) {
      expect(isSpecialEdition(t)).toBe(false);
    }
  });

  it('특별판 종류와 순서를 정하고, 필사집·묶음·전자책·다른 나라 말 판은 고르지 않는다(13단계)', () => {
    expect(specialEdition('불편한 편의점 (큰글자책)')).toEqual({ rank: 0, label: '큰글자판' });
    expect(specialEdition('꽃을 보듯 너를 본다(100만 부 기념 에디션)(리커버:K)')).toEqual({ rank: 1, label: '기념판' });
    expect(specialEdition('불편한 편의점(벚꽃 에디션)')).toEqual({ rank: 2, label: '특별판' });
    expect(specialEdition('어서 오세요, 휴남동 서점입니다 (리커버 에디션)')).toEqual({ rank: 3, label: '리커버판' });
    for (const t of ['꽃을 보듯 너를 본다 필사집', '어쩌면 별들이 너의 슬픔을 가져갈지도 몰라+플러스(리커버)',
      '불편한 편의점 (중문판)  不便的便利店', '해리 포터 세트 (전7권)', '82년생 김지영(e오디오북)', '아몬드 (전자책)']) {
      expect(specialEdition(t)).toBeNull();
      expect(isExcludedEdition(t)).toBe(true);
    }
    expect(specialEdition('불편한 편의점')).toBeNull();
    expect(isExcludedEdition('불편한 편의점(벚꽃 에디션)')).toBe(false);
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

  it('보통 판본이 없으면 특별판을 큰글자 → 기념 → 그 밖 → 리커버 순으로 고른다(13단계)', async () => {
    const doc = (title: string, author: string, isbn: string) => ({ title, authors: [author], publisher: '', isbn: `x ${isbn}`,
      thumbnail: 'https://t', contents: '', url: '' });
    const pick = async (title: string, author: string, docs: ReturnType<typeof doc>[]) => (await verifySuggestion(
      { title, author, reason: '' }, { ai: {} as never, model: '', now: () => 0,
        search: async () => ({ meta: { is_end: true, total_count: docs.length }, documents: docs }) }))?.title ?? null;
    // 꽃을 보듯 너를 본다: 필사집은 빼고 기념 리커버판
    expect(await pick('꽃을 보듯 너를 본다', '나태주', [doc('꽃을 보듯 너를 본다 필사집', '나태주', '9791111111112'),
      doc('꽃을 보듯 너를 본다(100만 부 기념 에디션)(리커버:K)', '나태주', '9791111111129')]))
      .toBe('꽃을 보듯 너를 본다(100만 부 기념 에디션)(리커버:K)');
    // 불편한 편의점: 중문판은 빼고 큰글자가 벚꽃 에디션보다 먼저
    expect(await pick('불편한 편의점', '김호연', [doc('불편한 편의점(벚꽃 에디션)', '김호연', '9791111111211'),
      doc('불편한 편의점 (중문판)  不便的便利店', '김호연', '9791111111228'),
      doc('불편한 편의점 (큰글자책)', '김호연', '9791111111235')])).toBe('불편한 편의점 (큰글자책)');
    // 휴남동 서점: 리커버뿐이면 리커버, 보통 판본이 있으면 보통 판본
    const recover = doc('어서 오세요, 휴남동 서점입니다 (리커버 에디션)', '황보름', '9791111111310');
    expect(await pick('어서 오세요, 휴남동 서점입니다', '황보름', [recover]))
      .toBe('어서 오세요, 휴남동 서점입니다 (리커버 에디션)');
    expect(await pick('어서 오세요, 휴남동 서점입니다', '황보름', [recover,
      doc('어서 오세요, 휴남동 서점입니다', '황보름', '9791111111327')])).toBe('어서 오세요, 휴남동 서점입니다');
    // 빼는 판만 있으면 버린다
    expect(await pick('꽃을 보듯 너를 본다', '나태주', [doc('꽃을 보듯 너를 본다 필사집', '나태주', '9791111111129')])).toBeNull();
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
      taste: { emotions: [], interests: ['소설'] }, exclude: [{ title: '아몬드', author: '손원평' }] }, { min: 5, max: 8 });
    expect(prompt).toContain('5~8권');
    expect(prompt).toContain('"제외":[{"title":"아몬드","author":"손원평"}]');
    expect(prompt).toContain('지어낸 제목');
  });
});

describe('추천 주제 태그(15c)', () => {
  it('# 떼기·공백 정리·중복 빼기, 문장부호·8자 넘음·세 낱말 이상·글 아닌 값은 버리고 최대 3개', () => {
    expect(cleanTags(['#희망', ' 성장 ', '희망', '자기  발견', '상실과 회복의 시간', '성찰!', '첫사랑의 아픔과 치유', 3, '', '용기']))
      .toEqual(['희망', '성장', '자기 발견']);
    expect(cleanTags(['가족', '우정', '모험', '용기'])).toHaveLength(3);
    expect(cleanTags('희망')).toEqual([]);
    expect(cleanTags(undefined)).toEqual([]);
    expect(cleanTags(['아주 긴 세 낱말'])).toEqual([]);
  });

  it('인물 이름(전체·띄어 쓴 부분)이 든 태그는 버린다', () => {
    expect(nameKeys(['에밀 싱클레어', '데미안', '김'])).toEqual(['에밀싱클레어', '에밀', '싱클레어', '데미안']);
    expect(nameKeys(['김영혜', '선윤재'])).toEqual(['김영혜', '영혜', '선윤재', '윤재']); // 성을 뺀 이름도
    expect(cleanTags(['영혜의 고통', '윤재', '고통'], ['김영혜', '선윤재'])).toEqual(['고통']);
    expect(cleanTags(['싱클레어', '데미안의 성장', '자아', '성장'], ['에밀 싱클레어', '데미안'])).toEqual(['자아', '성장']);
  });

  it('AI 출력의 tags를 정리해 읽고, tags가 틀려도 책은 남긴다', () => {
    const raw = JSON.stringify({ books: [
      { title: '아몬드', author: '손원평', reason: '좋아', tags: ['#공감', '성장', '감정 없는 소년의 이야기'] },
      { title: '파친코', author: '이민진', reason: 'r', tags: 'x' },
      { title: '흰', author: '한강', reason: 'r' }] });
    expect(parseSuggestions(raw, 8).map((s) => [s.title, s.tags])).toEqual([['아몬드', ['공감', '성장']], ['파친코', []], ['흰', []]]);
  });

  it('추천 프롬프트는 tags를 주제·분위기 낱말로만, 줄거리·결말·인물 이름 없이 쓰라고 한다', () => {
    for (const mode of ['taste', 'recipe', 'signup'] as const) {
      const p = recommendPrompt({ mode, taste: { emotions: [], interests: [] }, exclude: [] }, { min: 5, max: 8 });
      expect(p).toContain('reason, tags)');
      expect(p).toContain('주제·분위기를 나타내는 낱말 2~3개');
      expect(p).toContain('줄거리 사건·결말·인물 이름은 넣지 마');
    }
  });
});

describe('가입 추천 성향 문장', () => {
  it('AI 문장은 "당신은 \'…마음\'을 가지고 있어요" 꼴·120자 이하·물음표 없음일 때만 쓰고, 아니면 빈 글이다', () => {
    const ok = "당신은 '지쳤지만, 다시 힘내고 싶은 마음'을 가지고 있어요. 에세이에서 쉬어 가요.";
    expect(parseSummary(JSON.stringify({ summary: ok, books: [] }))).toBe(ok);
    expect(parseSummary(JSON.stringify({ summary: "당신은 '외로움'이라는 감정을 가지고 있어요." }))).toBe('');
    expect(parseSummary(JSON.stringify({ summary: '당신은 마음을 다독일 위로를 찾고 있어요.' }))).toBe('');
    expect(parseSummary(JSON.stringify({ summary: '어떤 책이 좋아?' }))).toBe('');
    expect(parseSummary(JSON.stringify({ summary: '가'.repeat(121) }))).toBe('');
    expect(parseSummary(JSON.stringify({ summary: '   ' }))).toBe('');
    expect(parseSummary('not json')).toBe('');
  });

  it('규칙 문장은 첫 감정과 관심 분야(기타 제외, 앞 두 개)로 만든다', () => {
    expect(ruleSummary(['조금 지쳤어요', '외로워요'], ['에세이', '기타', '시', '철학']))
      .toBe("당신은 '지쳤지만, 다시 힘내고 싶은 마음'을 가지고 있어요. 에세이·시 책에서 그 마음을 채워 봐요.");
    expect(ruleSummary([], [])).toBe("당신은 '책과 천천히 친해지고 싶은 마음'을 가지고 있어요.");
  });
});

describe('추천 말투', () => {
  const taste = { emotions: ['외로워요'], interests: ['소설'] };
  it('가입 결과(signup)는 존댓말, 취향 저격·레시피·보완 이유는 개굴이 반말로 쓰라고 한다', () => {
    const signup = recommendPrompt({ mode: 'signup', taste, exclude: [] }, { min: 5, max: 8 });
    expect(signup).toContain('summary와 reason 모두 존댓말');
    expect(signup).not.toContain('편한 반말');
    const similar = recommendPrompt({ mode: 'taste', base: { title: '데미안', author: '헤르만 헤세', intro: '', themes: [],
      moods: [] }, taste, exclude: [] }, { min: 5, max: 8 });
    const recipe = recommendPrompt({ mode: 'recipe', chips: { kinds: ['소설'], moods: [], reasons: [], length: '보통' },
      taste, exclude: [] }, { min: 5, max: 8 });
    const knn = knnReasonPrompt({ mode: 'taste', taste, exclude: [] }, []);
    for (const p of [similar, recipe, knn]) {
      expect(p).toContain('reason은 개굴이의 편한 반말');
      expect(p).not.toContain('존댓말로 써');
    }
  });
});
