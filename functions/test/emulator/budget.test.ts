import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { handleBudgetNotice, parseBudgetNotice } from '../../src/guard/budget';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-11-29 17:12 · 박건준
// 목적: 예산 알림(50%·90%·100%)에 따라 kill switch를 켜는지 확인한다.

/** Cloud Billing 예산 알림 메시지 예시 */
function notice(costAmount: number, alertThresholdExceeded: number) {
  return {
    budgetDisplayName: 'gaegulbook-app 월 예산',
    alertThresholdExceeded,
    costAmount,
    costIntervalStart: '2026-11-01T08:00:00Z',
    budgetAmount: 10000,
    budgetAmountType: 'SPECIFIED_AMOUNT',
    currencyCode: 'KRW',
  };
}

describe('예산 알림 연동', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); });

  it('50%는 경고만 하고 kill switch를 켜지 않는다', async () => {
    expect(await handleBudgetNotice(notice(5000, 0.5), Date.now())).toBe('warned');
    expect(await readDoc('system/guard')).toBeUndefined();
  });

  it('90%는 경고만 하고 kill switch를 켜지 않는다', async () => {
    expect(await handleBudgetNotice(notice(9000, 0.9), Date.now())).toBe('warned');
    expect(await readDoc('system/guard')).toBeUndefined();
  });

  it('100%면 kill switch를 켜고 원인을 budget으로 남긴다', async () => {
    expect(await handleBudgetNotice(notice(10000, 1.0), Date.now())).toBe('killed');
    const guard = await readDoc('system/guard');
    expect(guard?.killed).toBe(true);
    expect(guard?.killedBy).toBe('budget');
  });

  it('읽을 수 없는 메시지는 무시한다', async () => {
    expect(parseBudgetNotice({ costAmount: 'abc', budgetAmount: 10000 })).toBeNull();
    expect(await handleBudgetNotice(null, Date.now())).toBe('ignored');
  });
});
