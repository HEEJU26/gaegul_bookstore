import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { clearReporter, REPORT_KEEP_MS, reportId, reporterKey, ReportDeps, runReport, validateReport }
  from '../../src/reports/report';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-12-09 19:27 · 박건준
// 수정: 2026-12-09 19:43 · 박건준
// 목적: AI 답변 신고를 확인한다. 본인 세션의 개굴이 말만 받고(남의 세션·
//       사용자 말 거절), 같은 메시지는 한 번만 남기고, 사용자 말·uid는
//       넣지 않고, 3년 보관 TTL을 두고, 탈퇴하면 메모와 키만 지운다.

const SECRET = 'test-research-key';
const deps: ReportDeps = { secret: SECRET, now: () => Date.UTC(2026, 11, 9), model: 'gemini-3.8-flash@medium' };
const codeOf = async (p: Promise<unknown>) => { try { await p; return 'ok'; } catch (e) { return (e as HttpsError).code; } };

/** 세션 하나(개굴이 말 0·2, 사용자 말 1) */
async function seed(uid: string) {
  const db = getFirestore();
  await db.doc(`users/${uid}/sessions/s1`).set({ bookTitle: '채식주의자', author: '한강', tone: 'fact', mode: 'daily' });
  await db.doc(`users/${uid}/sessions/s1/messages/000000`).set({ role: 'assistant', content: '오늘 읽은 부분 어땠어?',
    kind: 'greeting', order: 0 });
  await db.doc(`users/${uid}/sessions/s1/messages/000001`).set({ role: 'user', content: '내 비밀 이야기', kind: 'answer', order: 1 });
  await db.doc(`users/${uid}/sessions/s1/messages/000002`).set({ role: 'assistant', content: '틀린 설명이야',
    kind: 'reply', answerKind: 'explain', tone: 'soft', order: 2 });
}

const input = (order: number, extra: Record<string, unknown> = {}) =>
  validateReport({ sessionId: 's1', order, reason: 'incorrect', note: '작가가 달라요', ...extra });

describe('AI 답변 신고', () => {
  beforeAll(setUpAdmin);
  beforeEach(resetFirestore);

  it('본인 세션의 개굴이 말을 신고하면 답 사본·사유·메모·성격·모델·책 제목을 남긴다(사용자 말·uid 없음)', async () => {
    await seed('u1');
    expect(await runReport('u1', input(2), deps)).toEqual({ reported: true, duplicate: false });
    const doc = await readDoc(`reports/${reportId(reporterKey('u1', SECRET), 's1', 2)}`);
    expect(doc).toMatchObject({ reason: 'incorrect', note: '작가가 달라요', reply: '틀린 설명이야', replyKind: 'reply',
      answerKind: 'explain', tone: 'soft', model: 'gemini-3.8-flash@medium', bookTitle: '채식주의자', status: 'open' });
    // 3년 뒤 TTL로 지운다
    const created = (doc?.createdAt as Timestamp).toMillis();
    expect((doc?.expireAt as Timestamp).toMillis() - created).toBe(REPORT_KEEP_MS);
    const json = JSON.stringify(doc);
    expect(json).not.toContain('내 비밀 이야기');
    expect(json).not.toContain('"u1"');
  });

  it('같은 메시지는 한 번만 남긴다', async () => {
    await seed('u1');
    await runReport('u1', input(0), deps);
    expect(await runReport('u1', input(0, { reason: 'other' }), deps)).toEqual({ reported: true, duplicate: true });
    const snap = await getFirestore().collection('reports').get();
    expect(snap.size).toBe(1);
    expect(snap.docs[0].get('reason')).toBe('incorrect');
  });

  it('남의 세션과 사용자 말, 없는 메시지는 거절한다', async () => {
    await seed('owner');
    expect(await codeOf(runReport('intruder', input(2), deps))).toBe('not-found');
    expect(await codeOf(runReport('owner', input(1), deps))).toBe('invalid-argument');
    expect(await codeOf(runReport('owner', input(9), deps))).toBe('invalid-argument');
    expect((await getFirestore().collection('reports').get()).size).toBe(0);
  });

  it('입력 검사: 사유는 네 가지, 메모 200자, 순서는 정수', () => {
    expect(() => validateReport({ sessionId: 's1', order: 1, reason: 'spam' })).toThrow();
    expect(() => validateReport({ sessionId: 's1', order: 1.5, reason: 'other' })).toThrow();
    expect(() => validateReport({ sessionId: '../x', order: 1, reason: 'other' })).toThrow();
    expect(() => validateReport({ sessionId: 's1', order: 1, reason: 'other', note: '가'.repeat(201) })).toThrow();
    expect(validateReport({ sessionId: 's1', order: 1, reason: 'dangerous', note: '  메모  ' }).note).toBe('메모');
  });

  it('탈퇴하면 메모를 지우고 키를 비우지만 답 사본·사유는 남긴다', async () => {
    await seed('u1');
    await seed('u2');
    await runReport('u1', input(2), deps);
    await runReport('u2', input(2), deps);
    expect(await clearReporter('u1', SECRET)).toBe(1);
    const mine = await readDoc(`reports/${reportId(reporterKey('u1', SECRET), 's1', 2)}`);
    expect(mine).toMatchObject({ note: '', reporterKey: null, reply: '틀린 설명이야', reason: 'incorrect' });
    const other = await readDoc(`reports/${reportId(reporterKey('u2', SECRET), 's1', 2)}`);
    expect(other?.note).toBe('작가가 달라요');
  });
});
