import { createHash } from 'node:crypto';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AuthAdmin } from '../../src/auth/account';
import { IP_LIMIT_TTL_MS, runDeleteAccount, runKakaoSignIn, runUnlinkWebhook, SIGN_IN_PER_IP } from '../../src/auth/callables';
import { KAKAO_APP_ID, KakaoApi } from '../../src/auth/kakao_api';
import { consumeRateLimit } from '../../src/core/rate_limit';
import { archiveId, researchKey } from '../../src/research/archive';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-12-01 19:37 · 박건준
// 수정: 2026-12-09 19:12 · 박건준
// 목적: 카카오 로그인(다른 앱 토큰 거절, 같은 회원번호 같은 uid, IP 호출 제한과
//       그 문서의 TTL 시각,
//       입력 검사), 회원탈퇴(최근 로그인, 모든 하위 모음·서버 전용 경로 삭제,
//       공용 dossier 유지, 연구 보관 삭제, 카카오 사용자만 연결 끊기),
//       연결 해제 웹훅(인증 헤더)을 확인한다. 카카오 API와 Firebase Auth는 가짜다.

const ADMIN = 'test-admin-key';
const RESEARCH = 'test-research-key';

/** 가짜 카카오 API. 토큰 → 회원번호·앱 id, 연결 끊기 호출을 모은다 */
function fakeKakao() {
  const unlinked: string[] = [];
  const tokens: Record<string, { id: string; appId: number }> = { good: { id: '1234567', appId: KAKAO_APP_ID },
    other: { id: '7654321', appId: 999 } };
  const kakao: KakaoApi = {
    tokenInfo: async (t) => { const v = tokens[t]; if (!v) throw new HttpsError('unauthenticated', 'x'); return v; },
    me: async (t) => ({ id: tokens[t].id }),
    unlink: async (key, id) => { if (key !== ADMIN) throw new Error('bad key'); unlinked.push(id); },
  };
  return { kakao, unlinked };
}

/** 가짜 Firebase Auth */
function fakeAuth(initial: string[] = []) {
  const users = new Set(initial);
  let created = 0;
  const auth: AuthAdmin = { exists: async (uid) => users.has(uid), create: async (uid) => { created++; users.add(uid); },
    customToken: async (uid) => `token:${uid}`, remove: async (uid) => { users.delete(uid); } };
  return { auth, users, created: () => created };
}

const settings = (enforceAppCheck = false) => () => ({ dailyLimit: 5000, enforceAppCheck });
const codeOf = async (p: Promise<unknown>) => { try { await p; return 'ok'; } catch (e) { return (e as HttpsError).code; } };

/** 사용자 데이터(하위 모음 여럿)와 서버 전용 경로를 넣는다 */
async function seedUser(uid: string) {
  const db = getFirestore();
  await db.doc(`users/${uid}`).set({ nickname: '테스트' });
  await db.doc(`users/${uid}/books/b1`).set({ title: '책' });
  await db.doc(`users/${uid}/sessions/s1`).set({ status: 'ended' });
  await db.doc(`users/${uid}/sessions/s1/messages/000000`).set({ content: '안녕' });
  await db.doc(`users/${uid}/memoryChunks/c1`).set({ text: '기억' });
  await db.doc(`users/${uid}/recommendations/r1`).set({ mode: 'taste' });
  await db.doc(`users/${uid}/bookNotes/b1/predictions/p1`).set({ text: '예측' });
  await db.doc(`rateLimits/${uid}`).set({ chatTurn: { count: 1 } });
  await db.doc(`requests/${uid}_req1`).set({ status: 'done' });
  const key = researchKey(uid, RESEARCH);
  await db.doc(`researchArchive/${archiveId(key, 's1')}`).set({ researchKey: key, turns: [] });
}

describe('카카오 로그인·회원탈퇴·연결 해제 웹훅', () => {
  beforeAll(() => setUpAdmin());
  beforeEach(async () => { await resetFirestore(); });

  it('개굴책방 앱 토큰이면 kakao:{회원번호} 사용자를 만들고, 같은 회원번호는 같은 uid로 로그인한다', async () => {
    const { kakao } = fakeKakao();
    const a = fakeAuth();
    const deps = { kakao, auth: a.auth, now: () => Date.now(), settings: settings() };
    expect(await runKakaoSignIn({ accessToken: 'good' }, { appId: 'x' }, '1.1.1.1', deps)).toEqual({ token: 'token:kakao:1234567' });
    expect(await runKakaoSignIn({ accessToken: 'good' }, { appId: 'x' }, '1.1.1.1', deps)).toEqual({ token: 'token:kakao:1234567' });
    expect(a.created()).toBe(1);
  });

  it('다른 앱 토큰·틀린 토큰·형식이 틀린 입력은 거절한다', async () => {
    const { kakao } = fakeKakao();
    const deps = { kakao, auth: fakeAuth().auth, now: () => Date.now(), settings: settings() };
    expect(await codeOf(runKakaoSignIn({ accessToken: 'other' }, {}, '1.1.1.2', deps))).toBe('permission-denied');
    expect(await codeOf(runKakaoSignIn({ accessToken: 'unknown' }, {}, '1.1.1.2', deps))).toBe('unauthenticated');
    expect(await codeOf(runKakaoSignIn({ accessToken: 'a b' }, {}, '1.1.1.2', deps))).toBe('invalid-argument');
    expect(await codeOf(runKakaoSignIn({ accessToken: 'x'.repeat(513) }, {}, '1.1.1.2', deps))).toBe('invalid-argument');
    // App Check 강제면 토큰 없는 요청은 거절한다
    expect(await codeOf(runKakaoSignIn({ accessToken: 'good' }, undefined, '1.1.1.2',
      { ...deps, settings: settings(true) }))).toBe('failed-precondition');
  });

  it('같은 IP에서 1분에 10번을 넘으면 거절하고, 다른 IP는 통과한다', async () => {
    const { kakao } = fakeKakao();
    const deps = { kakao, auth: fakeAuth().auth, now: () => 1_000_000, settings: settings() };
    for (let i = 0; i < SIGN_IN_PER_IP; i++) await runKakaoSignIn({ accessToken: 'good' }, {}, '2.2.2.2', deps);
    expect(await codeOf(runKakaoSignIn({ accessToken: 'good' }, {}, '2.2.2.2', deps))).toBe('resource-exhausted');
    expect(await codeOf(runKakaoSignIn({ accessToken: 'good' }, {}, '3.3.3.3', deps))).toBe('ok');
    // IP 문서에는 마지막 호출 + 1일의 expireAt(TTL)이 있다
    const ipDoc = await readDoc(`rateLimits/ip_${createHash('sha256').update('3.3.3.3').digest('hex').slice(0, 32)}`);
    expect((ipDoc?.expireAt as Timestamp).toMillis()).toBe(1_000_000 + IP_LIMIT_TTL_MS);
    // 사용자 문서(로그인 뒤 함수의 호출 제한)에는 넣지 않는다(TTL이 지우지 않게)
    await consumeRateLimit('user-ttl', 'chatTurn', 5, 1_000_000);
    expect((await readDoc('rateLimits/user-ttl'))?.expireAt).toBeUndefined();
  });

  it('탈퇴는 최근 로그인(5분)이 아니면 다시 로그인을 요청한다', async () => {
    const { kakao } = fakeKakao();
    await seedUser('google-user');
    const now = Date.now();
    expect(await codeOf(runDeleteAccount('google-user', now / 1000 - 600,
      { auth: fakeAuth(['google-user']).auth, kakao, adminKey: ADMIN, researchSecret: RESEARCH, now: () => now }))).toBe('failed-precondition');
    expect(await codeOf(runDeleteAccount('google-user', null,
      { auth: fakeAuth(['google-user']).auth, kakao, adminKey: ADMIN, researchSecret: RESEARCH, now: () => now }))).toBe('failed-precondition');
    expect(await readDoc('users/google-user')).toBeDefined();
  });

  it('탈퇴는 사용자 아래 모든 모음과 서버 전용 경로를 지우고 공용 dossier는 남긴다. 카카오 사용자만 연결을 끊는다', async () => {
    const db = getFirestore();
    const { kakao, unlinked } = fakeKakao();
    await seedUser('kakao:1234567');
    await seedUser('google-user');
    await db.doc('requests/other_req').set({ status: 'done' });
    await db.doc('bookDossiers/9788936433598').set({ status: 'ready' });
    const a = fakeAuth(['kakao:1234567', 'google-user']);
    const now = Date.now();
    expect(await runDeleteAccount('kakao:1234567', now / 1000 - 30, { auth: a.auth, kakao, adminKey: ADMIN, researchSecret: RESEARCH, now: () => now }))
      .toEqual({ deleted: true, kakaoUnlinked: true });
    for (const path of ['users/kakao:1234567', 'users/kakao:1234567/books/b1', 'users/kakao:1234567/sessions/s1/messages/000000',
      'users/kakao:1234567/memoryChunks/c1', 'users/kakao:1234567/recommendations/r1',
      'users/kakao:1234567/bookNotes/b1/predictions/p1', 'rateLimits/kakao:1234567', 'requests/kakao:1234567_req1',
      `researchArchive/${archiveId(researchKey('kakao:1234567', RESEARCH), 's1')}`]) {
      expect(await readDoc(path), path).toBeUndefined();
    }
    expect(await readDoc('bookDossiers/9788936433598')).toBeDefined();
    expect(await readDoc('requests/other_req')).toBeDefined();
    expect(await readDoc('users/google-user/books/b1')).toBeDefined(); // 다른 사용자는 그대로
    expect(await readDoc(`researchArchive/${archiveId(researchKey('google-user', RESEARCH), 's1')}`)).toBeDefined();
    expect(unlinked).toEqual(['1234567']);
    expect(a.users.has('kakao:1234567')).toBe(false);
    await runDeleteAccount('google-user', now / 1000, { auth: a.auth, kakao, adminKey: ADMIN, researchSecret: RESEARCH, now: () => now });
    expect(unlinked).toEqual(['1234567']); // 구글 사용자는 카카오 연결 끊기를 부르지 않는다
    expect(a.users.has('google-user')).toBe(false);
  });

  it('연결 해제 웹훅은 어드민 키 헤더가 맞을 때만 그 카카오 사용자 데이터를 지운다(연결 끊기는 부르지 않음)', async () => {
    await seedUser('kakao:1234567');
    const a = fakeAuth(['kakao:1234567']);
    const params = { app_id: String(KAKAO_APP_ID), user_id: '1234567', referrer_type: 'UNLINK_FROM_APPS' };
    expect(await runUnlinkWebhook('KakaoAK wrong-key', params, { auth: a.auth, adminKey: ADMIN, researchSecret: RESEARCH })).toBe(401);
    expect(await runUnlinkWebhook('', params, { auth: a.auth, adminKey: ADMIN, researchSecret: RESEARCH })).toBe(401);
    expect(await readDoc('users/kakao:1234567')).toBeDefined();
    expect(await runUnlinkWebhook(`KakaoAK ${ADMIN}`, { ...params, app_id: '1' }, { auth: a.auth, adminKey: ADMIN, researchSecret: RESEARCH })).toBe(400);
    expect(await runUnlinkWebhook(`KakaoAK ${ADMIN}`, params, { auth: a.auth, adminKey: ADMIN, researchSecret: RESEARCH })).toBe(200);
    expect(await readDoc('users/kakao:1234567/books/b1')).toBeUndefined();
    expect(a.users.has('kakao:1234567')).toBe(false);
  });
});
