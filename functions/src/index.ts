import { initializeApp } from 'firebase-admin/app';
import { setGlobalOptions } from 'firebase-functions/v2';
import { MAX_INSTANCES, REGION } from './core/limits';

/**
 * 작성: 2026-11-29 16:57 · 박건준
 * 수정: 2026-12-09 19:27 · 박건준
 * 목적: 개굴책방 Cloud Functions 진입점. 전역 옵션(서울 리전, 인스턴스 상한)을
 *       정하고 Admin SDK를 한 번만 초기화한 뒤 함수들을 내보낸다.
 *       - 모든 callable 함수는 `core/guarded_call.ts`의 `guardedCall`로 감싼다
 *       - 앱은 `lib/core/server/server_api.dart`를 거쳐서만 부른다
 */
setGlobalOptions({ region: REGION, maxInstances: MAX_INSTANCES });
initializeApp();

export { onBudgetAlert } from './guard/budget';
export { kakaoSearch } from './kakao/search';
export { createDossier } from './books/dossier';
export { requestDossier } from './books/dossier_request';
export { startSession, chatTurn, endSession } from './chat/callables';
export { indexMemorySession, indexMemoryDaily, indexMemoryBookCard, purgeMemory } from './memory/triggers';
export { buildCard } from './cards/callables';
export { recommend } from './recommend/callables';
export { kakaoSignIn, deleteAccount, kakaoUnlinkWebhook } from './auth/callables';
export { extractInsight, researchConsent } from './research/triggers';
export { reportReply } from './reports/report';
