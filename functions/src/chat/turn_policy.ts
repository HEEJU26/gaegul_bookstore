import { ChatMessage, canQuote, isMaterial, lastUserAsked, needsGentle, shouldSuggestStory,
  CONTINUE_REQUEST, QUESTION_REQUEST } from './turn_rules';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 변수: QUESTION_TYPES
 * 목적: 질문 유형. 07단계는 6종이다("연결"은 08단계 개인 기억 RAG에서 켠다).
 *       `knowledge`는 책 지식이 얼마나 필요한지다(none·low·high).
 * 근거: 기획 — 최종기획서 4-1 "질문 유형"
 */
export const QUESTION_TYPES = {
  emotion: { label: '감정·기억', example: '읽으면서 마음이 움직인 순간은?', knowledge: 'none' },
  character: { label: '인물', example: '가장 신경 쓰인 인물은?', knowledge: 'low' },
  scene: { label: '장면', example: '오늘 읽은 부분에서 기억나는 장면은?', knowledge: 'low' },
  symbol: { label: '상징·해석', example: '그 물건은 무슨 의미 같아?', knowledge: 'high' },
  intent: { label: '작가 의도', example: '작가는 왜 이렇게 썼을까?', knowledge: 'high' },
  change: { label: '생각 변화', example: '처음 생각이랑 지금 생각이 달라졌어?', knowledge: 'none' },
} as const;

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: QuestionType
 * 목적: 질문 유형 이름.
 */
export type QuestionType = keyof typeof QUESTION_TYPES;

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: BookMode
 * 목적: 책 지식 수준. high(잘 앎), medium(조금 앎), title(제목 기반 모드).
 */
export type BookMode = 'high' | 'medium' | 'title';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 클래스: TurnPlan
 * 목적: 이번 차례에 서버가 정한 진행 계획. 프롬프트와 답 검사에 쓴다.
 */
export interface TurnPlan {
  phase: 'wrap' | 'topic' | 'skip' | 'continue' | 'gentle' | 'explore';
  materials: number;
  gentle: boolean;
  allowQuote: boolean;
  userAsked: boolean;
  counterpointAllowed: boolean;
  suggestStory: boolean;
  allowedTypes: QuestionType[];
  preferNewType: boolean;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: allowedQuestionTypes
 * 목적: 이번 차례에 쓸 수 있는 질문 유형을 고른다. 고르는 것은 AI가 사용자
 *       답을 보고 한다.
 *       - 책 지식: medium은 작가 의도 제외, 제목 기반 모드는 상징·해석·작가
 *         의도 제외
 *       - 위기 1단계 이상: 상징·해석·작가 의도 제외(해석 중지)
 *       - 바로 앞 질문 유형은 제외(같은 유형 연속 금지)
 *       - 감상 3개가 넘었는데 쓴 유형이 하나뿐이면 아직 안 쓴 유형만
 * 인자: mode — 책 지식 수준
 *       used — 이 세션에서 쓴 유형(순서대로)
 *       materials — 실제 감상 수
 *       crisisLevel — 이 세션의 위기 단계 최댓값
 * 반환: 허락된 유형과 새 유형을 써야 하는지
 * 근거: 기획 — 최종기획서 4-1 진행 규칙(동일 유형 연속 금지, 세션당 2~3개
 *       유형 이상, 확신도 낮으면 해석·작가 의도 피하기)
 */
export function allowedQuestionTypes(mode: BookMode, used: string[], materials: number,
    crisisLevel: number): { types: QuestionType[]; preferNewType: boolean } {
  let types = (Object.keys(QUESTION_TYPES) as QuestionType[]).filter((type) => {
    if (type === 'intent' && mode !== 'high') return false;
    if (type === 'symbol' && mode === 'title') return false;
    if ((type === 'symbol' || type === 'intent') && crisisLevel >= 1) return false;
    return true;
  });
  const last = used[used.length - 1];
  types = types.filter((type) => type !== last);
  const distinct = new Set(used);
  const preferNewType = materials >= 3 && distinct.size < 2;
  if (preferNewType) {
    const fresh = types.filter((type) => !distinct.has(type));
    if (fresh.length > 0) types = fresh;
  }
  return { types, preferNewType };
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 함수: planTurn
 * 목적: 대화와 세션 상태로 이번 차례 계획을 정한다.
 *       - 이야기 제안이 다른 것보다 먼저다
 *       - 반대편 개굴이: 세션당 한 번, 사용자가 질문한 차례·위기 1단계 이상·
 *         쉬운 선택지 차례·이야기 제안 차례는 제외, 실제 감상 2개 이상이고
 *         마지막 말이 실제 감상일 때만 허락한다. 꺼낼지는 AI가 세 조건(사용자
 *         해석·근거·억지 아님)으로 정한다
 * 인자: messages — 대화(마지막이 방금 사용자 말)
 *       session — 책 지식 수준, 쓴 질문 유형, 반대편 사용 여부, 위기 단계
 * 반환: 진행 계획
 * 근거: 기획 — 최종기획서 4-1 "반대편 개굴이". 기존 앱은 근거와 상관없이
 *       반대편을 꼭 꺼냈지만(oppositeRequired) 기획대로 없앴다
 */
export function planTurn(messages: ChatMessage[], session: {
  mode: BookMode; usedQuestionTypes: string[]; counterpointUsed: boolean; crisisLevel: number;
}): TurnPlan {
  const materials = messages.filter(isMaterial).length;
  const suggestStory = shouldSuggestStory(messages);
  const gentle = needsGentle(messages);
  const userAsked = lastUserAsked(messages);
  const last = messages[messages.length - 1];
  const counterpointAllowed = !session.counterpointUsed && !userAsked && !suggestStory && !gentle &&
    session.crisisLevel === 0 && materials >= 2 && !!last && isMaterial(last);
  const phase: TurnPlan['phase'] = suggestStory ? 'wrap' : last?.kind === 'topic' ? 'topic'
    : last?.content === QUESTION_REQUEST ? 'skip' : last?.content === CONTINUE_REQUEST ? 'continue'
    : gentle ? 'gentle' : 'explore';
  const { types, preferNewType } = allowedQuestionTypes(session.mode, session.usedQuestionTypes, materials,
    session.crisisLevel);
  return { phase, materials, gentle, allowQuote: canQuote(messages), userAsked, counterpointAllowed, suggestStory,
    allowedTypes: types, preferNewType };
}
