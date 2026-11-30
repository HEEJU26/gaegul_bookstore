import { describe, expect, it } from 'vitest';
import { Material } from '../../src/cards/evidence';
import { CardFormatError, checkForbidden, validateBook, validateDaily } from '../../src/cards/validate';

// 작성: 2026-12-01 02:45 · 박건준
// 목적: 이야기 카드 작성 원칙 검증(인용 원문 일치, 금지 출처, 섹션 규칙)을
//       확인한다. 문장은 테스트용이다.

/** 사용자 말 */
const m = (i: number, said: string, extra: Partial<Material> = {}): Material => ({ id: `m${i}`, sessionId: 's1', order: i * 2,
  date: '2026-11-02', entryId: '20261102_b', mode: 'daily', question: '어땠어?', said, ...extra });

const materials = [
  m(1, '영혜가 고기를 거부하는 장면이 답답했어'),
  m(2, '가족들이 너무 강압적이라 화가 났어'),
  m(3, '그래도 결국 영혜가 자기를 지키려 한 거라고 생각해'),
];
/** 개굴이 말(반대편)·선택지 */
const forbidden = ['나는 반대로 생각해 봤어. 남편이 평범함을 지키려고 영혜를 외면한 게 상처를 키운 것 같거든.', '아버지의 강요가 너무했어'];

const daily = (o: Record<string, unknown>) => JSON.stringify({ oneLine: '답답했지만 영혜를 이해하게 됐다',
  body: '영혜가 고기를 거부하는 장면이 답답했다. 그래도 자기를 지키려 한 거라고 생각한다.', comment: '끝까지 영혜 편이었네',
  quotes: ['영혜가 고기를 거부하는 장면이 답답했어'], ...o });

describe('하루 카드 검증', () => {
  it('원문 인용과 위치를 남긴다', () => {
    const content = validateDaily(daily({}), materials, forbidden);
    expect(content.quotes).toEqual([{ text: '영혜가 고기를 거부하는 장면이 답답했어', sessionId: 's1', order: 2 }]);
  });

  it('원문과 다른 인용, 인용 없음, 너무 긴 글은 거절한다', () => {
    for (const raw of [daily({ quotes: ['영혜가 고기를 싫어해서 답답했어'] }), daily({ quotes: [] }), daily({ body: '가'.repeat(1201) }),
      daily({ comment: '어떤 장면이 좋았어?' }), 'not json']) {
      expect(() => validateDaily(raw, materials, forbidden)).toThrow(CardFormatError);
    }
  });

  it('반대편 개굴이의 말이나 고르지 않은 선택지를 사용자 생각으로 쓰면 거절한다', () => {
    expect(() => validateDaily(daily({ body: '남편이 평범함을 지키려고 영혜를 외면한 게 상처를 키운 것 같다.' }), materials, forbidden))
      .toThrow(CardFormatError);
    expect(() => validateDaily(daily({ oneLine: '아버지의 강요가 너무했어' }), materials, forbidden)).toThrow(CardFormatError);
  });

  it('사용자가 실제로 고른 선택지(사용자 말에 있는 글)는 쓸 수 있다', () => {
    const chosen = [...materials, m(4, '아버지의 강요가 너무했어')];
    expect(() => checkForbidden('oneLine', '아버지의 강요가 너무했어', forbidden, chosen)).not.toThrow();
  });
});

describe('책 카드 검증', () => {
  const book = (o: Record<string, unknown>) => JSON.stringify({ title: '영혜를 이해하기까지', summary: '답답함이 이해로 바뀌었다.',
    body: '처음엔 답답했다.\n\n끝내 영혜 편이 됐다.', firstSelf: '영혜가 고기를 거부하는 장면이 답답했어',
    nowSelf: '자기를 지키려 한 거라고 생각해', scene: '고기를 거부하는 장면', comment: '끝까지 함께 읽어서 좋았어',
    character: '', ifMe: '', changeBefore: '', changeAfter: '', ...o });

  it('감상 3~6개면 기본 섹션만 남기고 빈 섹션은 넣지 않는다', () => {
    const content = validateBook(book({ character: '영혜가 대단했다', scene: '' }), materials, forbidden);
    expect(content.sections).toEqual({ comment: '끝까지 함께 읽어서 좋았어' });
    expect(content.firstSelf.order).toBeLessThan(content.nowSelf.order);
  });

  it('감상 7개 이상이면 확장 섹션과 달라진 생각(전·후 원문)을 받는다', () => {
    const seven = [...materials, ...[4, 5, 6, 7].map((i) => m(i, `생각 ${i}번은 처음과 달라졌어`))];
    const content = validateBook(book({ character: '영혜에게 마음이 갔다', changeBefore: '답답했어', changeAfter: '생각 7번은 처음과 달라졌어' }),
      seven, forbidden);
    expect(content.sections).toMatchObject({ character: '영혜에게 마음이 갔다', change: { before: '답답했어', after: '생각 7번은 처음과 달라졌어' } });
  });

  it('처음의 나가 지금의 나보다 뒤이거나, 원문이 아니거나, 달라진 생각이 한쪽만 있으면 거절한다', () => {
    const seven = [...materials, ...[4, 5, 6, 7].map((i) => m(i, `생각 ${i}번은 처음과 달라졌어`))];
    for (const raw of [book({ firstSelf: '자기를 지키려 한 거라고 생각해', nowSelf: '영혜가 고기를 거부하는 장면이 답답했어' }),
      book({ nowSelf: '영혜를 완전히 이해했어' })]) {
      expect(() => validateBook(raw, materials, forbidden)).toThrow(CardFormatError);
    }
    expect(() => validateBook(book({ changeBefore: '답답했어' }), seven, forbidden)).toThrow(CardFormatError);
  });
});
