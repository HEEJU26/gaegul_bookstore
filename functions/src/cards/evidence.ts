import { getFirestore, QueryDocumentSnapshot } from 'firebase-admin/firestore';
import { ChatMessage } from '../chat/turn_rules';
import { isIndexableAnswer, questionPart } from '../memory/chunker';

/**
 * 작성: 2026-12-01 02:00 · 박건준
 * 목적: 이야기 카드의 근거를 모은다. 카드는 사용자가 실제로 한 말로만 쓰므로
 *       세션 메시지에서 실제 감상(기억 청크와 같은 기준, `isIndexableAnswer`)만
 *       고르고, 사용자 생각으로 쓰면 안 되는 글(개굴이 말·선택지 문구)을 따로
 *       모은다.
 *       - 위기 세션(`crisisFlagged`)은 근거로 쓰지 않는다
 *       - "그건 좀 달라"(부정한 연결)는 조작이라 감상에서 빠진다
 * 근거: 기획 — 최종기획서 4-2 작성 원칙 "사용자가 실제로 한 말만", 09단계 결정
 *       "근거: 그날 그 책 세션들의 실제 감상만. 08 청크 판단과 같은 기준"
 */

/**
 * 작성: 2026-12-01 02:00 · 박건준
 * 클래스: Material
 * 목적: 카드 근거가 되는 사용자 말 하나.
 *       - id: 프롬프트에서 가리키는 번호(m1, m2 …, 시간 순)
 *       - question: 바로 앞 개굴이 질문(맥락용, 사용자 생각 아님)
 *       - said: 사용자가 한 말 원문
 *       - bookmarkPercent: 그 하루 카드의 책갈피 %(책 카드 타임라인용)
 */
export interface Material {
  id: string;
  sessionId: string;
  order: number;
  date: string;
  entryId: string | null;
  mode: string;
  question: string;
  said: string;
  bookmarkPercent?: number | null;
}

/**
 * 작성: 2026-12-01 02:00 · 박건준
 * 클래스: Evidence
 * 목적: 모은 근거.
 *       - materials: 실제 감상(시간 순)
 *       - forbidden: 사용자 생각으로 쓰면 안 되는 글(개굴이 말 전체, 선택지
 *         문구). 사용자가 고른 선택지는 사용자 말에도 있어 허용된다
 *       - sources: 세션별 실제 감상 수(바뀌지 않았으면 다시 만들지 않는다)
 *       - sessionIds: 근거로 쓴 세션(위기 세션 제외)
 */
export interface Evidence {
  materials: Material[];
  forbidden: string[];
  sources: Record<string, number>;
  sessionIds: string[];
}

/**
 * 작성: 2026-12-01 02:00 · 박건준
 * 함수: collectEvidence
 * 목적: 세션 문서들에서 근거를 모은다. 세션은 날짜·만든 순서로 정렬하고,
 *       메시지는 순서대로 읽는다.
 * 인자: uid — 사용자 id
 *       sessions — 세션 문서
 *       bookmarks — 하루 카드 id → 책갈피 %(책 카드에서만)
 * 반환: 근거
 */
export async function collectEvidence(uid: string, sessions: QueryDocumentSnapshot[],
    bookmarks: Record<string, number | null> = {}): Promise<Evidence> {
  const db = getFirestore();
  const usable = sessions.filter((s) => s.get('crisisFlagged') !== true)
    .sort((a, b) => String(a.get('date') ?? '').localeCompare(String(b.get('date') ?? '')) ||
      (a.createTime?.toMillis() ?? 0) - (b.createTime?.toMillis() ?? 0));
  const materials: Material[] = [];
  const forbidden: string[] = [];
  const sources: Record<string, number> = {};
  for (const session of usable) {
    const messages = (await db.collection(`users/${uid}/sessions/${session.id}/messages`).orderBy('order').get())
      .docs.map((d) => d.data() as ChatMessage);
    let question = '';
    let count = 0;
    for (const m of messages) {
      if (m.role === 'assistant') {
        question = m.kind === 'crisis' ? '' : questionPart(m.content ?? '');
        forbidden.push(...[m.greeting, m.content].filter((t): t is string => typeof t === 'string' && !!t.trim()));
        forbidden.push(...(m.choices ?? []).map((c) => c.label));
        continue;
      }
      if (!isIndexableAnswer(m)) continue;
      count++;
      const entryId = typeof session.get('entryId') === 'string' ? session.get('entryId') as string : null;
      materials.push({ id: `m${materials.length + 1}`, sessionId: session.id, order: m.order,
        date: String(session.get('date') ?? ''), entryId, mode: String(session.get('mode') ?? 'daily'),
        question, said: m.content.trim(), bookmarkPercent: entryId ? bookmarks[entryId] ?? null : null });
    }
    sources[session.id] = count;
  }
  return { materials, forbidden, sources, sessionIds: usable.map((s) => s.id) };
}
