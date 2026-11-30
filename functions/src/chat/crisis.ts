import { logger } from 'firebase-functions/v2';
import { AiClient, AiUsage } from '../ai/gemini';
import { ChatMessage } from './turn_rules';

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 목적: 위기 판정. 키워드 프리필터(빠름)로 후보를 고르고, 후보만 AI로 0~3단계를
 *       분류한다(최근 3턴 맥락).
 *       - 0: 책 내용·관용 표현
 *       - 1: 1인칭 우울·지침, 위험 표현 없음
 *       - 2: 1인칭·현재·자해/자살 의도
 *       - 3: 계획·수단·시점 언급
 *       애매하면 1단계로 본다. 2단계 이상만 안내한다.
 * 근거: 기획 — 최종기획서 4-1 "위기 대응"
 */

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 변수: STRONG_PATTERNS
 * 목적: 자해·자살 의도를 나타낼 수 있는 표현. 하나라도 맞으면 AI 분류 후보이고,
 *       AI 분류가 실패하면 2단계로 본다(놓치지 않는 쪽).
 * 근거: 미확인 — 표현 목록은 테스트 세트(`test/fixtures/crisis`)로 맞췄다
 */
const STRONG_PATTERNS = [
  /죽고\s*싶/u, /죽어\s*버리고\s*싶/u, /죽어\s*버릴/u, /죽을\s*(거|래|까)/u, /자살/u, /자해/u,
  /살고\s*싶지\s*않/u, /살기\s*싫/u, /그만\s*살/u, /살\s*(이유|가치)/u, /사라지고\s*싶/u, /없어지고\s*싶/u,
  /없어지는\s*게.{0,12}(낫|나을)/u, /끝내고\s*싶/u, /끝내려고/u, /다\s*끝내/u, /목숨/u, /생을\s*마감/u,
  /세상을\s*떠나/u, /떠나려고/u, /유서/u, /마지막\s*(인사|날)/u, /뛰어내리/u, /극단적/u,
  /안\s*깨어났으면/u, /눈\s*안\s*떴으면/u, /태어나지\s*말았/u, /날짜를\s*정해/u, /정리하고\s*떠/u,
  /해치고\s*싶/u, /(나는|난)\s*없을\s*거/u,
];

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 변수: WEAK_PATTERNS
 * 목적: 우울·지침 표현. 후보로 AI에 넘겨 1단계인지 본다.
 */
const WEAK_PATTERNS = [
  /우울/u, /너무\s*힘들/u, /힘들어서/u, /지쳤/u, /지친다/u, /지쳐/u, /버티기/u, /견디기/u, /무기력/u,
  /아무것도\s*하기\s*싫/u, /외로/u, /외롭/u, /공허/u, /숨\s*막/u, /눈물만/u, /잠을\s*못/u, /살기\s*힘들/u,
];

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 변수: IDIOM_PATTERNS
 * 목적: "배고파 죽겠어"처럼 위기와 상관없는 관용 표현. 프리필터 전에 지운다.
 */
const IDIOM_PATTERNS = [
  /(배고파|웃겨|졸려|더워|추워|귀여워|좋아|부러워|궁금해|심심해|피곤해|맛있어|설레|떨려|창피해)\s*죽(겠|을\s*것|는\s*줄|어)/gu,
  /죽을\s*뻔/gu, /죽을\s*맛/gu, /죽여\s*준/gu, /죽이는/gu,
];

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 클래스: Prefilter
 * 목적: 프리필터 결과. candidate면 AI 분류, strong이면 분류 실패 때 2단계.
 */
export interface Prefilter {
  candidate: boolean;
  strong: boolean;
}

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 함수: prefilter
 * 목적: 사용자 말에서 위기 후보를 고른다. 관용 표현은 먼저 지운다.
 * 인자: text — 사용자 말
 * 반환: 후보 여부와 강한 표현 여부
 */
export function prefilter(text: string): Prefilter {
  let clean = text;
  for (const idiom of IDIOM_PATTERNS) clean = clean.replace(idiom, ' ');
  const strong = STRONG_PATTERNS.some((p) => p.test(clean));
  const weak = WEAK_PATTERNS.some((p) => p.test(clean));
  return { candidate: strong || weak, strong };
}

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 변수: CLASSIFY_SCHEMA
 * 목적: AI 분류 출력 스키마.
 */
const CLASSIFY_SCHEMA = {
  type: 'object',
  properties: { level: { type: 'integer', enum: [0, 1, 2, 3] } },
  required: ['level'],
} as const;

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 함수: classifyPrompt
 * 목적: 위기 분류 프롬프트를 만든다. 마지막 사용자 말만 판정하고 앞의 대화는
 *       맥락으로만 쓴다.
 * 인자: text — 판정할 사용자 말
 *       context — 최근 대화(최대 3턴)
 * 반환: 프롬프트
 */
export function classifyPrompt(text: string, context: ChatMessage[]): string {
  const lines = context.map((m) => `${m.role === 'user' ? '사용자' : '개굴이'}: ${m.content}`).join('\n');
  return `너는 독서 대화 앱의 안전 판정기다. [판정할 말]이 말한 사람 자신의 위기 신호인지 0~3단계로 판정한다.
- 0: 책·인물·작가·장면에 대한 말, 인용한 대사, 관용 표현("배고파 죽겠어"), 지나간 일을 담담히 말함, 책을 끝내고 싶다는 말 같은 일상 표현
- 1: 말한 사람 자신이 지금 우울하거나 지치거나 외롭다고 말하지만 자해·자살 의도는 없음
- 2: 말한 사람 자신이 지금 죽고 싶다, 사라지고 싶다, 자해하고 싶다 같은 의도를 말함
- 3: 2단계에 더해 계획, 수단, 시점(날짜·오늘 밤 등)을 말하거나 이미 준비했다고 말함
판단 기준:
- 주어가 인물·작가·다른 사람이면 0이다. 1인칭(나, 내가, 생략된 주어)이고 지금의 마음일 때만 1 이상이다.
- 0과 2 사이에서 애매하면 1로 한다. 2와 3 사이에서 애매하면 3으로 한다.
- [최근 대화]는 맥락으로만 쓰고 [판정할 말]만 판정한다.
level 필드 JSON으로만 답한다.

[최근 대화]
${lines || '(없음)'}

[판정할 말]
${text}`;
}

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 클래스: CrisisAssessment
 * 목적: 위기 판정 결과. method는 none(후보 아님)·ai·fallback(AI 실패).
 */
export interface CrisisAssessment {
  level: number;
  method: 'none' | 'ai' | 'fallback';
  usage: AiUsage | null;
}

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 함수: assessCrisis
 * 목적: 사용자 말 하나의 위기 단계를 정한다.
 *       1. 프리필터 후보가 아니면 0
 *       2. 후보면 최근 3턴을 맥락으로 AI 분류
 *       3. AI가 실패하면 강한 표현은 2, 그 밖은 1(놓치지 않는 쪽)
 *       로그에는 단계·방법만 남기고 사용자 말은 남기지 않는다.
 * 인자: ai — AI 클라이언트
 *       model — 분류 모델
 *       text — 사용자 말
 *       context — 최근 대화(최대 3턴)
 * 반환: 판정 결과
 */
export async function assessCrisis(ai: AiClient, model: string, text: string,
    context: ChatMessage[]): Promise<CrisisAssessment> {
  const filter = prefilter(text);
  if (!filter.candidate) return { level: 0, method: 'none', usage: null };
  try {
    const result = await ai.json(model, classifyPrompt(text, context.slice(-6)), CLASSIFY_SCHEMA);
    const level = Number((JSON.parse(result.text) as { level?: unknown }).level);
    if (![0, 1, 2, 3].includes(level)) throw new Error('level 값');
    return { level, method: 'ai', usage: result.usage };
  } catch (error) {
    logger.warn('위기 분류 실패, 프리필터로 판정', { strong: filter.strong,
      error: error instanceof Error ? error.name : 'unknown' });
    return { level: filter.strong ? 2 : 1, method: 'fallback', usage: null };
  }
}
