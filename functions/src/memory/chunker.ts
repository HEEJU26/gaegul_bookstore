import { createHash } from 'node:crypto';
import { ChatMessage, isMaterial } from '../chat/turn_rules';
import { MEMORY_CONTEXT_MAX, MEMORY_MIN_ANSWER_CHARS, MEMORY_SAID_MAX, MEMORY_TEXT_MAX } from '../core/limits';

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 목적: 개인 기억 청킹. 사용자 본인 기록(대화 세션·이야기 카드)을 검색할
 *       조각으로 나눈다. Firestore·AI를 쓰지 않는 순수 함수만 둔다.
 *       - 대화: 개굴이 질문 + 사용자 답 한 쌍이 청크 하나
 *       - 카드: 요약 1개 + 본문 문단마다 1개(앞뒤 문단의 한 문장씩 겹침)
 * 근거: 기획 — 최종기획서 5장 RAG "청킹", 08단계 결정 "대상과 청킹"
 */

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 클래스: ChunkDraft
 * 목적: 저장 전 청크 하나.
 *       - text: 임베딩할 원문(500자 이하)
 *       - said: 사용자가 한 말(연결 근거 문장은 여기서만 따온다)
 *       - before·after: 앞뒤 1턴 문맥(대화 청크만, 주입할 때 쓴다)
 */
export interface ChunkDraft {
  text: string;
  said: string;
  before: string;
  after: string;
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 변수: CONNECTION_DENY
 * 목적: 연결 질문에 붙는 "아니야" 선택지. 감상이 아니라 조작으로 본다.
 * 근거: 기획 — 08단계 결정 "선택지 '그건 좀 달라'"
 */
export const CONNECTION_DENY = '그건 좀 달라';

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 변수: EXCLUDED_KINDS
 * 목적: 색인하지 않는 사용자 입력 종류(주제 칩·건너뛰기·더 이야기하기·잘
 *       모르겠어·직접 쓰기 시작).
 * 근거: 기획 — 최종기획서 5장 RAG "제외: 토픽 칩, skip, unsure, 맞장구"
 */
const EXCLUDED_KINDS = ['topic', 'skip', 'continue', 'unsure', 'compose'];

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: clip
 * 목적: 공백을 정리하고 최대 길이로 자른다.
 * 인자: text — 글
 *       max — 최대 글자 수
 * 반환: 자른 글
 */
export function clip(text: string, max: number): string {
  const chars = [...text.replace(/\s+/gu, ' ').trim()];
  return chars.length <= max ? chars.join('') : `${chars.slice(0, max - 1).join('')}…`;
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: letters
 * 목적: 공백·문장부호·자모 웃음을 뺀 글자 수를 센다(맞장구 판단용).
 * 인자: text — 글
 * 반환: 글자 수
 */
function letters(text: string): number {
  return [...text.replace(/[\s.,!?…~'"ㅋㅎㅠㅜ]/gu, '')].length;
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: questionPart
 * 목적: 개굴이 답에서 질문 부분(마지막 문장 쪽)만 남긴다. 긴 공감·설명을
 *       빼서 청크가 사용자 말 중심이 되게 한다.
 * 인자: content — 개굴이 답
 * 반환: 180자 이하의 끝부분
 */
function questionPart(content: string): string {
  const sentences = content.replace(/\s+/gu, ' ').trim().match(/[^.!?。？！]+[.!?。？！]*/gu) ?? [];
  let out = '';
  for (let i = sentences.length - 1; i >= 0; i--) {
    const next = `${sentences[i].trim()} ${out}`.trim();
    if ([...next].length > 180 && out) break;
    out = next;
  }
  return clip(out, 180);
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: isIndexableAnswer
 * 목적: 사용자 메시지를 기억으로 남길지 정한다.
 *       - 실제 감상(`isMaterial`)이어야 한다
 *       - 주제 칩·건너뛰기·더 이야기하기·잘 모르겠어가 아니어야 한다
 *       - 맞장구(공백·문장부호 뺀 글자가 `MEMORY_MIN_ANSWER_CHARS` 미만)가
 *         아니어야 한다
 *       - 연결 부정 선택지("그건 좀 달라")가 아니어야 한다
 * 인자: message — 메시지
 * 반환: 남기면 true
 */
export function isIndexableAnswer(message: ChatMessage): boolean {
  return message.role === 'user' && isMaterial(message) && !EXCLUDED_KINDS.includes(message.kind) &&
    message.content.trim() !== CONNECTION_DENY && letters(message.content) >= MEMORY_MIN_ANSWER_CHARS;
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: sessionChunks
 * 목적: 대화 메시지를 질문·답 쌍 청크로 나눈다. 쌍마다 바로 앞 개굴이 말을
 *       질문으로 붙이고, 앞뒤 쌍을 문맥으로 둔다(문맥에는 색인하지 않은 쌍도
 *       쓴다). 위기 안내 메시지는 질문으로 쓰지 않는다.
 *       위기 세션은 이 함수를 부르기 전에 거른다(`indexer.ts`).
 * 인자: messages — 세션 메시지(순서 무관)
 * 반환: 청크 목록(대화 순서)
 */
export function sessionChunks(messages: ChatMessage[]): ChunkDraft[] {
  const sorted = [...messages].sort((a, b) => a.order - b.order);
  const pairs: { question: string; answer: ChatMessage }[] = [];
  let question = '';
  for (const m of sorted) {
    if (m.role === 'assistant') {
      question = m.kind === 'crisis' ? '' : questionPart(m.content ?? '');
    } else if (m.role === 'user') {
      pairs.push({ question, answer: m });
      question = '';
    }
  }
  const line = (p: { question: string; answer: ChatMessage }) =>
    `${p.question ? `개굴이: ${p.question} / ` : ''}나: ${p.answer.content.trim()}`;
  const chunks: ChunkDraft[] = [];
  pairs.forEach((pair, i) => {
    if (!isIndexableAnswer(pair.answer)) return;
    const said = clip(pair.answer.content, MEMORY_SAID_MAX);
    const text = clip(pair.question ? `개굴이: ${pair.question} 나: ${pair.answer.content.trim()}`
      : `나: ${pair.answer.content.trim()}`, MEMORY_TEXT_MAX);
    chunks.push({ text, said,
      before: i > 0 ? clip(line(pairs[i - 1]), MEMORY_CONTEXT_MAX) : '',
      after: i + 1 < pairs.length ? clip(line(pairs[i + 1]), MEMORY_CONTEXT_MAX) : '' });
  });
  return chunks;
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: sentencesOf
 * 목적: 글을 문장으로 나눈다.
 * 인자: text — 글
 * 반환: 문장 목록
 */
function sentencesOf(text: string): string[] {
  return (text.match(/[^.!?。？！]+[.!?。？！]*/gu) ?? []).map((s) => s.trim()).filter(Boolean);
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: cardChunks
 * 목적: 이야기 카드를 요약 1개 + 본문 문단 청크로 나눈다. 문단 청크에는 앞
 *       문단의 마지막 문장과 뒤 문단의 첫 문장을 겹쳐 붙인다.
 * 인자: card — 제목·본문·요약(`storyDetails.summary`)
 * 반환: 청크 목록(요약 먼저)
 */
export function cardChunks(card: { title: string; body: string; summary: string }): ChunkDraft[] {
  const chunks: ChunkDraft[] = [];
  const summary = card.summary.trim();
  if (summary) chunks.push({ text: clip(summary, MEMORY_TEXT_MAX), said: clip(summary, MEMORY_SAID_MAX), before: '', after: '' });
  const paragraphs = card.body.split(/\n+/u).map((p) => p.trim()).filter((p) => letters(p) >= MEMORY_MIN_ANSWER_CHARS);
  paragraphs.forEach((paragraph, i) => {
    const prev = i > 0 ? sentencesOf(paragraphs[i - 1]).slice(-1)[0] ?? '' : '';
    const next = i + 1 < paragraphs.length ? sentencesOf(paragraphs[i + 1])[0] ?? '' : '';
    chunks.push({ text: clip([prev, paragraph, next].filter(Boolean).join(' '), MEMORY_TEXT_MAX),
      said: clip(paragraph, MEMORY_SAID_MAX), before: '', after: '' });
  });
  return chunks;
}

/**
 * 작성: 2026-11-30 21:23 · 박건준
 * 함수: chunkHash
 * 목적: 청크 원문의 해시. 같으면 다시 임베딩하지 않는다.
 * 인자: text — 청크 원문
 * 반환: sha256 앞 32자
 */
export function chunkHash(text: string): string {
  return createHash('sha256').update(text).digest('hex').slice(0, 32);
}
