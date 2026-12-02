import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { kill } from './kill_switch';
import { kstDateKey, usageDoc } from './paths';

/**
 * 작성: 2026-11-29 16:58 · 박건준
 * 함수: recordUsage
 * 목적: 그날(한국 시간) 전체 호출 수와 함수별 호출 수를 하나 늘린다.
 *       전체 수가 일일 임계치를 넘으면 그 자리에서 kill switch를 켠다
 *       (`killedBy: daily`).
 * 인자: name — 함수 이름
 *       dailyLimit — 하루 전체 호출 임계치
 *       now — 지금 시각(밀리초)
 * 반환: 늘린 뒤의 전체 호출 수
 */
export async function recordUsage(name: string, dailyLimit: number, now: number): Promise<number> {
  const db = getFirestore();
  const dateKey = kstDateKey(now);
  const ref = db.doc(usageDoc(dateKey));
  const total = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const next = (Number(snap.get('total')) || 0) + 1;
    tx.set(ref, { total: next, [name]: FieldValue.increment(1), date: dateKey, updatedAt: now }, { merge: true });
    return next;
  });
  if (total > dailyLimit) {
    await kill('daily', `하루 전체 호출 ${total}회가 임계치 ${dailyLimit}회를 넘었다(${dateKey})`, now);
  }
  return total;
}
