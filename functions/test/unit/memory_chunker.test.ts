import { describe, expect, it } from 'vitest';
import { ChatMessage, CONNECTION_DENY } from '../../src/chat/turn_rules';
import { cardChunks, chunkHash, sessionChunks } from '../../src/memory/chunker';
import { cardDecision, sessionDecision } from '../../src/memory/triggers';

// 작성: 2026-11-30 21:33 · 박건준
// 수정: 2026-12-02 08:47 · 박건준
// 목적: 개인 기억 청킹(질문·답 쌍, 제외 규칙, 긴 설명 답, 카드 문단 겹침)과
//       트리거가 할 일을 정하는 규칙을 확인한다. 문장은 테스트용이다.

let order = 0;
const bot = (content: string, kind = 'reply'): ChatMessage => ({ role: 'assistant', kind, content, order: order++ });
const user = (content: string, kind = 'answer'): ChatMessage => ({ role: 'user', kind, content, order: order++ });

describe('대화 청크', () => {
  it('개굴이 질문과 사용자 답을 한 쌍으로 묶고 앞뒤 쌍을 문맥으로 둔다', () => {
    const chunks = sessionChunks([
      bot('오늘은 어떤 이야기부터 해 볼까?', 'opening'),
      user('마음이 움직인 장면부터 이야기할래.', 'topic'),
      bot('그 장면이 궁금하네. 어떤 장면이 남았어?'),
      user('영혜가 고기를 거부하는 장면이 답답했어'),
      bot('답답했구나. 가족들은 어땠어?'),
      user('가족들이 너무 강압적이라 화가 났어'),
    ]);
    expect(chunks).toHaveLength(2);
    expect(chunks[0].text).toBe('개굴이: 그 장면이 궁금하네. 어떤 장면이 남았어? 나: 영혜가 고기를 거부하는 장면이 답답했어');
    expect(chunks[0].said).toBe('영혜가 고기를 거부하는 장면이 답답했어');
    expect(chunks[0].before).toContain('마음이 움직인 장면부터');
    expect(chunks[0].after).toContain('가족들이 너무 강압적이라');
    expect(chunks[1].after).toBe('');
  });

  it('주제 칩·건너뛰기·더 이야기하기·잘 모르겠어·맞장구·연결 부정은 색인하지 않는다', () => {
    const chunks = sessionChunks([
      bot('무엇부터 할까?', 'opening'), user('마음이 움직인 장면부터 이야기할래.', 'topic'),
      bot('어땠어?'), user('다른 질문 해 줘', 'skip'),
      bot('어땠어?'), user('조금 더 이야기할래', 'continue'),
      bot('어땠어?'), user('잘 모르겠어', 'unsure'),
      bot('어땠어?'), user('응 맞아'), bot('그랬구나?'), user('ㅋㅋㅋ 좋아'),
      bot('지난번 이야기랑 비슷해?'), user(CONNECTION_DENY),
      bot('그럼 어떤 마음이었어?'), user('친구를 돕는 장면이 따뜻했어'),
    ]);
    expect(chunks.map((c) => c.said)).toEqual(['친구를 돕는 장면이 따뜻했어']);
  });

  it('위기 안내 메시지는 질문으로 붙이지 않는다', () => {
    const chunks = sessionChunks([bot('안내 문구', 'crisis'), user('그래도 책 이야기는 계속하고 싶어')]);
    expect(chunks[0].text).toBe('나: 그래도 책 이야기는 계속하고 싶어');
  });

  it('긴 설명 답(12d)은 끝의 질문 부분(180자 이하)만 붙여 청크가 사용자 말 중심이다', () => {
    const explain = `${'아브락사스는 선과 악을 함께 품은 신이야. '.repeat(60)}\n\n• 두 세계의 상징\n• 자기를 찾는 길\n\n너는 어느 세계에 더 끌렸어?`;
    const chunks = sessionChunks([bot(explain), user('나는 어두운 세계가 더 솔직해 보여서 끌렸어')]);
    expect(chunks).toHaveLength(1);
    expect(chunks[0].said).toBe('나는 어두운 세계가 더 솔직해 보여서 끌렸어');
    expect(chunks[0].text).toContain('너는 어느 세계에 더 끌렸어?');
    expect([...chunks[0].text].length).toBeLessThanOrEqual(180 + 60);
    expect(chunks[0].text).not.toContain('\n');
  });
});

describe('카드 청크', () => {
  it('요약 1개와 문단마다 1개를 만들고, 문단 청크에 앞뒤 문단의 한 문장씩 겹친다', () => {
    const chunks = cardChunks({ title: '제목', summary: '영혜의 선택이 답답하면서도 이해됐다.',
      body: '처음엔 답답했다. 왜 저럴까 싶었다.\n\n가족 모임 장면에서 마음이 바뀌었다. 영혜가 혼자였다.\n\n결국 나는 영혜 편이 됐다.' });
    expect(chunks).toHaveLength(4);
    expect(chunks[0].said).toBe('영혜의 선택이 답답하면서도 이해됐다.');
    expect(chunks[2].text).toBe('왜 저럴까 싶었다. 가족 모임 장면에서 마음이 바뀌었다. 영혜가 혼자였다. 결국 나는 영혜 편이 됐다.');
    expect(chunks[2].said).toBe('가족 모임 장면에서 마음이 바뀌었다. 영혜가 혼자였다.');
  });

  it('원문이 같으면 해시도 같다', () => {
    expect(chunkHash('같은 글')).toBe(chunkHash('같은 글'));
    expect(chunkHash('같은 글')).not.toBe(chunkHash('다른 글'));
  });
});

describe('트리거가 할 일', () => {
  it('세션: ended로 바뀔 때만 색인하고, 위기 표시·삭제는 지운다', () => {
    expect(sessionDecision({ status: 'active' }, { status: 'ended' })).toBe('index');
    expect(sessionDecision({ status: 'ended' }, { status: 'ended', summary: '바뀜' })).toBe('ignore');
    expect(sessionDecision({ status: 'active' }, { status: 'active', turnCount: 3 })).toBe('ignore');
    expect(sessionDecision({ status: 'ended' }, { status: 'active', crisisFlagged: true })).toBe('delete');
    expect(sessionDecision({ status: 'ended' }, undefined)).toBe('delete');
  });

  it('카드: ready가 되거나 내용이 바뀔 때만 색인하고, 만드는 중 단계·형광펜 갱신은 무시한다', () => {
    const fields = ['oneLine', 'body'];
    expect(cardDecision({ status: 'building' }, { status: 'building', buildStage: 'write' }, fields)).toBe('ignore');
    expect(cardDecision({ status: 'building' }, { status: 'ready', body: '본문' }, fields)).toBe('index');
    expect(cardDecision({ status: 'ready', body: '본문' }, { status: 'ready', body: '본문', highlights: [] }, fields)).toBe('ignore');
    expect(cardDecision({ status: 'ready', body: '본문' }, { status: 'ready', body: '고친 본문' }, fields)).toBe('index');
    expect(cardDecision({ status: 'ready' }, undefined, fields)).toBe('delete');});
});
