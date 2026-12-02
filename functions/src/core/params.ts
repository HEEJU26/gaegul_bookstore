import { defineBoolean, defineInt, defineString } from 'firebase-functions/params';
import { DEFAULT_DAILY_CALL_LIMIT } from './limits';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 변수: DAILY_CALL_LIMIT, ENFORCE_APP_CHECK
 * 목적: 배포 때 정하는 매개변수. 값은 `functions/.env`에 두고, 바꾸면 다시
 *       배포한다.
 *       - DAILY_CALL_LIMIT: 하루(한국 시간) 전체 호출 수가 이 값을 넘으면
 *         kill switch를 켠다
 *       - ENFORCE_APP_CHECK: true면 App Check 토큰이 없는 호출을 거절한다.
 *         false면 경고 로그만 남기고 통과시킨다
 * 근거: 기획 — 05단계 결정. App Check는 디버그 토큰·출시 provider 등록 뒤
 *       사람이 켠다(04 보고서 6-2)
 */
export const DAILY_CALL_LIMIT = defineInt('DAILY_CALL_LIMIT', { default: DEFAULT_DAILY_CALL_LIMIT });
export const ENFORCE_APP_CHECK = defineBoolean('ENFORCE_APP_CHECK', { default: false });

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 클래스: GuardSettings
 * 목적: 안전장치가 실행 중에 읽는 설정 값.
 */
export interface GuardSettings {
  dailyLimit: number;
  enforceAppCheck: boolean;
}

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: readSettings
 * 목적: 매개변수 값을 읽는다. 값이 없으면(테스트 등) 기본값을 쓴다.
 * 반환: 안전장치 설정
 */
export function readSettings(): GuardSettings {
  return {
    dailyLimit: process.env.DAILY_CALL_LIMIT ? DAILY_CALL_LIMIT.value() : DEFAULT_DAILY_CALL_LIMIT,
    enforceAppCheck: process.env.ENFORCE_APP_CHECK ? ENFORCE_APP_CHECK.value() : false,
  };
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 수정: 2026-12-02 09:23 · 박건준
 * 변수: AI_MODEL_DOSSIER, AI_MODEL_EMBEDDING
 * 목적: 서버 AI 모델 이름(배포 매개변수, `functions/.env`). dossier는
 *       `gemini-3.8-flash@high`(생각 높음), 임베딩은 `gemini-embedding-001`이
 *       기본이다. 값 꼴은 "모델@생각수준"(`parseModelSpec`).
 * 근거: 기획 — 06단계 결정 "모델명은 배포 매개변수", 12d 결정 "dossier는
 *       3.8-flash 생각 높음"
 */
export const AI_MODEL_DOSSIER = defineString('AI_MODEL_DOSSIER', { default: 'gemini-3.8-flash@high' });
export const AI_MODEL_EMBEDDING = defineString('AI_MODEL_EMBEDDING', { default: 'gemini-embedding-001' });

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 함수: readAiModels
 * 목적: 서버 AI 모델 이름을 읽는다. 값이 없으면(테스트 등) 기본값을 쓴다.
 * 반환: 생성 모델과 임베딩 모델 이름
 */
export function readAiModels(): { dossier: string; embedding: string } {
  return {
    dossier: process.env.AI_MODEL_DOSSIER ? AI_MODEL_DOSSIER.value() : 'gemini-3.8-flash@high',
    embedding: process.env.AI_MODEL_EMBEDDING ? AI_MODEL_EMBEDDING.value() : 'gemini-embedding-001',
  };
}

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 09:23 · 박건준
 * 변수: AI_MODEL_CHAT, AI_MODEL_CRISIS
 * 목적: 대화 모델과 위기 분류 모델 이름(배포 매개변수, `functions/.env`).
 *       대화는 `gemini-3.8-flash@medium`, 위기는 `gemini-3.5-flash-lite`가
 *       기본이다.
 * 근거: 기획 — 07단계 결정 "모델은 배포 매개변수로". 12d 평가(요점 포함률
 *       생각 낮음 71.4%·중간 76.1%, 턴당 약 ₩23)로 대화는 생각 중간
 */
export const AI_MODEL_CHAT = defineString('AI_MODEL_CHAT', { default: 'gemini-3.8-flash@medium' });
export const AI_MODEL_CRISIS = defineString('AI_MODEL_CRISIS', { default: 'gemini-3.5-flash-lite' });

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 함수: readChatModels
 * 목적: 대화·위기 분류 모델 이름을 읽는다. 값이 없으면(테스트 등) 기본값.
 * 반환: 대화 모델과 위기 분류 모델 이름
 */
export function readChatModels(): { chat: string; crisis: string } {
  return {
    chat: process.env.AI_MODEL_CHAT ? AI_MODEL_CHAT.value() : 'gemini-3.8-flash@medium',
    crisis: process.env.AI_MODEL_CRISIS ? AI_MODEL_CRISIS.value() : 'gemini-3.5-flash-lite',
  };
}

/**
 * 작성: 2026-12-01 02:16 · 박건준
 * 수정: 2026-12-02 09:23 · 박건준
 * 변수: AI_MODEL_CARD
 * 목적: 이야기 카드(하루 카드·책 카드) 모델 이름(배포 매개변수).
 * 근거: 기획 — 09단계 결정 "모델 매개변수: AI_MODEL_CARD", 12d 결정 "카드는
 *       gemini-3.8-flash(생각 낮음)"
 */
export const AI_MODEL_CARD = defineString('AI_MODEL_CARD', { default: 'gemini-3.8-flash' });

/**
 * 작성: 2026-12-01 02:16 · 박건준
 * 함수: readCardModel
 * 목적: 카드 모델 이름을 읽는다. 값이 없으면(테스트 등) 기본값.
 */
export function readCardModel(): string {
  return process.env.AI_MODEL_CARD ? AI_MODEL_CARD.value() : 'gemini-3.8-flash';
}

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 수정: 2026-12-02 09:23 · 박건준
 * 변수: AI_MODEL_RECOMMEND
 * 목적: 책 추천(취향 저격·AI 도서 레시피) 모델 이름(배포 매개변수).
 * 근거: 기획 — 11단계 결정 "모델 매개변수: AI_MODEL_RECOMMEND", 12d 결정
 *       "추천·레시피는 gemini-3.8-flash(생각 낮음)"
 */
export const AI_MODEL_RECOMMEND = defineString('AI_MODEL_RECOMMEND', { default: 'gemini-3.8-flash' });

/**
 * 작성: 2026-12-01 15:15 · 박건준
 * 함수: readRecommendModel
 * 목적: 추천 모델 이름을 읽는다. 값이 없으면(테스트 등) 기본값.
 */
export function readRecommendModel(): string {
  return process.env.AI_MODEL_RECOMMEND ? AI_MODEL_RECOMMEND.value() : 'gemini-3.8-flash';
}
