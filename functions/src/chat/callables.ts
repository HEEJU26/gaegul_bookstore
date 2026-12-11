import { invalidArgument } from '../core/errors';
import { guardedCall } from '../core/guarded_call';
import { RATE_LIMITS } from '../core/limits';
import { readAiModels, readCardModel, readChatModels } from '../core/params';
import { vertexClient } from '../ai/gemini';
import { chatTurn as runChatTurn, ChatDeps, endSession as runEndSession, normalizeTone,
  startSession as runStartSession } from './session';

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 목적: 대화 callable 함수(`startSession`·`chatTurn`·`endSession`). 모두
 *       `guardedCall`로 감싸고 계정별 1분 20회(`RATE_LIMITS.ai`), 중복 요청
 *       처리(같은 `requestId`면 저장한 결과)를 쓴다.
 */

/** 세션·이야기 id 형식(영문·숫자·`_`·`-` 128자 이하) */
const SAFE_ID = /^[A-Za-z0-9_-]{1,128}$/;

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-01 02:03 · 박건준
 * 함수: chatDeps
 * 목적: 실제 AI·모델(대화·위기 판정·기억 검색 임베딩·하루 카드)·시계를 묶는다.
 * 반환: 대화 처리 의존성
 */
function chatDeps(): ChatDeps {
  return { ai: vertexClient(), models: { ...readChatModels(), embedding: readAiModels().embedding, card: readCardModel() },
    now: () => Date.now() };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: id
 * 목적: id 입력을 검사한다.
 * 인자: value — 받은 값
 *       name — 필드 이름(문구용)
 * 반환: id
 */
function id(value: unknown, name: string): string {
  if (typeof value !== 'string' || !SAFE_ID.test(value)) throw invalidArgument(`${name} 정보가 이상해. 다시 열어 줘.`);
  return value;
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 00:03 · 박건준
 * 함수: startSession
 * 목적: 대화 세션 시작(callable). 입력: sessionId(앱이 만든 id),
 *       bookId(서재 책 문서 id), tone, mode(daily 기본, 다 읽은 뒤 마무리
 *       대화는 completion), continueFrom(어제 이야기 이어서: 이전 세션 id),
 *       todayResume(오늘 기록 이어서 하기). 오늘 기록을 다시 열면 돌려주는
 *       sessionId가 보낸 값과 다르다.
 */
export const startSession = guardedCall('startSession', {
  rateLimit: RATE_LIMITS.ai,
  validate: (data) => {
    const bookId = data.bookId;
    if (typeof bookId !== 'string' || !bookId || bookId.includes('/') || bookId.length > 1500) {
      throw invalidArgument('책 연결 정보가 이상해. 다시 열어 줘.');
    }
    const continueFrom = data.continueFrom === undefined || data.continueFrom === null ? undefined
      : id(data.continueFrom, '이어 갈 대화');
    return { sessionId: id(data.sessionId, '대화'), bookId, tone: normalizeTone(data.tone),
      mode: data.mode === 'completion' ? 'completion' as const : 'daily' as const, continueFrom,
      todayResume: data.todayResume === true };
  },
}, (input, ctx) => runStartSession(ctx.uid, input, { now: () => Date.now() }), { timeoutSeconds: 30 });

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 함수: chatTurn
 * 목적: 대화 한 턴(callable). 입력: sessionId, message(1~1500자),
 *       choiceIndex(선택지를 눌렀을 때), tone.
 */
export const chatTurn = guardedCall('chatTurn', {
  rateLimit: RATE_LIMITS.ai,
  validate: (data) => {
    const message = typeof data.message === 'string' ? data.message.trim() : '';
    if (!message || message.length > 1500) throw invalidArgument('답은 1~1500자로 써 줘.');
    const choiceIndex = data.choiceIndex ?? null;
    if (choiceIndex !== null && (typeof choiceIndex !== 'number' || !Number.isInteger(choiceIndex) ||
        choiceIndex < 0 || choiceIndex > 5)) {
      throw invalidArgument('선택지 정보가 이상해. 다시 골라 줘.');
    }
    return { sessionId: id(data.sessionId, '대화'), message, choiceIndex: choiceIndex as number | null,
      tone: normalizeTone(data.tone) };
  },
  // 12d: 생각 모델·긴 설명 답과 한 번 다시 요청까지 담도록 150초
}, (input, ctx) => runChatTurn(ctx.uid, input, chatDeps()), { timeoutSeconds: 150, memory: '512MiB' });

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 08:37 · 박건준
 * 함수: endSession
 * 목적: 대화 세션 종료(callable). 입력: sessionId. 여운 질문과 최종 요약을
 *       저장한다.
 */
export const endSession = guardedCall('endSession', {
  rateLimit: RATE_LIMITS.ai,
  validate: (data) => ({ sessionId: id(data.sessionId, '대화') }),
}, (input, ctx) => runEndSession(ctx.uid, input.sessionId, chatDeps()), { timeoutSeconds: 120 });
