import { MEMORY_SEARCHES_PER_SESSION } from '../core/limits';
import { ChatMessage, canQuote, isMaterial, lastUserAsked, materialCounts, needsGentle, suggestFromCounts,
  CONTINUE_REQUEST, QUESTION_REQUEST } from './turn_rules';

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-11-30 21:31 · 박건준
 * 변수: QUESTION_TYPES
 * 목적: 질문 유형 7종. `knowledge`는 책 지식이 얼마나 필요한지다
 *       (none·low·high, 연결은 개인 기억). 연결은 `allowConnection`으로만
 *       켠다(기억 검색을 통과한 기억이 있을 때).
 * 근거: 기획 — 최종기획서 4-1 "질문 유형"
 */
export const QUESTION_TYPES = {
  emotion: { label: '감정·기억', example: '읽으면서 마음이 움직인 순간은?', knowledge: 'none' },
  character: { label: '인물', example: '가장 신경 쓰인 인물은?', knowledge: 'low' },
  scene: { label: '장면', example: '오늘 읽은 부분에서 기억나는 장면은?', knowledge: 'low' },
  symbol: { label: '상징·해석', example: '그 물건은 무슨 의미 같아?', knowledge: 'high' },
  intent: { label: '작가 의도', example: '작가는 왜 이렇게 썼을까?', knowledge: 'high' },
  change: { label: '생각 변화', example: '처음 생각이랑 지금 생각이 달라졌어?', knowledge: 'none' },
  connection: { label: '연결', example: '전에 읽은 책이랑 비슷한 느낌 없었어?', knowledge: 'memory' },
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
 * 수정: 2026-11-30 21:31 · 박건준
 * 클래스: TurnPlan
 * 목적: 이번 차례에 서버가 정한 진행 계획. 프롬프트와 답 검사에 쓴다.
 *       - connectionEligible: 연결 질문을 써도 되는 차례라 기억을 찾는다
 *       - connectionAllowed: 찾은 기억이 있어 이번에 연결 질문을 쓸 수 있다
 *       - connectionDenied: 사용자가 방금 연결 질문을 부정했다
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
  connectionEligible: boolean;
  connectionAllowed: boolean;
  connectionDenied: boolean;
}

/**
 * 작성: 2026-11-30 19:06 · 박건준
 * 수정: 2026-11-30 21:31 · 박건준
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
    if (type === 'connection') return false; // 기억이 있을 때만 allowConnection으로 켠다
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
 * 수정: 2026-11-30 21:53 · 박건준
 * 함수: planTurn
 * 목적: 대화와 세션 상태로 이번 차례 계획을 정한다.
 *       - 이야기 제안이 다른 것보다 먼저다. 바로 앞 답이 이미 권했으면 이번엔
 *         권하지 않는다(같은 권유 질문을 되풀이해 답 검사에 걸리지 않게)
 *       - 반대편 개굴이: 세션당 한 번, 사용자가 질문한 차례·위기 1단계 이상·
 *         쉬운 선택지 차례·이야기 제안 차례는 제외, 실제 감상 2개 이상이고
 *         마지막 말이 실제 감상일 때만 허락한다. 꺼낼지는 AI가 세 조건(사용자
 *         해석·근거·억지 아님)으로 정한다
 *       - 연결 질문(기억을 찾을 차례): 세션당 한 번, 3번째 턴부터(이미 2턴),
 *         실제 감상 2개 이상, 위기 0단계, 질문한 차례·쉬운 선택지·이야기 제안
 *         차례 제외, 마지막 말이 실제 감상, 세션의 기억 검색 3번 이하. 반대편을
 *         아직 쓰지 않았으면 감상 3개부터(감상 2개째 차례는 반대편에 먼저 준다)
 *       - 감상 수는 세션이 센 값(`materials`, `lastContinueAt`)이 있으면 그
 *         값을 쓴다(메시지를 전부 읽지 않으려고)
 * 인자: messages — 대화(마지막이 방금 사용자 말. 최근 일부만이어도 된다)
 *       session — 책 지식 수준, 쓴 질문 유형, 반대편·연결 사용 여부, 위기
 *       단계, 턴 수, 기억 검색 수, 센 감상 수, 연결 부정 여부
 * 반환: 진행 계획
 * 근거: 기획 — 최종기획서 4-1 "반대편 개굴이". 기존 앱은 근거와 상관없이
 *       반대편을 꼭 꺼냈지만(oppositeRequired) 기획대로 없앴다
 */
export function planTurn(messages: ChatMessage[], session: {
  mode: BookMode; usedQuestionTypes: string[]; counterpointUsed: boolean; crisisLevel: number;
  turnCount?: number; connectionUsed?: boolean; memorySearches?: number; materials?: number; lastContinueAt?: number;
  connectionDenied?: boolean;
}): TurnPlan {
  const counted = materialCounts(messages);
  const materials = session.materials ?? counted.materials;
  const lastContinueAt = session.lastContinueAt ?? counted.lastContinueAt;
  const last = messages[messages.length - 1];
  // 바로 앞 개굴이 답이 이미 이야기 만들기를 권했으면 이번에는 권하지 않는다
  const previous = [...messages.slice(0, -1)].reverse().find((m) => m.role === 'assistant');
  const suggestStory = suggestFromCounts(!!last && isMaterial(last), materials, lastContinueAt) && !previous?.suggestStory;
  const gentle = needsGentle(messages);
  const userAsked = lastUserAsked(messages);
  const counterpointAllowed = !session.counterpointUsed && !userAsked && !suggestStory && !gentle &&
    session.crisisLevel === 0 && materials >= 2 && !!last && isMaterial(last);
  const phase: TurnPlan['phase'] = suggestStory ? 'wrap' : last?.kind === 'topic' ? 'topic'
    : last?.content === QUESTION_REQUEST ? 'skip' : last?.content === CONTINUE_REQUEST ? 'continue'
    : gentle ? 'gentle' : 'explore';
  const { types, preferNewType } = allowedQuestionTypes(session.mode, session.usedQuestionTypes, materials,
    session.crisisLevel);
  const connectionEligible = !session.connectionUsed && !session.connectionDenied && session.crisisLevel === 0 &&
    (session.turnCount ?? 0) >= 2 && materials >= (session.counterpointUsed ? 2 : 3) && !userAsked && !suggestStory &&
    !gentle && !!last && isMaterial(last) && (session.memorySearches ?? 0) < MEMORY_SEARCHES_PER_SESSION;
  return { phase, materials, gentle, allowQuote: canQuote(messages), userAsked, counterpointAllowed, suggestStory,
    allowedTypes: types, preferNewType, connectionEligible, connectionAllowed: false,
    connectionDenied: !!session.connectionDenied };
}

/**
 * 작성: 2026-11-30 21:55 · 박건준
 * 함수: allowConnection
 * 목적: 기억 검색을 통과한 기억이 있으면 이번 차례에 연결 질문을 켠다. 이
 *       차례에는 반대편을 끈다(한 차례에 하나만).
 * 인자: plan — 진행 계획
 * 반환: 연결을 켠 계획
 * 근거: 기획 — 최종기획서 4-1 "연결: 세션당 1회(2~3턴 이후)"
 */
export function allowConnection(plan: TurnPlan): TurnPlan {
  return { ...plan, connectionAllowed: true, counterpointAllowed: false,
    allowedTypes: ['connection', ...plan.allowedTypes.filter((t) => t !== 'connection')] };
}
