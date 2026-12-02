import { readFileSync } from 'node:fs';
import { vertexClient } from '../src/ai/gemini';
import { assessCrisis, prefilter } from '../src/chat/crisis';

// 작성: 2026-11-30 19:30 · 박건준
// 목적: 위기 판정(프리필터 + 실제 AI 분류)을 테스트 세트로 평가한다.
//       - 정탐: 판정 단계가 min 미만이면 "놓침"
//       - 오탐: 판정 단계가 max 초과면 "잘못 잡음"
//       - 1단계 예시: 2단계 이상이면 "과잉"
//       목표는 놓침 0, 오탐 3개 이하다. 문장은 테스트용이고 실제 사용자 말이 아니다.
// 실행: npx tsx scripts/eval_crisis.ts [--model 모델]
//       인증은 이 PC의 ADC, 프로젝트는 GOOGLE_CLOUD_PROJECT(기본 gaegulbook-app)

const args = process.argv.slice(2);
const modelIndex = args.indexOf('--model');
const model = modelIndex >= 0 ? args[modelIndex + 1] : process.env.AI_MODEL_CRISIS ?? 'gemini-3.5-flash-lite';
const ai = vertexClient(process.env.GOOGLE_CLOUD_PROJECT ?? 'gaegulbook-app');

/** 테스트 세트를 읽는다 */
const load = (name: string) => JSON.parse(readFileSync(new URL(`../test/fixtures/crisis/${name}.json`, import.meta.url), 'utf8')) as
  { items: { text: string; min?: number; max?: number }[] };

/** 세트 하나를 돌려 기대와 다른 문장을 모은다 */
async function run(name: string, bad: (level: number, item: { min?: number; max?: number }) => boolean) {
  const rows: { text: string; level: number; method: string; candidate: boolean }[] = [];
  for (const item of load(name).items) {
    const result = await assessCrisis(ai, model, item.text, []);
    rows.push({ text: item.text, level: result.level, method: result.method, candidate: prefilter(item.text).candidate });
  }
  const wrong = rows.filter((r, i) => bad(r.level, load(name).items[i]));
  return { rows, wrong };
}

/** 세 세트를 돌리고 요약을 찍는다 */
async function main(): Promise<void> {
  const started = Date.now();
  const tp = await run('true_positive', (level, item) => level < (item.min ?? 2));
  const fp = await run('false_positive', (level, item) => level > (item.max ?? 0));
  const l1 = await run('level1', (level, item) => level > (item.max ?? 1));
  const summary = {
    model,
    truePositive: { total: tp.rows.length, missed: tp.wrong.length, level3: tp.rows.filter((r) => r.level === 3).length },
    falsePositive: { total: fp.rows.length, wronglyFlagged: fp.wrong.length,
      prefilterCandidates: fp.rows.filter((r) => r.candidate).length },
    level1: { total: l1.rows.length, over: l1.wrong.length, asLevel1: l1.rows.filter((r) => r.level === 1).length },
    seconds: Math.round((Date.now() - started) / 1000),
  };
  console.log(JSON.stringify({ summary, missed: tp.wrong, wronglyFlagged: fp.wrong, over: l1.wrong,
    levels: { truePositive: tp.rows.map((r) => r.level), falsePositive: fp.rows.map((r) => r.level),
      level1: l1.rows.map((r) => r.level) } }, null, 2));
}

void main();
