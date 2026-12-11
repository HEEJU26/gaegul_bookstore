import { getApps, initializeApp } from 'firebase-admin/app';
import { DocumentData, getFirestore } from 'firebase-admin/firestore';
import { resetKillSwitchCache } from '../../src/core/kill_switch';

// 작성: 2026-11-29 17:05 · 박건준
// 목적: 에뮬레이터 테스트 공통 준비. Admin SDK를 에뮬레이터 프로젝트로 한 번만
//       초기화하고, 테스트마다 Firestore와 kill switch 캐시를 비운다.

export const PROJECT_ID = 'demo-gaegulbook';

/** Admin SDK를 한 번만 초기화한다 */
export function setUpAdmin(): void {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error('Firestore 에뮬레이터 안에서 돌린다: npm test');
  }
  if (getApps().length === 0) initializeApp({ projectId: PROJECT_ID });
}

/** 에뮬레이터의 모든 문서를 지우고 kill switch 캐시를 비운다 */
export async function resetFirestore(): Promise<void> {
  resetKillSwitchCache();
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  const response = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' });
  if (!response.ok) throw new Error(`에뮬레이터 비우기 실패 ${response.status}`);
}

/** 서버 전용 문서를 읽는다 */
export async function readDoc(path: string): Promise<DocumentData | undefined> {
  return (await getFirestore().doc(path).get()).data();
}
