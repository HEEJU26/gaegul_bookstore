import { readFileSync } from 'node:fs';
import { getFirestore } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { archiveId, archiveSession, ArchiveDeps, deleteUserResearch, RESEARCH_CONSENT_VERSION, researchKey }
  from '../../src/research/archive';
import { consentDecision, insightDecision } from '../../src/research/triggers';
import { readDoc, resetFirestore, setUpAdmin } from './helpers';

// 작성: 2026-12-09 19:12 · 박건준
// 목적: 연구 보관을 확인한다. 동의한 사용자만 보관하고, 위기 세션·감상 없는
//       세션은 빼고, 가명처리하고(uid·닉네임 없음), 동의 철회·탈퇴 때 찾기 키로
//       지운다. 앱의 동의 버전과 서버 버전이 같은지도 본다.

const SECRET = 'test-research-key';
const NOW = Date.UTC(2026, 11, 9, 3, 0);
const deps: ArchiveDeps = { secret: SECRET, now: () => NOW, displayName: async () => '박독서' };

/** 사용자 문서와 끝난 세션 하나(메시지 넷)를 넣는다 */
async function seed(uid: string, opts: { agreed?: boolean; version?: string; session?: Record<string, unknown>;
    userText?: string } = {}) {
  const db = getFirestore();
  await db.doc(`users/${uid}`).set({ nickname: '개굴러버',
    consents: { research: { agreed: opts.agreed ?? true, version: opts.version ?? RESEARCH_CONSENT_VERSION } } });
  await db.doc(`users/${uid}/sessions/s1`).set({ status: 'ended', bookTitle: '채식주의자', author: '한강',
    date: '2026-12-09', mode: 'daily', tone: 'soft', turnCount: 1, ...opts.session });
  const messages = [
    { role: 'assistant', content: '개굴러버, 오늘 읽은 부분 어땠어?', kind: 'greeting', order: 0 },
    { role: 'user', content: opts.userText ?? '영혜가 고기를 거부하는 장면이 오래 남았어. 내 메일 me@test.com 으로 적어 둘게',
      kind: 'answer', order: 1 },
    { role: 'assistant', content: '그 장면이 왜 남았는지 더 듣고 싶어.', kind: 'reply', order: 2 },
    { role: 'assistant', content: '109에 전화해 줘', kind: 'crisis', order: 3 },
  ];
  for (const m of messages) {
    await db.doc(`users/${uid}/sessions/s1/messages/${String(m.order).padStart(6, '0')}`).set(m);
  }
}

const archivePath = (uid: string, sessionId = 's1') => `researchArchive/${archiveId(researchKey(uid, SECRET), sessionId)}`;

describe('연구 보관', () => {
  beforeAll(setUpAdmin);
  beforeEach(resetFirestore);

  it('동의한 사용자의 끝난 세션을 가명처리해 보관한다(uid·닉네임 없음, 달까지만)', async () => {
    await seed('u1');
    expect((await archiveSession('u1', 's1', deps)).status).toBe('saved');
    const doc = await readDoc(archivePath('u1'));
    expect(doc).toBeDefined();
    const json = JSON.stringify(doc);
    expect(json).not.toContain('u1"');
    expect(json).not.toContain('개굴러버');
    expect(json).not.toContain('me@test.com');
    expect(doc?.researchKey).toBe(researchKey('u1', SECRET));
    expect(doc?.month).toBe('2026-12');
    expect(doc?.book).toEqual({ title: '채식주의자', author: '한강' });
    expect(doc?.tone).toBe('soft');
    expect(doc?.turns).toEqual([
      { role: 'gaegul', text: '사용자, 오늘 읽은 부분 어땠어?' },
      { role: 'user', text: '영혜가 고기를 거부하는 장면이 오래 남았어. 내 메일 [이메일] 으로 적어 둘게' },
      { role: 'gaegul', text: '그 장면이 왜 남았는지 더 듣고 싶어.' },
    ]);
    // 3년 뒤 TTL
    expect(doc?.expireAt.toDate().toISOString()).toBe('2029-12-09T03:00:00.000Z');
  });

  it('동의하지 않았거나 옛 버전 동의면 보관하지 않는다', async () => {
    await seed('u2', { agreed: false });
    expect((await archiveSession('u2', 's1', deps)).status).toBe('no-consent');
    await seed('u3', { version: '2026-12-01' });
    expect((await archiveSession('u3', 's1', deps)).status).toBe('no-consent');
    expect(await readDoc(archivePath('u2'))).toBeUndefined();
    expect(await readDoc(archivePath('u3'))).toBeUndefined();
  });

  it('위기 세션과 실제 감상이 없는 세션은 보관하지 않는다', async () => {
    await seed('u4', { session: { crisisFlagged: true } });
    expect((await archiveSession('u4', 's1', deps)).status).toBe('skipped');
    await seed('u5', { session: { crisisLevelMax: 2 } });
    expect((await archiveSession('u5', 's1', deps)).status).toBe('skipped');
    await seed('u6', { userText: '응' });
    expect((await archiveSession('u6', 's1', deps)).status).toBe('skipped');
    for (const uid of ['u4', 'u5', 'u6']) expect(await readDoc(archivePath(uid))).toBeUndefined();
  });

  it('비밀 키가 없으면 아무것도 하지 않는다', async () => {
    await seed('u7');
    expect((await archiveSession('u7', 's1', { ...deps, secret: '' })).status).toBe('no-key');
  });

  it('동의 철회·탈퇴 때 그 사용자 보관 문서만 지운다', async () => {
    await seed('u8');
    await seed('u9');
    await archiveSession('u8', 's1', deps);
    await archiveSession('u9', 's1', deps);
    expect(await deleteUserResearch('u8', SECRET)).toBe(1);
    expect(await readDoc(archivePath('u8'))).toBeUndefined();
    expect(await readDoc(archivePath('u9'))).toBeDefined();
  });

  it('트리거 판단: 끝날 때 보관, 위기·삭제는 지움, 동의가 꺼지면 지움', () => {
    expect(insightDecision({ status: 'active' }, { status: 'ended' })).toBe('archive');
    expect(insightDecision({ status: 'ended' }, { status: 'ended', turnCount: 3 })).toBe('ignore');
    expect(insightDecision({ status: 'active' }, { status: 'active', crisisFlagged: true })).toBe('delete');
    expect(insightDecision({ status: 'active', crisisFlagged: true }, { status: 'ended', crisisFlagged: true }))
      .toBe('ignore');
    expect(insightDecision({ status: 'ended' }, undefined)).toBe('delete');
    const on = { consents: { research: { agreed: true, version: RESEARCH_CONSENT_VERSION } } };
    const off = { consents: { research: { agreed: false, version: RESEARCH_CONSENT_VERSION } } };
    expect(consentDecision(on, off)).toBe(true);
    expect(consentDecision(on, undefined)).toBe(true);
    expect(consentDecision(on, on)).toBe(false);
    expect(consentDecision(off, on)).toBe(false);
  });

  it('서버 동의 버전은 앱 consentVersions의 research와 같다', () => {
    const dart = readFileSync(new URL('../../../lib/features/auth/signup_store.dart', import.meta.url), 'utf8');
    expect(dart).toMatch(new RegExp(`'research':\\s*'${RESEARCH_CONSENT_VERSION}'`));
  });
});
