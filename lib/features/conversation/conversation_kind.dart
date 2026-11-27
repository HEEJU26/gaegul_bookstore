/// 작성: 기존 개발팀
/// 변수: freeConversationIdPrefix
/// 목적: 책 없는 대화의 이야기 id 앞에 붙이는 예약어. 기존 `reviews` 규칙(본인만
///       읽고 쓰기)을 그대로 쓰면서 책 대화와 구분한다. 이 대화는 `books`
///       문서를 만들지 않는다.
///       최종기획서에서 삭제 결정(03단계 제거 예정).
const freeConversationIdPrefix = 'free_';

/// 작성: 기존 개발팀
/// 변수: freeConversationTitle
/// 목적: 책 없는 대화 이야기의 책 제목 자리에 넣는 이름.
///       최종기획서에서 삭제 결정(03단계 제거 예정).
const freeConversationTitle = '개굴이와 자유 대화';

/// 작성: 기존 개발팀
/// 함수: isFreeConversation
/// 목적: 이야기 id가 책 없는 대화인지 판단한다.
///       최종기획서에서 삭제 결정(03단계 제거 예정).
/// 인자: reviewId — 이야기 id
/// 반환: `free_`로 시작하면 true
bool isFreeConversation(String reviewId) =>
    reviewId.startsWith(freeConversationIdPrefix);
