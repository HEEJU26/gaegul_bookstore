import { getFirestore } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { vertexClient } from '../ai/gemini';
import { DOSSIER_MAX_INSTANCES, REGION } from '../core/limits';
import { readAiModels, readSettings } from '../core/params';
import { KAKAO_REST_API_KEY } from '../kakao/search';
import { createDossierFor, kakaoEdition } from './dossier';
import { lookupSeoji, NL_CERT_KEY } from './nl_seoji';

/**
 * 작성: 2026-11-30 19:16 · 박건준
 * 수정: 2026-12-02 08:20 · 박건준
 * 함수: requestDossier
 * 목적: 대화를 시작할 때 dossier가 없거나 실패했으면 `startSession`이
 *       `dossierRequests/{isbn}` 문서를 만든다. 이 트리거가 그 문서로
 *       `createDossierFor`를 부르고(중복·한도·kill switch 처리는 같다) 요청
 *       문서를 지운다. 대화 시작은 dossier를 기다리지 않는다.
 *       - 요청 문서: uid(한도를 셀 사용자), title·author(서재 제목·저자)
 *       - `dossierRequests`는 서버 전용 경로다(규칙의 "그 밖 거부")
 *       - v4(12d): 예전 판(v3 이하) dossier도 다시 만든다. 카카오 판 정보로
 *         알아보기 검사를 확인한다
 * 근거: 기획 — 07단계 결정 "세션 시작 때 dossier가 없으면 다시 만들기 요청,
 *       기다리지 않고 비동기"
 */
export const requestDossier = onDocumentCreated({
  document: 'dossierRequests/{isbn}', region: REGION, maxInstances: DOSSIER_MAX_INSTANCES,
  retry: false, secrets: [NL_CERT_KEY, KAKAO_REST_API_KEY], timeoutSeconds: 300, memory: '512MiB',
}, async (event) => {
  const uid = event.data?.get('uid');
  const text = (value: unknown) => (typeof value === 'string' ? value.trim().slice(0, 500) : '');
  const title = text(event.data?.get('title'));
  let result = 'skipped';
  if (typeof uid === 'string' && uid) {
    const key = NL_CERT_KEY.value();
    result = await createDossierFor(event.params.isbn, uid, {
      ai: vertexClient(),
      shelf: title ? { title, author: text(event.data?.get('author')) } : null,
      seoji: (isbn) => lookupSeoji(isbn, key),
      edition: (isbn) => kakaoEdition(isbn),
      models: readAiModels(),
      now: () => Date.now(),
      dailyLimit: readSettings().dailyLimit,
    });
  }
  await getFirestore().doc(`dossierRequests/${event.params.isbn}`).delete();
  logger.info('requestDossier', { result, isbnPrefix: event.params.isbn.slice(0, 3) });
});
