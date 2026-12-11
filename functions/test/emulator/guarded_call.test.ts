import { getFirestore } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { GuardDeps, GuardRequest, runGuarded } from '../../src/core/guarded_call';
import { RATE_LIMITS } from '../../src/core/limits';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-29 17:05 · 박건준
// 목적: 공통 안전장치(guardedCall)의 처리 순서와 거절 조건을 확인한다.

const REQUEST_ID = '0b9e7c1a-3f2d-4c5e-9a8b-7d6c5b4a3f21';
const UID = 'user-123456789';

/** 시계를 손으로 움직이는 테스트용 의존성 */
function deps(options: { dailyLimit?: number; enforceAppCheck?: boolean } = {}) {
  let now = Date.UTC(2026, 10, 29, 3, 0, 0);
  const value: GuardDeps & { advance: (ms: number) => void } = {
    now: () => now,
    settings: () => ({
      dailyLimit: options.dailyLimit ?? 5000,
      enforceAppCheck: options.enforceAppCheck ?? false,
    }),
    advance: (ms) => { now += ms; },
  };
  return value;
}

/** 요청 하나를 만든다 */
function request(data: Record<string, unknown>, { uid = UID, app = true } = {}): GuardRequest {
  return {
    auth: uid ? ({ uid, token: {} } as unknown as GuardRequest['auth']) : undefined,
    app: app ? ({ appId: 'test-app', token: {} } as unknown as GuardRequest['app']) : undefined,
    data,
  };
}

/** 오류 코드를 꺼낸다 */
async function codeOf(promise: Promise<unknown>): Promise<string> {
  try {
    await promise;
    return 'ok';
  } catch (error) {
    return error instanceof HttpsError ? error.code : 'not-https-error';
  }
}

const echo = {
  rateLimit: RATE_LIMITS.ai,
  validate: (data: Record<string, unknown>) => ({ text: String(data.text ?? '') }),
};

describe('guardedCall 공통 안전장치', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); });

  it('로그인하지 않은 호출은 unauthenticated로 거절한다', async () => {
    const code = await codeOf(runGuarded('echo', echo, async () => 'x',
      request({ requestId: REQUEST_ID }, { uid: '' }), deps()));
    expect(code).toBe('unauthenticated');
  });

  it('requestId가 UUID가 아니면 invalid-argument로 거절한다', async () => {
    const code = await codeOf(runGuarded('echo', echo, async () => 'x', request({ requestId: 'abc' }), deps()));
    expect(code).toBe('invalid-argument');
  });

  it('kill switch가 켜져 있으면 unavailable로 거절하고 처리하지 않는다', async () => {
    await getFirestore().doc('system/guard').set({ killed: true, killedBy: 'manual' });
    let called = 0;
    const code = await codeOf(runGuarded('echo', echo, async () => { called++; return 'x'; },
      request({ requestId: REQUEST_ID }), deps()));
    expect(code).toBe('unavailable');
    expect(called).toBe(0);
  });

  it('system/guard 문서가 없으면 kill switch가 꺼진 것으로 본다', async () => {
    await expect(runGuarded('echo', echo, async () => 'x', request({ requestId: REQUEST_ID }), deps()))
      .resolves.toBe('x');
  });

  it('1분 창에서 21번째 호출은 거절하고 다음 창에서 다시 허용한다', async () => {
    const clock = deps();
    const options = { ...echo, dedupe: false };
    for (let i = 0; i < RATE_LIMITS.ai; i++) {
      await runGuarded('echo', options, async () => i, request({ requestId: REQUEST_ID }), clock);
    }
    expect(await codeOf(runGuarded('echo', options, async () => 0,
      request({ requestId: REQUEST_ID }), clock))).toBe('resource-exhausted');
    clock.advance(60_000);
    await expect(runGuarded('echo', options, async () => 'again', request({ requestId: REQUEST_ID }), clock))
      .resolves.toBe('again');
  });

  it('같은 requestId는 처리를 다시 하지 않고 같은 결과를 돌려준다', async () => {
    const clock = deps();
    let called = 0;
    const handler = async () => ({ answer: ++called });
    const first = await runGuarded('echo', echo, handler, request({ requestId: REQUEST_ID }), clock);
    const second = await runGuarded('echo', echo, handler, request({ requestId: REQUEST_ID }), clock);
    expect(second).toEqual(first);
    expect(called).toBe(1);
    const saved = await readDoc(`requests/${UID}_${REQUEST_ID}`);
    expect(saved?.status).toBe('done');
    expect(saved?.expireAt.toMillis()).toBe(clock.now() + 24 * 60 * 60_000);
  });

  it('같은 requestId가 처리 중이면 aborted로 거절한다', async () => {
    const clock = deps();
    await getFirestore().doc(`requests/${UID}_${REQUEST_ID}`).set({ status: 'pending', startedAt: clock.now() });
    expect(await codeOf(runGuarded('echo', echo, async () => 'x',
      request({ requestId: REQUEST_ID }), clock))).toBe('aborted');
  });

  it('처리에 실패하면 처리 중 표시를 지워 같은 requestId로 다시 시도할 수 있다', async () => {
    const clock = deps();
    const failed = await codeOf(runGuarded('echo', echo, async () => {
      throw new HttpsError('unavailable', '잠깐 실패');
    }, request({ requestId: REQUEST_ID }), clock));
    expect(failed).toBe('unavailable');
    await expect(runGuarded('echo', echo, async () => 'retry', request({ requestId: REQUEST_ID }), clock))
      .resolves.toBe('retry');
  });

  it('dedupe를 끈 함수는 결과를 저장하지 않는다', async () => {
    await runGuarded('echo', { ...echo, dedupe: false }, async () => 'x', request({ requestId: REQUEST_ID }), deps());
    expect(await readDoc(`requests/${UID}_${REQUEST_ID}`)).toBeUndefined();
  });

  it('일일 전체 호출이 임계치를 넘으면 kill switch를 켜고 다음 호출을 거절한다', async () => {
    const clock = deps({ dailyLimit: 2 });
    const options = { ...echo, dedupe: false };
    for (let i = 0; i < 3; i++) {
      await runGuarded('echo', options, async () => i, request({ requestId: REQUEST_ID }), clock);
    }
    const guard = await readDoc('system/guard');
    expect(guard?.killed).toBe(true);
    expect(guard?.killedBy).toBe('daily');
    const usage = await readDoc('system/usage_20261129');
    expect(usage?.total).toBe(3);
    expect(usage?.echo).toBe(3);
    expect(await codeOf(runGuarded('echo', options, async () => 'x',
      request({ requestId: REQUEST_ID }), clock))).toBe('unavailable');
  });

  it('ENFORCE_APP_CHECK가 false면 App Check 토큰이 없어도 통과한다', async () => {
    await expect(runGuarded('echo', echo, async () => 'x',
      request({ requestId: REQUEST_ID }, { app: false }), deps({ enforceAppCheck: false }))).resolves.toBe('x');
  });

  it('ENFORCE_APP_CHECK가 true면 App Check 토큰이 없는 호출을 거절한다', async () => {
    expect(await codeOf(runGuarded('echo', echo, async () => 'x',
      request({ requestId: REQUEST_ID }, { app: false }), deps({ enforceAppCheck: true }))))
      .toBe('failed-precondition');
    await expect(runGuarded('echo', echo, async () => 'ok',
      request({ requestId: REQUEST_ID }), deps({ enforceAppCheck: true }))).resolves.toBe('ok');
  });

  it('예상하지 못한 오류는 내용을 숨기고 internal로 바꾼다', async () => {
    expect(await codeOf(runGuarded('echo', echo, async () => { throw new Error('숨길 내용'); },
      request({ requestId: REQUEST_ID }), deps()))).toBe('internal');
  });
});
