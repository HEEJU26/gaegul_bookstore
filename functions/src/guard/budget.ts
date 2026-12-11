import { logger } from 'firebase-functions/v2';
import { onMessagePublished } from 'firebase-functions/v2/pubsub';
import { kill } from '../core/kill_switch';

/**
 * 작성: 2026-11-29 17:12 · 박건준
 * 변수: BUDGET_TOPIC
 * 목적: Cloud Billing 예산 알림을 받는 Pub/Sub 토픽 이름. 콘솔의 예산 설정에서
 *       이 토픽을 연결한다(사람이 할 일).
 */
export const BUDGET_TOPIC = 'budget-alerts';

/**
 * 작성: 2026-11-29 17:12 · 박건준
 * 클래스: BudgetNotice
 * 목적: 예산 알림 메시지에서 읽는 값.
 */
export interface BudgetNotice {
  costAmount: number;
  budgetAmount: number;
  currencyCode: string;
}

/**
 * 작성: 2026-11-29 17:12 · 박건준
 * 함수: parseBudgetNotice
 * 목적: Cloud Billing 예산 알림 메시지(JSON)에서 비용과 예산을 읽는다.
 * 인자: message — 메시지 본문(JSON을 해석한 값)
 * 반환: 읽은 값. 비용·예산이 숫자가 아니거나 예산이 0 이하면 null
 * 근거: 표준 — Cloud Billing 예산 알림 메시지 형식(`costAmount`,
 *       `budgetAmount`, `currencyCode`)
 */
export function parseBudgetNotice(message: unknown): BudgetNotice | null {
  if (typeof message !== 'object' || message === null) return null;
  const body = message as Record<string, unknown>;
  const costAmount = Number(body.costAmount);
  const budgetAmount = Number(body.budgetAmount);
  if (!Number.isFinite(costAmount) || !Number.isFinite(budgetAmount) || budgetAmount <= 0) return null;
  return { costAmount, budgetAmount, currencyCode: typeof body.currencyCode === 'string' ? body.currencyCode : '' };
}

/**
 * 작성: 2026-11-29 17:12 · 박건준
 * 함수: handleBudgetNotice
 * 목적: 예산 알림 하나를 처리한다.
 *       - 비용이 예산 이상(100%): kill switch를 켠다(`killedBy: budget`)
 *       - 50% 이상: 경고 로그만 남긴다
 *       - 그 밖이나 읽을 수 없는 메시지: 정보 로그만 남긴다
 * 인자: message — 메시지 본문
 *       now — 지금 시각(밀리초)
 * 반환: 처리 결과(killed·warned·ignored)
 * 근거: 기획 — 05단계 지시 "예산 알림 연동". 예산은 월 1만 원(Firebase 설정
 *       기록)
 */
export async function handleBudgetNotice(message: unknown, now: number): Promise<'killed' | 'warned' | 'ignored'> {
  const notice = parseBudgetNotice(message);
  if (!notice) {
    logger.warn('예산 알림 메시지를 읽지 못했다');
    return 'ignored';
  }
  const ratio = notice.costAmount / notice.budgetAmount;
  const detail = { costAmount: notice.costAmount, budgetAmount: notice.budgetAmount,
    currencyCode: notice.currencyCode, ratio: Math.round(ratio * 1000) / 1000 };
  if (ratio >= 1) {
    await kill('budget', `예산 도달: ${notice.costAmount}/${notice.budgetAmount} ${notice.currencyCode}`, now);
    return 'killed';
  }
  if (ratio >= 0.5) {
    logger.warn('예산 경고', detail);
    return 'warned';
  }
  logger.info('예산 알림', detail);
  return 'ignored';
}

/**
 * 작성: 2026-11-29 17:12 · 박건준
 * 함수: onBudgetAlert
 * 목적: `budget-alerts` 토픽 메시지를 받아 `handleBudgetNotice`로 처리한다.
 *       인스턴스는 하나만 쓰고, 실패해도 다시 시도하지 않는다(알림은 자주
 *       다시 온다).
 */
export const onBudgetAlert = onMessagePublished({ topic: BUDGET_TOPIC, maxInstances: 1, retry: false },
  async (event) => {
    let body: unknown = null;
    try {
      body = event.data.message.json;
    } catch {
      body = null;
    }
    await handleBudgetNotice(body, Date.now());
  });
