import { vertexClient } from '../ai/gemini';
import { invalidArgument } from '../core/errors';
import { guardedCall } from '../core/guarded_call';
import { RATE_LIMITS } from '../core/limits';
import { readCardModel } from '../core/params';
import { buildBook, buildDaily, CardDeps } from './build';

/**
 * 작성: 2026-12-01 02:16 · 박건준
 * 목적: 이야기 카드 callable `buildCard`. `guardedCall`로 감싸고 계정별 1분
 *       20회(`RATE_LIMITS.ai`), 같은 `requestId`면 저장한 결과를 돌려준다.
 *       - 입력: kind(daily·book), id(하루 카드 id `YYYYMMDD_{bookId}` 또는 책
 *         카드 키 ISBN·`book:{bookId}`), apply(하루 카드: 보류한 새 대화 내용
 *         반영), edit(책 카드: 사용자가 고친 제목·요약·본문 → 새 판)
 * 근거: 기획 — 09단계 결정 "입력: kind(daily·book), 대상 id, requestId"
 */

/**
 * 작성: 2026-12-01 02:16 · 박건준
 * 변수: ENTRY_ID, BOOK_KEY
 * 목적: 하루 카드 id와 책 카드 키 형식.
 */
const ENTRY_ID = /^\d{8}_[A-Za-z0-9_-]{1,128}$/u;
const BOOK_KEY = /^(\d{13}|book:[A-Za-z0-9_-]{1,128})$/u;

/**
 * 작성: 2026-12-01 02:16 · 박건준
 * 함수: cardDeps
 * 목적: 실제 AI·카드 모델·시계를 묶는다.
 */
export function cardDeps(): CardDeps {
  return { ai: vertexClient(), model: readCardModel(), now: () => Date.now() };
}

/**
 * 작성: 2026-12-01 02:16 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: textField
 * 목적: 고친 글 입력을 검사한다.
 * 인자: value — 받은 값
 *       max — 최대 글자 수
 *       name — 문구용 이름
 */
function textField(value: unknown, max: number, name: string): string {
  const text = typeof value === 'string' ? value.trim() : '';
  if (!text || [...text].length > max) throw invalidArgument(`${name}을(를) 1~${max}자로 써 줘.`);
  return text;
}

/**
 * 작성: 2026-12-01 02:16 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: buildCard
 * 목적: 하루 카드·책 카드를 만들거나 갱신한다(callable).
 */
export const buildCard = guardedCall('buildCard', {
  rateLimit: RATE_LIMITS.ai,
  validate: (data) => {
    const kind = data.kind;
    const id = typeof data.id === 'string' ? data.id : '';
    if (kind === 'daily' && ENTRY_ID.test(id)) return { kind: 'daily' as const, id, apply: data.apply === true };
    if (kind === 'book' && BOOK_KEY.test(id)) {
      const edit = data.edit && typeof data.edit === 'object' ? data.edit as Record<string, unknown> : null;
      return { kind: 'book' as const, id, edit: edit ? { title: textField(edit.title, 60, '제목'),
        summary: textField(edit.summary, 300, '요약'), body: textField(edit.body, 2000, '본문') } : undefined };
    }
    throw invalidArgument('카드 정보가 이상해. 다시 열어 줘.');
  },
}, (input, ctx) => input.kind === 'daily'
  ? buildDaily(ctx.uid, input.id, cardDeps(), { apply: input.apply })
  : buildBook(ctx.uid, input.id, cardDeps(), { edit: input.edit }),
{ timeoutSeconds: 120, memory: '512MiB' });
