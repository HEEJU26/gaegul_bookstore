import { writeFileSync } from 'node:fs';
import { vertexClient } from '../src/ai/gemini';
import { buildDossier, isIsbn13 } from '../src/books/dossier';
import { lookupSeoji } from '../src/books/nl_seoji';

// 작성: 2026-11-30 15:20 · 박건준
// 수정: 2026-12-01 14:28 · 박건준
// 목적: 사용자 문서 없이 ISBN으로 dossier 만들기(`buildDossier`)를 직접 불러
//       결과를 요약한다. Firestore에는 쓰지 않는다.
//       - 인증: 이 PC의 ADC(Application Default Credentials)로 Vertex AI를 부른다
//       - 국립중앙도서관 키는 환경 변수 NL_CERT_KEY(없으면 쪽수 없이)
//       - 스포일러는 화면에 내용을 보이지 않고 개수만 적는다. 스포일러 없는
//         소개(intro)와 결말 겹침으로 버렸는지(introDropped)를 함께 적는다
// 실행: npx tsx scripts/try_dossier.ts <ISBN[:제목:저자]> ... [--out 결과.json]
//       제목·저자를 붙이면 서재 문서 값처럼 AI 입력에 넣는다(국립중앙도서관 값이 없을 때)
// 환경: GOOGLE_CLOUD_PROJECT(기본 gaegulbook-app), AI_MODEL_DOSSIER, AI_MODEL_EMBEDDING

const args = process.argv.slice(2);
const outIndex = args.indexOf('--out');
const outPath = outIndex >= 0 ? args[outIndex + 1] : null;
const isbns = args.filter((a, i) => !a.startsWith('--') && (outIndex < 0 || i !== outIndex + 1));
const project = process.env.GOOGLE_CLOUD_PROJECT ?? 'gaegulbook-app';
const models = {
  dossier: process.env.AI_MODEL_DOSSIER ?? 'gemini-3.5-flash-lite',
  embedding: process.env.AI_MODEL_EMBEDDING ?? 'gemini-embedding-001',
};

/** 한 권을 만들고 요약을 돌려준다 */
async function tryOne(arg: string): Promise<Record<string, unknown>> {
  const [isbn, title, author] = arg.split(':');
  if (!isIsbn13(isbn)) return { isbn, error: 'ISBN-13 아님' };
  const started = Date.now();
  try {
    const built = await buildDossier(isbn, {
      ai: vertexClient(project),
      seoji: (value) => lookupSeoji(value, process.env.NL_CERT_KEY),
      models,
      shelf: title ? { title, author: author ?? '' } : null,
    });
    const c = built.content;
    return {
      isbn, status: built.status, confidence: c.confidence, title: built.seoji?.title || c.title,
      authors: built.seoji?.authors.length ? built.seoji.authors : c.authors, publisher: built.seoji?.publisher || c.publisher,
      totalPages: built.seoji?.totalPages ?? null, segments: c.plotSegments.length, characters: c.characters.map((x) => x.name),
      themes: c.themes, moods: c.moods, summary: c.summary, intro: c.intro, introDropped: c.introDropped,
      segmentTitles: c.plotSegments.map((s) => `${s.approxStartPercent}% ${s.title}`),
      spoilerCount: c.spoilers.length, sources: built.sources.length, embedding: built.embedding?.length ?? 0,
      searched: built.searched, sourceList: built.sources, calls: built.calls, ...built.usage, seconds: Math.round((Date.now() - started) / 100) / 10,
    };
  } catch (error) {
    return { isbn, error: error instanceof Error ? `${error.name}: ${error.message}` : String(error),
      seconds: Math.round((Date.now() - started) / 100) / 10 };
  }
}

/** 차례로 돌리고 표처럼 찍는다 */
async function main(): Promise<void> {
  if (isbns.length === 0) {
    console.error('ISBN을 하나 이상 넣어 주세요: npx tsx scripts/try_dossier.ts 9788936434120');
    process.exit(1);
  }
  const results: Record<string, unknown>[] = [];
  for (const isbn of isbns) {
    const result = await tryOne(isbn);
    results.push(result);
    console.log(JSON.stringify(result, null, 2));
  }
  if (outPath) writeFileSync(outPath, JSON.stringify(results, null, 2), 'utf8');
}

void main();
