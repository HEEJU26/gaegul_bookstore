import { describe, expect, it } from 'vitest';
import { pseudonymize } from '../../src/research/pseudonymize';

// 작성: 2026-12-09 19:10 · 박건준
// 목적: 연구 보관 가명처리 규칙을 확인한다. 바꿔야 하는 글 20개 이상은 원문이
//       남지 않고 표시로 바뀌어야 하고, 책 이야기 문장 10개는 그대로여야 한다.

const NAMES = ['개굴러버'];

/** [원문, 남으면 안 되는 부분, 들어가야 하는 표시] */
const MUST_REPLACE: [string, string, string][] = [
  ['내 메일은 reader01@gmail.com 이야', 'reader01@gmail.com', '[이메일]'],
  ['frog.lover+book@naver.co.kr로 보내 줘', 'frog.lover+book@naver.co.kr', '[이메일]'],
  ['번호는 010-1234-5678이야', '010-1234-5678', '[전화번호]'],
  ['01012345678로 연락해', '01012345678', '[전화번호]'],
  ['010 1234 5678 이거', '010 1234 5678', '[전화번호]'],
  ['+82 10-1234-5678 로 해', '+82 10-1234-5678', '[전화번호]'],
  ['집 전화 02-123-4567', '02-123-4567', '[전화번호]'],
  ['031-987-6543으로 걸어', '031-987-6543', '[전화번호]'],
  ['주민번호 900101-1234567', '900101-1234567', '[주민번호]'],
  ['020315 - 4123456 이었나', '020315 - 4123456', '[주민번호]'],
  ['경기도 파주시 하우3길 79-5, 1동 402호에 살아', '하우3길 79-5', '[주소]'],
  ['서울특별시 강남구 테헤란로 123 근처', '테헤란로 123', '[주소]'],
  ['회사가 세종대로 110에 있어', '세종대로 110', '[주소]'],
  ['예전엔 역삼동 123-45에 살았어', '역삼동 123-45', '[주소]'],
  ['봉천동 12번지 골목', '봉천동 12번지', '[주소]'],
  ['우리 집 101동 1203호야', '101동 1203호', '[주소]'],
  ['내 블로그 https://blog.naver.com/frog123 봐 줘', 'blog.naver.com/frog123', '[링크]'],
  ['www.example.com/me 에 적어 뒀어', 'www.example.com/me', '[링크]'],
  ['http://instagram.com/reader 팔로우', 'instagram.com/reader', '[링크]'],
  ['개굴러버는 이 책이 좋았어', '개굴러버', '사용자'],
  ['사람들이 나를 개굴러버라고 불러', '개굴러버', '사용자'],
];

/** 책 이야기 문장: 바뀌면 안 된다 */
const MUST_KEEP = [
  '1984년 4월, 윈스턴은 집으로 돌아가는 길에 일기장을 샀다.',
  '그는 앞으로 3년을 더 기다리기로 했다.',
  '주인공은 10살 때 처음으로 바다를 보았다.',
  '영혜는 그날 이후 고기를 먹지 않았다.',
  '운동 30분이 그에게는 하루의 전부였다.',
  '3장에서 데미안이 싱클레어에게 한 말이 기억에 남아.',
  '그 길 끝에서 두 사람은 2시간 동안 말이 없었다.',
  '마을 사람 200명이 광장으로 모였다.',
  'p.152의 장면이 제일 좋았어, 100% 공감해.',
  '이 책의 ISBN은 9788936434120이야. 하루 2~3쪽씩 천천히 읽었어.',
];

describe('연구 보관 가명처리', () => {
  it('바꿔야 하는 글은 원문 없이 표시로 바꾼다', () => {
    expect(MUST_REPLACE.length).toBeGreaterThanOrEqual(20);
    for (const [text, secret, tag] of MUST_REPLACE) {
      const out = pseudonymize(text, NAMES);
      expect(out.text, text).not.toContain(secret);
      expect(out.text, text).toContain(tag);
      expect(out.replaced, text).toBeGreaterThan(0);
    }
  });

  it('도로명 주소는 앞의 시·도·구 이름까지 함께 바꾼다', () => {
    const out = pseudonymize('경기도 파주시 하우3길 79-5, 1동 402호에 살아').text;
    expect(out).toBe('[주소]에 살아');
  });

  it('책 이야기 문장은 그대로 둔다', () => {
    expect(MUST_KEEP.length).toBe(10);
    for (const text of MUST_KEEP) {
      const out = pseudonymize(text, NAMES);
      expect(out.text).toBe(text);
      expect(out.replaced).toBe(0);
    }
  });

  it('한 글자 이름은 바꾸지 않는다(다른 낱말과 겹친다)', () => {
    expect(pseudonymize('나는 책이 좋아', ['나']).text).toBe('나는 책이 좋아');
  });

  it('이름에 정규식 특수 문자가 있어도 글자 그대로 찾는다', () => {
    expect(pseudonymize('a.b는 a+b가 아니야', ['a.b']).text).toBe('사용자는 a+b가 아니야');
  });
});
