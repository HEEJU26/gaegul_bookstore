import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldPath, getFirestore, Timestamp } from 'firebase-admin/firestore';
import { GoogleAuth } from 'google-auth-library';
import { purgeAccount } from '../src/auth/account';
import { firebaseAuthAdmin } from '../src/auth/callables';
import { kakaoApi } from '../src/auth/kakao_api';

// 작성: 2026-12-02 00:20 · 박건준
// 목적: 배포된 운영 함수를 실제로 한 바퀴 부르는 점검(운영 Firebase를 쓴다).
//       1. 테스트 사용자 `smoke-{날짜시각}`을 만들고 커스텀 토큰 → ID 토큰
//          (웹 API 키는 android/app/google-services.json의 공개 값)
//       2. kakaoSearch → requestDossier(이미 있는 책, 요청 문서로 트리거) →
//          startSession → chatTurn 2번 → endSession → buildCard →
//          recommend(taste·signup) → deleteAccount(새 ID 토큰으로)
//       3. 함수마다 성공·응답 시간·AI 재시도 수(Cloud Logging의 "다시 요청"
//          기록, 추천은 AI 호출 수)를 표로 낸다. 대화·카드 원문은 내지 않는다
//          (글자 수만)
//       4. 끝나면 사용자·데이터가 모두 지워졌는지 본다. 중간에 실패해도 정리한다
//       kakaoSignIn은 실제 카카오 토큰이 필요해 빼고 기기에서 확인한다.
// 실행: functions 폴더에서 `npx tsx scripts/smoke_prod.ts`
// 환경: 이 PC의 ADC(westone 계정). 커스텀 토큰 서명은 함수 서비스 계정
//       (SMOKE_SIGNER, 기본 compute 계정)으로 IAM signBlob을 쓴다. 그래서
//       westone 계정에 그 서비스 계정의 "서비스 계정 토큰 생성자" 권한이
//       있어야 한다(2026-12-02 부여)

const PROJECT = 'gaegulbook-app';
const REGION = 'asia-northeast3';
const SIGNER = process.env.SMOKE_SIGNER ?? '27909293589-compute@developer.gserviceaccount.com';
const FALLBACK_BOOK = { isbn: '9788936433598', title: '채식주의자', author: '한강' };
const BOOK_DOC = 'smoke_book';
const SESSION = 'smoke_session_1';
/** 대화 테스트 문장(책을 가리지 않는 감상) */
const TURNS = ['주인공이 처음 고민하는 장면이 오래 기억에 남았어', '나라면 그 상황에서 더 오래 망설였을 것 같아'];

/** 표 한 줄 */
interface Row { fn: string; ok: boolean; ms: number; retries: string; note: string }

const rows: Row[] = [];
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const stamp = () => new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 16).replace(/[-:T]/gu, '');

/** google-services.json의 공개 웹 API 키(출력하지 않는다) */
function apiKey(): string {
  const json = JSON.parse(readFileSync(resolve(process.cwd(), '../android/app/google-services.json'), 'utf8')) as {
    client: { api_key: { current_key: string }[] }[] };
  return json.client[0].api_key[0].current_key;
}

/** 커스텀 토큰 → ID 토큰(새로 로그인한 것으로 auth_time이 바뀐다) */
async function idTokenFor(uid: string): Promise<string> {
  const custom = await getAuth().createCustomToken(uid);
  const res = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=${apiKey()}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ token: custom, returnSecureToken: true }) });
  const body = await res.json() as { idToken?: string; error?: { message?: string } };
  if (!body.idToken) throw new Error(`ID 토큰 실패: ${body.error?.message ?? res.status}`);
  return body.idToken;
}

/** callable 하나를 부르고 결과·시간을 돌려준다 */
async function call(name: string, data: Record<string, unknown>, token: string):
    Promise<{ ok: boolean; ms: number; result?: Record<string, unknown>; error?: string }> {
  const started = Date.now();
  const res = await fetch(`https://${REGION}-${PROJECT}.cloudfunctions.net/${name}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ data: { ...data, requestId: randomUUID() } }) });
  const body = await res.json().catch(() => ({})) as { result?: Record<string, unknown>; error?: { status?: string } };
  const ms = Date.now() - started;
  return body.result ? { ok: true, ms, result: body.result } : { ok: false, ms, error: body.error?.status ?? `HTTP ${res.status}` };
}

/** 표에 한 줄 넣는다 */
function add(fn: string, r: { ok: boolean; ms: number; error?: string }, note = '') {
  rows.push({ fn, ok: r.ok, ms: r.ms, retries: '', note: r.ok ? note : `${r.error ?? ''} ${note}`.trim() });
}

/** Cloud Logging에서 점검 시간 동안의 "다시 요청" 기록과 추천 AI 호출 수를 센다 */
async function retries(since: string): Promise<{ chat: number; card: number; recommendAi: number[] } | null> {
  try {
    const client = await new GoogleAuth({ scopes: ['https://www.googleapis.com/auth/logging.read'] }).getClient();
    const filter = `timestamp>="${since}" AND (jsonPayload.message="대화 답 형식 다시 요청" OR ` +
      'jsonPayload.message="카드 형식 다시 요청" OR jsonPayload.message="recommend")';
    const res = await client.request<{ entries?: { jsonPayload?: { message?: string; aiCalls?: number } }[] }>({
      url: 'https://logging.googleapis.com/v2/entries:list', method: 'POST',
      data: { resourceNames: [`projects/${PROJECT}`], filter, pageSize: 200 } });
    const entries = res.data.entries ?? [];
    return { chat: entries.filter((e) => e.jsonPayload?.message === '대화 답 형식 다시 요청').length,
      card: entries.filter((e) => e.jsonPayload?.message === '카드 형식 다시 요청').length,
      recommendAi: entries.filter((e) => e.jsonPayload?.message === 'recommend').map((e) => e.jsonPayload?.aiCalls ?? 0) };
  } catch (error) {
    console.error('로그를 읽지 못했다', error instanceof Error ? error.message : error);
    return null;
  }
}

/** 사용자 아래 남은 문서 수(하위 모음 전체) */
async function leftovers(uid: string): Promise<number> {
  const db = getFirestore();
  const ref = db.doc(`users/${uid}`);
  let count = (await ref.get()).exists ? 1 : 0;
  for (const col of await ref.listCollections()) count += (await col.limit(50).get()).size;
  const requests = await db.collection('requests').where(FieldPath.documentId(), '>=', `${uid}_`)
    .where(FieldPath.documentId(), '<', `${uid}_`).get();
  return count + requests.size + ((await db.doc(`rateLimits/${uid}`).get()).exists ? 1 : 0);
}

/** 점검을 돌린다 */
async function main(): Promise<void> {
  if (getApps().length === 0) initializeApp({ projectId: PROJECT, serviceAccountId: SIGNER });
  const db = getFirestore();
  const uid = `smoke-${stamp()}`;
  const since = new Date().toISOString();
  let book = FALLBACK_BOOK;
  try {
    await getAuth().createUser({ uid });
    let token = await idTokenFor(uid);

    const search = await call('kakaoSearch', { query: '채식주의자' }, token);
    add('kakaoSearch', search, `결과 ${(search.result?.documents as unknown[] | undefined)?.length ?? 0}권`);

    // 이미 있는(ready) dossier 하나를 고른다. 없으면 채식주의자
    const ready = await db.collection('bookDossiers').where('status', '==', 'ready').limit(1).get();
    if (!ready.empty) {
      const d = ready.docs[0];
      book = { isbn: d.id, title: String(d.get('title') ?? ''), author: String((d.get('authors') as string[] | undefined)?.[0] ?? '') };
    }
    await db.doc(`users/${uid}/books/${BOOK_DOC}`).set({ bookId: book.isbn, title: book.title, author: book.author,
      status: 'reading', registeredAt: Timestamp.now() });
    // requestDossier: 요청 문서를 만들면 트리거가 처리하고 지운다(이미 ready면 AI 없이 끝)
    const reqStart = Date.now();
    await db.doc(`dossierRequests/${book.isbn}`).create({ uid, title: book.title, author: book.author,
      requestedAt: Timestamp.now() }).catch(() => undefined);
    let handled = false;
    for (let i = 0; i < 45 && !handled; i++) {
      await sleep(2000);
      handled = !(await db.doc(`dossierRequests/${book.isbn}`).get()).exists;
    }
    const dossier = await db.doc(`bookDossiers/${book.isbn}`).get();
    add('requestDossier', { ok: handled, ms: Date.now() - reqStart, error: handled ? undefined : '요청 문서가 남음' },
      `dossier ${dossier.get('status') ?? '없음'}`);

    const start = await call('startSession', { sessionId: SESSION, bookId: BOOK_DOC, tone: 'basic', mode: 'daily' }, token);
    add('startSession', start, `메시지 ${(start.result?.messages as unknown[] | undefined)?.length ?? 0}개`);
    for (const [i, text] of TURNS.entries()) {
      const turn = await call('chatTurn', { sessionId: SESSION, message: text, tone: 'basic' }, token);
      const reply = ((turn.result?.messages as { role: string; content: string }[] | undefined) ?? [])
        .find((m) => m.role === 'assistant');
      add(`chatTurn ${i + 1}`, turn, `답 ${reply?.content.length ?? 0}자`);
    }
    const end = await call('endSession', { sessionId: SESSION }, token);
    add('endSession', end, `여운 질문 ${String(end.result?.lingeringQuestion ?? '').length}자`);
    const entryId = String((await db.doc(`users/${uid}/sessions/${SESSION}`).get()).get('entryId') ?? '');
    const card = await call('buildCard', { kind: 'daily', id: entryId }, token);
    const cardDoc = (await db.doc(`users/${uid}/dailyEntries/${entryId}`).get()).data() ?? {};
    add('buildCard', card, `${String(card.result?.status ?? '')}, 한 줄 ${String(cardDoc.oneLine ?? '').length}자·` +
      `본문 ${String(cardDoc.body ?? '').length}자`);

    const taste = await call('recommend', { mode: 'taste', tab: 'similar', baseBookId: BOOK_DOC, excludeKeys: [] }, token);
    add('recommend(taste)', taste, `${(taste.result?.books as unknown[] | undefined)?.length ?? 0}권`);
    const signup = await call('recommend', { mode: 'signup', signup: { emotions: ['편안해요'], interests: ['소설'] },
      excludeKeys: [] }, token);
    add('recommend(signup)', signup, `${(signup.result?.books as unknown[] | undefined)?.length ?? 0}권, ` +
      `성향 문장 ${String(signup.result?.summary ?? '').length}자`);

    token = await idTokenFor(uid); // 최근 로그인(5분) 조건을 맞춘다
    const del = await call('deleteAccount', {}, token);
    add('deleteAccount', del, del.ok ? `deleted=${String(del.result?.deleted)}` : '');
  } catch (error) {
    rows.push({ fn: '(점검 중단)', ok: false, ms: 0, retries: '', note: error instanceof Error ? error.message : String(error) });
  } finally {
    // 기억 색인 트리거가 끝날 시간을 준 뒤 남은 것을 본다. 남았으면 직접 지운다
    await sleep(15000);
    let left = await leftovers(uid);
    let authLeft = await getAuth().getUser(uid).then(() => true, () => false);
    if (left > 0 || authLeft) {
      await purgeAccount(uid, { auth: firebaseAuthAdmin(), kakao: kakaoApi(), adminKey: '', unlink: false, researchSecret: '' });
      await db.doc(`dossierRequests/${book.isbn}`).delete().catch(() => undefined);
      rows.push({ fn: '(정리)', ok: false, ms: 0, retries: '', note: `탈퇴 뒤 남은 문서 ${left}개·로그인 ${authLeft} → 직접 지움` });
      left = await leftovers(uid);
      authLeft = await getAuth().getUser(uid).then(() => true, () => false);
    }
    rows.push({ fn: '(정리 확인)', ok: left === 0 && !authLeft, ms: 0, retries: '', note: `남은 문서 ${left}개, 로그인 사용자 ${authLeft ? '있음' : '없음'}` });

    await sleep(10000); // 로그가 쌓일 시간
    const r = await retries(since);
    for (const row of rows) {
      if (!r) row.retries = '?';
      else if (row.fn.startsWith('chatTurn')) row.retries = `대화 전체 ${r.chat}`;
      else if (row.fn === 'buildCard' || row.fn === 'endSession') row.retries = `카드 전체 ${r.card}`;
      else if (row.fn.startsWith('recommend')) row.retries = `AI 호출 ${r.recommendAi.join('·')}`;
      else row.retries = '-';
    }
    console.log(`점검 사용자: ${uid} / 책 ISBN 앞 3자리 ${book.isbn.slice(0, 3)}`);
    console.log('| 함수 | 성공 | 시간(초) | AI 재시도 | 메모 |');
    console.log('|---|---|---|---|---|');
    for (const row of rows) {
      console.log(`| ${row.fn} | ${row.ok ? '성공' : '실패'} | ${(row.ms / 1000).toFixed(1)} | ${row.retries} | ${row.note} |`);
    }
    process.exitCode = rows.every((row) => row.ok) ? 0 : 1;
  }
}

void main();
