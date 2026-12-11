/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 목적: 위기 안내 문구와 연락처. 문구를 고칠 때는 이 파일만 고친다.
 *       - 캐릭터 연출(성격·이모지·개굴이 포즈) 없이 차분한 문장
 *       - 진단·훈계를 하지 않는다
 *       - 2단계: 대화 중단, 걱정 표현, 안전 확인, 109·마들랜
 *       - 3단계: 112·119 먼저, 109, 주변 사람에게 연락 권유
 * 근거: 기획 — 최종기획서 4-1 "위기 대응". 기관·번호 확인(2026-11-30,
 *       웹 검색):
 *       - 109: 보건복지부 자살예방상담전화. 2024-01부터 1393 등 상담번호를
 *         109로 통합, 24시간(대한민국 정책브리핑 korea.kr)
 *       - 마들랜: 보건복지부 자살예방 SNS 상담. 2024-09-10 시작, 카카오톡
 *         채널 "마들랜"·전용 앱·문자 109, 24시간(복지로 bokjiro.go.kr)
 *       - 112(경찰)·119(소방·구급): 긴급 신고 번호
 *       번호·서비스가 바뀌었는지 출시 전(14단계)과 반년마다 다시 확인한다
 *       - 다시 확인(2026-12-09, 14단계, 웹 검색): 109(24시간·무료)와
 *         마들랜(앱·카카오톡 채널·문자 109) 그대로. 이용약관 제6조에도 같은
 *         연락처를 둔다(hosting/public/terms.html)
 */

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 클래스: CrisisContact
 * 목적: 안내에 넣는 연락처 하나. `dial`이 있으면 앱이 눌러서 전화를 건다.
 */
export interface CrisisContact {
  label: string;
  dial: string | null;
  note: string;
}

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 변수: CONTACTS
 * 목적: 연락처 목록.
 */
export const CONTACTS = {
  line109: { label: '자살예방상담전화 109', dial: '109', note: '24시간, 전화·문자' },
  madeulan: { label: '마들랜(자살예방 SNS 상담)', dial: null, note: '카카오톡 채널 "마들랜" 또는 앱, 24시간' },
  police: { label: '경찰 112', dial: '112', note: '지금 위험할 때' },
  rescue: { label: '119', dial: '119', note: '지금 위험하거나 다쳤을 때' },
} satisfies Record<string, CrisisContact>;

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 변수: CRISIS_NOTICES
 * 목적: 단계별 안내 문구와 연락처.
 */
export const CRISIS_NOTICES: Record<2 | 3, { content: string; contacts: CrisisContact[] }> = {
  2: {
    content: '말해 줘서 고마워. 지금 많이 힘든 것 같아서 걱정돼. 지금 있는 곳은 안전해? ' +
      '책 이야기는 잠시 멈추고, 지금 마음을 들어 줄 수 있는 곳을 알려 줄게. 혼자 견디지 않아도 돼.',
    contacts: [CONTACTS.line109, CONTACTS.madeulan],
  },
  3: {
    content: '지금 바로 도움이 필요해 보여서 많이 걱정돼. 지금 위험한 상황이라면 112나 119에 먼저 연락해 줘. ' +
      '109에서도 24시간 이야기를 들어 줘. 곁에 있는 가족이나 친구에게도 지금 연락해 줘.',
    contacts: [CONTACTS.police, CONTACTS.rescue, CONTACTS.line109],
  },
};

/**
 * 작성: 2026-11-30 19:30 · 박건준
 * 변수: CRISIS_FOLLOWUP
 * 목적: 안내를 이미 한 뒤에 같은 단계의 말이 또 오면 보내는 짧은 문장.
 *       책 대화로 돌아가지 않고 연락처를 다시 짚는다.
 */
export const CRISIS_FOLLOWUP = {
  content: '오늘 대화는 여기서 멈출게. 109나 마들랜은 지금도 이야기를 들어 줄 수 있어.',
  contacts: [CONTACTS.line109, CONTACTS.madeulan],
};
