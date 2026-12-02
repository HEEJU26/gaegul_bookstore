import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { MESSAGES } from './errors';
import { PENDING_STALE_MS, REQUEST_TTL_MS } from './limits';
import { requestDoc } from './paths';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 클래스: DedupeStart
 * 목적: 중복 요청 확인 결과. `cached`가 있으면 처리하지 않고 그 값을 돌려준다.
 */
export interface DedupeStart {
  cached?: { result: unknown };
}

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: startRequest
 * 목적: 같은 요청 id를 이미 처리했는지 트랜잭션으로 확인하고, 처음이면 처리
 *       중 표시를 남긴다.
 *       - 끝난 결과가 있으면 그 결과를 돌려준다
 *       - 처리 중 표시가 있으면 `aborted`로 거절한다(10분이 지난 표시는
 *         함수가 중간에 죽은 것으로 보고 새로 처리한다)
 *       - 문서에는 `expireAt`(24시간 뒤)을 넣어 TTL 정책으로 지운다
 * 인자: uid — 사용자 id
 *       requestId — 요청 id
 *       now — 지금 시각(밀리초)
 * 반환: 확인 결과
 */
export async function startRequest(uid: string, requestId: string, now: number): Promise<DedupeStart> {
  const db = getFirestore();
  const ref = db.doc(requestDoc(uid, requestId));
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (snap.exists) {
      if (snap.get('status') === 'done') return { cached: { result: snap.get('result') ?? null } };
      const startedAt = snap.get('startedAt');
      if (typeof startedAt === 'number' && now - startedAt < PENDING_STALE_MS) {
        throw new HttpsError('aborted', MESSAGES.inProgress);
      }
    }
    tx.set(ref, { status: 'pending', startedAt: now, expireAt: Timestamp.fromMillis(now + REQUEST_TTL_MS) });
    return {};
  });
}

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: finishRequest
 * 목적: 처리 결과를 저장한다. 같은 요청 id로 다시 부르면 이 값을 돌려준다.
 * 인자: uid — 사용자 id
 *       requestId — 요청 id
 *       result — 앱에 돌려준 결과(JSON 값)
 *       now — 지금 시각(밀리초)
 */
export async function finishRequest(uid: string, requestId: string, result: unknown, now: number): Promise<void> {
  await getFirestore().doc(requestDoc(uid, requestId)).set({
    status: 'done', result: result ?? null, finishedAt: now,
    expireAt: Timestamp.fromMillis(now + REQUEST_TTL_MS),
  });
}

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: abandonRequest
 * 목적: 처리에 실패하면 처리 중 표시를 지워 같은 요청 id로 다시 시도할 수
 *       있게 한다.
 * 인자: uid — 사용자 id
 *       requestId — 요청 id
 */
export async function abandonRequest(uid: string, requestId: string): Promise<void> {
  await getFirestore().doc(requestDoc(uid, requestId)).delete();
}
