import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { MESSAGES } from './errors';
import { RATE_WINDOW_MS } from './limits';
import { rateLimitDoc } from './paths';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 수정: 2026-12-02 00:09 · 박건준
 * 함수: consumeRateLimit
 * 목적: 계정의 함수별 1분 창 호출 수를 트랜잭션으로 하나 늘린다.
 *       - 창은 그 창의 첫 호출 시각부터 1분이다. 지나면 새 창을 연다
 *       - 상한에 닿았으면 늘리지 않고 거절한다
 *       - 문서 모양: `rateLimits/{uid}` = { 함수 이름: { windowStart, count } }
 *       - expireAfterMs를 주면 `expireAt`(마지막 호출 + 그 시간)을 함께 쓴다.
 *         Firestore TTL이 그 시각 뒤에 문서를 지운다(로그인 전 IP 문서용.
 *         사용자 문서에는 쓰지 않는다)
 * 인자: uid — 사용자 id(로그인 전 함수는 `ip_{IP 해시}`)
 *       name — 함수 이름
 *       limit — 1분 창 상한
 *       now — 지금 시각(밀리초)
 *       expireAfterMs — 문서를 지워도 되는 때까지의 시간. 없으면 지우지 않는다
 * 반환: 없음. 상한을 넘으면 `resource-exhausted`
 */
export async function consumeRateLimit(uid: string, name: string, limit: number, now: number,
    expireAfterMs?: number): Promise<void> {
  const db = getFirestore();
  const ref = db.doc(rateLimitDoc(uid));
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const current = snap.get(name) as { windowStart?: number; count?: number } | undefined;
    const fresh = !current || typeof current.windowStart !== 'number' || now - current.windowStart >= RATE_WINDOW_MS;
    const count = fresh ? 0 : (current.count ?? 0);
    if (count >= limit) throw new HttpsError('resource-exhausted', MESSAGES.rateLimited);
    tx.set(ref, { [name]: { windowStart: fresh ? now : current!.windowStart, count: count + 1 },
      ...(expireAfterMs ? { expireAt: Timestamp.fromMillis(now + expireAfterMs) } : {}) }, { merge: true });
  });
}
