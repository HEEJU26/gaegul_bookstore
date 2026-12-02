import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { GUARD_CACHE_MS } from './limits';
import { GUARD_DOC } from './paths';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 클래스: KilledBy
 * 목적: kill switch를 켠 원인. budget(예산 알림), daily(일일 임계치),
 *       manual(콘솔에서 사람이 켬).
 */
export type KilledBy = 'budget' | 'daily' | 'manual';

/** 인스턴스 메모리 캐시. `system/guard`를 30초마다 한 번만 읽는다 */
let cache: { killed: boolean; fetchedAt: number } | null = null;

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: isKilled
 * 목적: kill switch가 켜졌는지 읽는다. 문서가 없거나 `killed`가 true가
 *       아니면 꺼진 것으로 본다. 30초 동안은 메모리 값을 쓴다.
 * 인자: now — 지금 시각(밀리초)
 * 반환: 켜졌으면 true
 */
export async function isKilled(now: number): Promise<boolean> {
  if (cache && now - cache.fetchedAt < GUARD_CACHE_MS) return cache.killed;
  const snap = await getFirestore().doc(GUARD_DOC).get();
  const killed = snap.get('killed') === true;
  cache = { killed, fetchedAt: now };
  return killed;
}

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: kill
 * 목적: kill switch를 켠다. 이미 켜져 있으면 처음 켠 원인을 그대로 둔다.
 *       오류 수준 로그를 남긴다(로그 기반 메일 알림이 이 로그를 본다).
 * 인자: by — 켠 원인
 *       reason — 사람이 읽을 설명
 *       now — 지금 시각(밀리초)
 * 반환: 이번에 새로 켰으면 true
 */
export async function kill(by: KilledBy, reason: string, now: number): Promise<boolean> {
  const db = getFirestore();
  const ref = db.doc(GUARD_DOC);
  const turnedOn = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.get('killed') === true) return false;
    tx.set(ref, { killed: true, reason, killedBy: by, killedAt: FieldValue.serverTimestamp() }, { merge: true });
    return true;
  });
  cache = { killed: true, fetchedAt: now };
  if (turnedOn) logger.error('kill switch 켜짐', { killedBy: by, reason });
  return turnedOn;
}

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: resetKillSwitchCache
 * 목적: 메모리 캐시를 비운다. 테스트에서만 쓴다.
 */
export function resetKillSwitchCache(): void {
  cache = null;
}
