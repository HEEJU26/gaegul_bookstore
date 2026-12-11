// 작성: 2026-11-29 16:40 · 박건준
// 수정: 2026-12-09 19:27 · 박건준
// 목적: firestore.rules를 에뮬레이터에서 확인한다.
//       - 본인 문서 읽기·쓰기 허용, 가입 정보 형식(동의·취향·성별·연령대)
//       - 남의 문서 거부, 로그인하지 않으면 거부
//       - bookDossiers는 로그인 사용자 읽기만 허용, 쓰기 거부
//       - bookDossiers/{isbn}/private(스포일러)는 앱 읽기·쓰기 거부
//       - users/{uid} 문서·sessions(대화)·추천 이력은 앱이 지우지 못한다(탈퇴는 서버)
//       - 추천 이력은 반응만 고치기, "이 책 말고"는 ISBN 문서·정해진 필드
//       - 정하지 않은 경로 거부
//       - 서버 전용 경로(system, rateLimits, requests)는 로그인해도 거부
//       - 연구 보관(researchArchive)은 앱이 읽고 쓰지 못한다(14단계)
//       - AI 답변 신고(reports)도 앱이 읽고 쓰지 못한다(13단계)
// 실행: 저장소 루트에서
//       firebase emulators:exec --only firestore "npm --prefix firestore_rules_test test"
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, serverTimestamp, setDoc, updateDoc } from 'firebase/firestore';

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
  // 이야기 문서(reviews)는 09단계에서 없앴다
  await assertFails(setDoc(doc(db, 'users/alice/reviews/r1'), { title: '옛 이야기' }));
});

test('가입 정보는 정해진 형식만 저장한다(필수 동의 버전·시각, 성별·연령대 선택지, 취향 개수)', async () => {
  const db = env.authenticatedContext('alice').firestore();
  const ref = doc(db, 'users/alice');
  const agree = { version: '2026-12-01', agreedAt: serverTimestamp() };
  await assertSucceeds(setDoc(ref, { consents: { terms: agree, privacy: agree, age14: agree }, signupStep: 3 }, { merge: true }));
  await assertSucceeds(setDoc(ref, { consents: { research: { agreed: false, version: '2026-12-01', at: serverTimestamp() } } },
    { merge: true }));
  await assertSucceeds(setDoc(ref, { nickname: '개굴친구', taste: { emotions: ['외로워요'], interests: ['소설', '시'] } },
    { merge: true }));
  await assertSucceeds(setDoc(ref, { profile: { gender: '여성', ageBand: '20대' } }, { merge: true }));
  await assertSucceeds(setDoc(ref, { profile: { gender: null, ageBand: null } }, { merge: true })); // 건너뛰기
  await assertSucceeds(setDoc(ref, { avatarBase64: 'abc' }, { merge: true })); // 프로필 사진은 그대로
  await assertFails(setDoc(ref, { profile: { gender: '기타' } }, { merge: true }));
  await assertFails(setDoc(ref, { profile: { ageBand: '9세' } }, { merge: true }));
  await assertFails(setDoc(ref, { profile: { gender: '여성', birthYear: 2000 } }, { merge: true }));
  await assertFails(setDoc(ref, { consents: { terms: { version: '2026-12-01', agreedAt: '어제' } } }, { merge: true }));
  await assertFails(setDoc(ref, { consents: { marketing: agree } }, { merge: true }));
  await assertFails(setDoc(ref, { taste: { emotions: Array(10).fill('행복해요') } }, { merge: true }));
  await assertFails(setDoc(ref, { nickname: '가'.repeat(13) }, { merge: true }));
  await assertFails(setDoc(ref, { signupStep: 10 }, { merge: true }));
});

test('가입 단계 번호: 새 형식(signupStepVersion 2)은 1~8, 옛 번호(1~9)가 남은 문서도 막히지 않는다(12e)', async () => {
  const db = env.authenticatedContext('alice').firestore();
  const ref = doc(db, 'users/alice');
  // 옛 형식 9(첫 책 꽂기)에 멈춘 문서
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice'), { nickname: '옛사람', signupStep: 9 });
  });
  await assertSucceeds(setDoc(ref, { nickname: '옛사람2' }, { merge: true })); // 다른 필드는 그대로 고친다
  // 앱이 읽을 때 가입 완료로 바꾼다(새 형식 8)
  await assertSucceeds(setDoc(ref, { signupStep: 8, signupStepVersion: 2, signupCompletedAt: serverTimestamp() },
    { merge: true }));
  await assertSucceeds(setDoc(ref, { signupStep: 4, signupStepVersion: 2 }, { merge: true }));
  await assertFails(setDoc(ref, { signupStep: 9, signupStepVersion: 2 }, { merge: true }));
  await assertFails(setDoc(ref, { signupStep: 3, signupStepVersion: 3 }, { merge: true }));
  await assertFails(setDoc(ref, { signupStep: 3, signupStepVersion: '2' }, { merge: true }));
});

test('남의 users 문서는 읽지도 쓰지도 못한다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/bob/books/b1'), { title: '밥의 책' });
  });
  const db = env.authenticatedContext('alice').firestore();
  await assertFails(getDoc(doc(db, 'users/bob')));
  await assertFails(getDoc(doc(db, 'users/bob/books/b1')));
  await assertFails(setDoc(doc(db, 'users/bob/dailyEntries/20261102_b1'), { body: '가짜' }));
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

test('대화 세션·메시지는 본인이 읽기만 하고 만들거나 고치거나 지울 수 없다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice/sessions/s1'), { status: 'active' });
    await setDoc(doc(ctx.firestore(), 'users/alice/sessions/s1/messages/000000'), { role: 'assistant', content: '안녕' });
  });
  const alice = env.authenticatedContext('alice').firestore();
  await assertSucceeds(getDoc(doc(alice, 'users/alice/sessions/s1')));
  await assertSucceeds(getDoc(doc(alice, 'users/alice/sessions/s1/messages/000000')));
  await assertFails(setDoc(doc(alice, 'users/alice/sessions/s1'), { status: 'ended' }));
  await assertFails(setDoc(doc(alice, 'users/alice/sessions/s2'), { status: 'active' }));
  await assertFails(setDoc(doc(alice, 'users/alice/sessions/s1/messages/000001'), { role: 'user', content: '가짜' }));
  await assertFails(deleteDoc(doc(alice, 'users/alice/sessions/s1/messages/000000')));
  await assertFails(deleteDoc(doc(alice, 'users/alice/sessions/s1')));
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(getDoc(doc(bob, 'users/alice/sessions/s1')));
});

test('개인 기억(memoryChunks·memoryBlocks)은 본인도 읽고 쓰고 지우지 못한다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice/memoryChunks/session_s1_0'), { text: '테스트' });
    await setDoc(doc(ctx.firestore(), 'users/alice/memoryBlocks/session_s1_0'), { sessionId: 's1' });
  });
  const alice = env.authenticatedContext('alice').firestore();
  for (const path of ['users/alice/memoryChunks/session_s1_0', 'users/alice/memoryBlocks/session_s1_0']) {
    await assertFails(getDoc(doc(alice, path)));
    await assertFails(setDoc(doc(alice, path), { text: '가짜' }));
    await assertFails(deleteDoc(doc(alice, path)));
  }
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(getDoc(doc(bob, 'users/alice/memoryChunks/session_s1_0')));
});

test('연구 보관(researchArchive)은 로그인한 본인도 읽고 쓰고 지우지 못한다', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'researchArchive/a1'), { researchKey: 'k', turns: [] });
  });
  const alice = env.authenticatedContext('alice').firestore();
  await assertFails(getDoc(doc(alice, 'researchArchive/a1')));
  await assertFails(setDoc(doc(alice, 'researchArchive/a2'), { turns: [] }));
  await assertFails(updateDoc(doc(alice, 'researchArchive/a1'), { turns: ['x'] }));
  await assertFails(deleteDoc(doc(alice, 'researchArchive/a1')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'researchArchive/a1')));
});

test('AI 답변 신고(reports)는 로그인한 본인도 읽고 쓰지 못한다(callable reportReply만)', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'reports/r1'), { reason: 'other', reply: '답' });
  });
  const alice = env.authenticatedContext('alice').firestore();
  await assertFails(getDoc(doc(alice, 'reports/r1')));
  await assertFails(setDoc(doc(alice, 'reports/r2'), { reason: 'other' }));
  await assertFails(deleteDoc(doc(alice, 'reports/r1')));
});

test('하루 카드는 서버만 만들고, 본인은 읽기·지우기와 편집 필드(형광펜·꾸미기·본문·한 줄)만 고친다', async () => {
  const path = 'users/alice/dailyEntries/20261102_b1';
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), path), { status: 'ready', oneLine: '한 줄', body: '본문', highlights: [], style: {},
      quotes: [{ text: '원문' }], materialCount: 2, revision: 1 });
  });
  const alice = env.authenticatedContext('alice').firestore();
  await assertSucceeds(getDoc(doc(alice, path)));
  await assertFails(setDoc(doc(alice, 'users/alice/dailyEntries/20261103_b1'), { oneLine: '내가 만든 카드', body: '본문' }));
  await assertSucceeds(updateDoc(doc(alice, path), { body: '내가 고친 본문', oneLine: '고친 한 줄',
    highlights: [{ start: 0, end: 2, color: 'yellow' }], style: { background: 'green' } }));
  await assertFails(updateDoc(doc(alice, path), { quotes: [{ text: '지어낸 인용' }] }));
  await assertFails(updateDoc(doc(alice, path), { status: 'building' }));
  await assertFails(updateDoc(doc(alice, path), { body: '' }));
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(getDoc(doc(bob, path)));
  await assertSucceeds(deleteDoc(doc(alice, path)));
});

test('책 카드는 표시 필드(형광펜·꾸미기·섹션 표시)만 고치고, 이전 판은 읽기만 한다', async () => {
  const path = 'users/alice/bookCards/9788936433598';
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), path), { status: 'ready', title: '제목', body: '본문', highlights: [], style: {},
      sectionVisibility: {}, version: 2 });
    await setDoc(doc(ctx.firestore(), `${path}/versions/1`), { title: '이전 판', version: 1 });
  });
  const alice = env.authenticatedContext('alice').firestore();
  await assertSucceeds(updateDoc(doc(alice, path), { sectionVisibility: { scene: false }, style: { background: 'cream' } }));
  await assertFails(updateDoc(doc(alice, path), { body: '앱에서 몰래 고친 본문' }));
  await assertFails(updateDoc(doc(alice, path), { version: 9 }));
  await assertSucceeds(getDoc(doc(alice, `${path}/versions/1`)));
  await assertFails(setDoc(doc(alice, `${path}/versions/3`), { title: '가짜 판' }));
  await assertFails(deleteDoc(doc(alice, `${path}/versions/1`)));
  await assertSucceeds(deleteDoc(doc(alice, path)));
});

test('dossier 다시 만들기 요청은 앱이 읽고 쓰지 못한다', async () => {
  const db = env.authenticatedContext('alice').firestore();
  await assertFails(setDoc(doc(db, 'dossierRequests/9788936433598'), { uid: 'alice' }));
  await assertFails(getDoc(doc(db, 'dossierRequests/9788936433598')));
});

test('추천 이력은 서버만 만들고, 본인은 반응(reactions)만 고친다', async () => {
  const path = 'users/alice/recommendations/rec_1';
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), path), { mode: 'taste', status: 'done', reactions: {},
      results: [{ bookKey: '9788936456788', title: '아몬드', author: '손원평', reason: '이유', source: 'ai' }] });
  });
  const alice = env.authenticatedContext('alice').firestore();
  await assertSucceeds(getDoc(doc(alice, path)));
  await assertFails(setDoc(doc(alice, 'users/alice/recommendations/rec_2'), { mode: 'taste', results: [] }));
  await assertSucceeds(updateDoc(doc(alice, path), { reactions: { '9788936456788': 'saved' } }));
  await assertFails(updateDoc(doc(alice, path), { results: [] }));
  await assertFails(updateDoc(doc(alice, path), { status: 'pending' }));
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(getDoc(doc(bob, path)));
  await assertFails(deleteDoc(doc(alice, path))); // 지우기는 서버(회원탈퇴)만
});

test('사용자 문서는 본인도 지우지 못한다(회원탈퇴는 서버 deleteAccount)', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await assertSucceeds(setDoc(doc(alice, 'users/alice'), { nickname: '앨리스' }));
  await assertFails(deleteDoc(doc(alice, 'users/alice')));
  await assertSucceeds(setDoc(doc(alice, 'users/alice/books/b1'), { title: '책' }));
  await assertSucceeds(deleteDoc(doc(alice, 'users/alice/books/b1'))); // 책장에서 빼기는 그대로
});

test('"이 책 말고"는 본인이 ISBN 문서로 만들고 지우며, 정해진 필드만 쓴다', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const ok = doc(alice, 'users/alice/recommendationBlocks/9788936456788');
  await assertSucceeds(setDoc(ok, { title: '아몬드', author: '손원평', createdAt: new Date() }));
  await assertSucceeds(getDoc(ok));
  await assertFails(updateDoc(ok, { title: '바꾼 제목' }));
  await assertFails(setDoc(doc(alice, 'users/alice/recommendationBlocks/not-isbn'), { title: '아몬드', author: '' }));
  await assertFails(setDoc(doc(alice, 'users/alice/recommendationBlocks/9788936433598'), { title: '채식주의자', author: '한강', note: 'x' }));
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(setDoc(doc(bob, 'users/alice/recommendationBlocks/9788932473901'), { title: '파친코', author: '이민진' }));
  await assertSucceeds(deleteDoc(ok));
});
