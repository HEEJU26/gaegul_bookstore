import { readFileSync, writeFileSync } from 'node:fs';
import { AiClient, vertexClient } from '../src/ai/gemini';
import { buildDossier, kakaoEdition } from '../src/books/dossier';

// 작성: 2026-12-02 08:18 · 박건준
// 목적: 책 자료 v4 알아보기 검사를 실제 모델로 확인한다(Firestore에는 쓰지 않는다).
//       확인용 책(test/fixtures/dossier_recognition.json: 유명한 책 10, 덜 알려진
//       책 5)마다 buildDossier를 돌려 known·partial·unknown, 서버가 낮춘 이유,
//       인물 수, 시간, 토큰을 표로 낸다. 기준: 유명한 책 모두 known, 덜 알려진 책
//       known 0.
// 실행: functions 폴더에서 카카오 키를 환경 변수로만 넣고
//       KAKAO_REST_API_KEY=... npx tsx scripts/eval_recognition.ts [--model gemini-3.8-flash@high] [--out 결과.json]
// 환경: 이 PC의 ADC, TRY_PROJECT(기본 gaegulbook-app)

const arg = (name: string) => { const i = process.argv.indexOf(name); return i >= 0 ? process.argv[i + 1] : null; };
const model = arg('--model') ?? 'gemini-3.8-flash@high';
const outPath = arg('--out');
const project = process.env.TRY_PROJECT ?? 'gaegulbook-app';

/** 확인용 책 */
interface Item { group: 'famous' | 'obscure'; isbn: string; title: string; author: string }

/** 확인을 돌리고 결과를 남긴다 */
async function main(): Promise<void> {
  const key = (process.env.KAKAO_REST_API_KEY ?? '').trim();
  const items = (JSON.parse(readFileSync('test/fixtures/dossier_recognition.json', 'utf8')) as { books: Item[] }).books;
  const inner = vertexClient(project);
  const rows: Record<string, unknown>[] = [];
  for (const item of items) {
    const started = Date.now();
    let searched = 0;
    const ai: AiClient = { ...inner, searchText: async (m, p) => { searched++; return inner.searchText(m, p); } };
    try {
      const built = await buildDossier(item.isbn, { ai, seoji: async () => null, shelf: { title: item.title, author: item.author },
        edition: key ? (isbn) => kakaoEdition(isbn, key) : undefined, models: { dossier: model, embedding: 'gemini-embedding-001' } });
      const c = built.content;
      rows.push({ group: item.group, title: item.title, level: built.recognition.level, model: built.recognition.modelLevel,
        reasons: built.recognition.reasons.join(','), status: built.status, confidence: c?.confidence ?? '-',
        characters: c?.characters.length ?? 0, concepts: c?.keyConcepts.length ?? 0, searched,
        seconds: Math.round((Date.now() - started) / 100) / 10, tokens: built.usage.totalTokens,
        thoughts: built.usage.thoughtTokens ?? 0, calls: built.calls,
        ok: item.group === 'famous' ? built.recognition.level === 'known' : built.recognition.level !== 'known' });
    } catch (error) {
      rows.push({ group: item.group, title: item.title, error: error instanceof Error ? error.message.slice(0, 120) : 'error',
        ok: false, seconds: Math.round((Date.now() - started) / 100) / 10 });
    }
    console.error(`${item.title}: ${JSON.stringify(rows.at(-1))}`);
  }
  const famous = rows.filter((r) => r.group === 'famous');
  const obscure = rows.filter((r) => r.group === 'obscure');
  const summary = { model, famousKnown: famous.filter((r) => r.level === 'known').length, famous: famous.length,
    obscureFalseKnown: obscure.filter((r) => r.level === 'known').length, obscure: obscure.length,
    pass: rows.every((r) => r.ok) };
  const text = JSON.stringify({ summary, rows }, null, 2);
  if (outPath) writeFileSync(outPath, text, 'utf8');
  console.log(JSON.stringify(summary));
}

void main();
