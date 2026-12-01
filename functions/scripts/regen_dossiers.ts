import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { vertexClient } from '../src/ai/gemini';
import { createDossierFor, DOSSIER_VERSION, kakaoEdition } from '../src/books/dossier';
import { lookupSeoji } from '../src/books/nl_seoji';

// 작성: 2026-12-02 08:50 · 박건준
// 목적: 운영 책 자료(bookDossiers)를 v4로 한 번에 다시 만든다(12d).
//       - 지금 판(v4)보다 낮은 문서만(--all이면 모두) 차례로 createDossierFor로
//         다시 만든다(사용자 하루 한도는 세지 않는다, 일일 사용량은 센다)
//       - 등록한 사용자의 서재 제목·저자는 문서의 title·authors를 쓴다
//       - 끝나면 known·partial·unknown(limited)·failed 수를 낸다
// 실행: functions 폴더에서 카카오 키를 환경 변수로만 넣고
//       KAKAO_REST_API_KEY=... npx tsx scripts/regen_dossiers.ts [--all] [--dry]
// 환경: 이 PC의 ADC(westone, 운영 Firestore 쓰기), AI_MODEL_DOSSIER(기본
//       gemini-3.8-flash@high), AI_MODEL_EMBEDDING

const all = process.argv.includes('--all');
const dry = process.argv.includes('--dry');
const models = { dossier: process.env.AI_MODEL_DOSSIER ?? 'gemini-3.8-flash@high',
  embedding: process.env.AI_MODEL_EMBEDDING ?? 'gemini-embedding-001' };

/** 다시 만들기를 돌린다 */
async function main(): Promise<void> {
  if (getApps().length === 0) initializeApp({ projectId: 'gaegulbook-app' });
  const db = getFirestore();
  const key = (process.env.KAKAO_REST_API_KEY ?? '').trim();
  const snap = await db.collection('bookDossiers').get();
  const targets = snap.docs.filter((d) => all || Number(d.get('version') ?? 0) < DOSSIER_VERSION);
  console.log(`전체 ${snap.size}권, 다시 만들 책 ${targets.length}권${dry ? '(확인만)' : ''}`);
  const counts: Record<string, number> = {};
  for (const doc of targets) {
    if (dry) continue;
    const title = String(doc.get('title') ?? '');
    const author = String((doc.get('authors') as string[] | undefined)?.[0] ?? '');
    // 지금 판 문서는 claim에서 넘어가므로 버전을 낮춰 둔다(--all일 때)
    if (all) await doc.ref.set({ version: 0 }, { merge: true });
    const result = await createDossierFor(doc.id, 'admin-regen', {
      ai: vertexClient('gaegulbook-app'), shelf: title ? { title, author } : null,
      seoji: (isbn) => lookupSeoji(isbn, process.env.NL_CERT_KEY), edition: key ? (isbn) => kakaoEdition(isbn, key) : undefined,
      models, now: () => Date.now(), dailyLimit: 5000, skipQuota: true });
    const recognition = String((await doc.ref.get()).get('recognition') ?? '-');
    const label = result === 'ready' || result === 'limited' ? recognition : result;
    counts[label] = (counts[label] ?? 0) + 1;
    console.log(`${doc.id.slice(0, 3)}… ${result} ${recognition}`);
  }
  console.log(JSON.stringify({ total: snap.size, targets: targets.length, counts }));
}

void main();
