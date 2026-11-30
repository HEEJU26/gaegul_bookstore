// 작성: 2026-11-29 16:40 · 박건준
// 목적: firestore.rules를 에뮬레이터에서 확인한다.
//       - 본인 문서 읽기·쓰기 허용
//       - 남의 문서 거부, 로그인하지 않으면 거부
//       - bookDossiers는 로그인 사용자 읽기만 허용, 쓰기 거부
//       - bookDossiers/{isbn}/private(스포일러)는 앱 읽기·쓰기 거부
//       - 정하지 않은 경로 거부
//       - 서버 전용 경로(system, rateLimits, requests)는 로그인해도 거부
// 실행: 저장소 루트에서
//       firebase emulators:exec --only firestore "npm --prefix firestore_rules_test test"
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-gaegulbook',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
});

after(async () => {
  await env.cleanup();
});

test('본인은 users/{uid}와 그 아래 문서를 읽고 쓴다', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertSucceeds(setDoc(doc(db, 'users/alice'), { nickname: '앨리스' }));
  await assertSucceeds(getDoc(doc(db, 'users/alice')));
  await assertSucceeds(setDoc(doc(db, 'users/alice/books/b1'), { title: '책' }));
  await assertSucceeds(setDoc(doc(db, 'users/alice/bookNotes/b1/sessions/r1'), { reviewId: 'r1' }));
  await assertSucceeds(getDoc(doc(db, 'users/alice/reviews/r1')));
});

test('남의 users 문서는 읽지도 쓰지도 못한다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/bob/books/b1'), { title: '밥의 책' });
  });
  const db = env.authenticatedContext('alice').firestore();
  await assertFails(getDoc(doc(db, 'users/bob')));
  await assertFails(getDoc(doc(db, 'users/bob/books/b1')));
  await assertFails(setDoc(doc(db, 'users/bob/reviews/r1'), { title: '가짜' }));
});

test('로그인하지 않으면 users 문서를 읽지 못한다', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, 'users/alice')));
});

test('bookDossiers는 로그인 사용자가 읽기만 하고 쓰지 못한다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'bookDossiers/b1'), { summary: '자료' });
  });
  const signedIn = env.authenticatedContext('alice').firestore();
  await assertSucceeds(getDoc(doc(signedIn, 'bookDossiers/b1')));
  await assertFails(setDoc(doc(signedIn, 'bookDossiers/b1'), { summary: '바꿈' }));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'bookDossiers/b1')));
});

test('정하지 않은 경로는 모두 거부한다', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertFails(getDoc(doc(db, 'readingUsers/alice')));
  await assertFails(setDoc(doc(db, 'anything/x'), { a: 1 }));
});

test('서버 전용 경로(system, rateLimits, requests)는 로그인한 본인도 읽고 쓰지 못한다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const admin = ctx.firestore();
    await setDoc(doc(admin, 'system/guard'), { killed: false });
    await setDoc(doc(admin, 'system/usage_20261129'), { total: 1 });
    await setDoc(doc(admin, 'rateLimits/alice'), { kakaoSearch: { windowStart: 0, count: 1 } });
    await setDoc(doc(admin, 'requests/alice_r1'), { status: 'done' });
  });
  const db = env.authenticatedContext('alice').firestore();
  for (const path of ['system/guard', 'system/usage_20261129', 'rateLimits/alice', 'requests/alice_r1']) {
    await assertFails(getDoc(doc(db, path)));
    await assertFails(setDoc(doc(db, path), { changed: true }));
  }
});

test('bookDossiers/{isbn}/private/spoilers는 로그인한 사용자도 읽고 쓰지 못한다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'bookDossiers/9788936434120'), { status: 'ready', summary: '소개' });
    await setDoc(doc(ctx.firestore(), 'bookDossiers/9788936434120/private/spoilers'), { spoilers: ['결말'] });
  });
  const db = env.authenticatedContext('alice').firestore();
  await assertSucceeds(getDoc(doc(db, 'bookDossiers/9788936434120')));
  await assertFails(getDoc(doc(db, 'bookDossiers/9788936434120/private/spoilers')));
  await assertFails(setDoc(doc(db, 'bookDossiers/9788936434120/private/spoilers'), { spoilers: [] }));
});
