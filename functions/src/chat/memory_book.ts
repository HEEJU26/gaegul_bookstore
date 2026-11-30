import { AiClient, AiUsage } from '../ai/gemini';
import { ChatMessage, isMaterial } from './turn_rules';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 변수: RECENT_TURNS, SUMMARIZE_BATCH
 * 목적: 메모리북 값. 프롬프트에는 롤링 요약 + 최근 10턴(사용자 말과 개굴이
 *       답 한 쌍이 한 턴, 메시지 20개)만 넣는다. 요약에서 빠진 메시지가 10개
 *       (5턴) 넘게 쌓이면 한 번에 요약에 합친다.
 * 근거: 기획 — 07단계 결정 "메모리북: 롤링 요약 + 최근 10턴". 미확인 — 5턴씩
 *       묶어 요약하는 것은 호출 수를 줄이려고 정한 값
 */
export const RECENT_TURNS = 10; // 프롬프트에 그대로 넣는 최근 턴 수
export const SUMMARIZE_BATCH = 10; // 요약에 합칠 메시지가 이만큼 쌓이면 요약한다

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: splitMemory
 * 목적: 요약되지 않은 메시지를 "최근 10턴"과 "요약할 오래된 메시지"로 나눈다.
 * 인자: unsummarized — 요약에 아직 들어가지 않은 메시지(순서대로)
 * 반환: 최근 메시지와 요약할 메시지(쌓인 수가 `SUMMARIZE_BATCH`보다 적으면
 *       요약할 메시지는 빈 목록이고, 최근 메시지에 모두 들어간다)
 */
export function splitMemory(unsummarized: ChatMessage[]): { recent: ChatMessage[]; older: ChatMessage[] } {
  const keep = RECENT_TURNS * 2;
  if (unsummarized.length <= keep) return { recent: unsummarized, older: [] };
  const overflow = unsummarized.slice(0, unsummarized.length - keep);
  if (overflow.length < SUMMARIZE_BATCH) return { recent: unsummarized, older: [] };
  return { recent: unsummarized.slice(-keep), older: overflow };
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: transcript
 * 목적: 메시지를 요약용 대화록 글로 바꾼다. 사용자 말과 개굴이 말을 구분하고,
 *       조작(칩·건너뛰기)은 표시한다.
 * 인자: messages — 메시지
 * 반환: 대화록
 */
export function transcript(messages: ChatMessage[]): string {
  return messages.map((m) => m.role === 'assistant' ? `개굴이: ${m.content}`
    : `사용자${isMaterial(m) ? '' : '(조작)'}: ${m.content}`).join('\n');
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 변수: SUMMARY_SCHEMA
 * 목적: 롤링 요약 출력 스키마.
 */
const SUMMARY_SCHEMA = {
  type: 'object', properties: { summary: { type: 'string' } }, required: ['summary'],
} as const;

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: rollSummary
 * 목적: 지난 요약에 오래된 메시지를 합쳐 새 롤링 요약을 만든다.
 *       - 사용자가 한 말(생각·장면·인물)과 개굴이가 한 질문을 나눠 적는다
 *       - 대화에 없는 내용을 더하지 않는다, 600자 이하
 * 인자: ai — AI 클라이언트
 *       model — 모델 이름
 *       previous — 지난 요약(없으면 빈 문자열)
 *       older — 요약에 합칠 메시지
 * 반환: 새 요약과 사용량
 */
export async function rollSummary(ai: AiClient, model: string, previous: string,
    older: ChatMessage[]): Promise<{ summary: string; usage: AiUsage }> {
  const prompt = `독서 대화의 지난 내용을 다음 대화에 쓸 메모로 줄여 줘.
- 사용자가 실제로 한 말(생각, 느낌, 언급한 장면·인물)과 개굴이가 물은 것을 나눠서 적는다.
- 대화에 없는 내용은 더하지 않는다. 사용자가 고르지 않은 선택지는 사용자 생각으로 쓰지 않는다.
- 600자 이하, 한국어. summary 필드 JSON으로만 답한다.

[지난 메모]
${previous || '(없음)'}

[이어진 대화]
${transcript(older)}`;
  const result = await ai.json(model, prompt, SUMMARY_SCHEMA);
  let summary = previous;
  try {
    const parsed = JSON.parse(result.text) as { summary?: unknown };
    if (typeof parsed.summary === 'string' && parsed.summary.trim()) summary = parsed.summary.trim().slice(0, 800);
  } catch {
    // 요약에 실패하면 지난 요약을 그대로 쓴다(대화는 막지 않는다)
  }
  return { summary, usage: result.usage };
}
