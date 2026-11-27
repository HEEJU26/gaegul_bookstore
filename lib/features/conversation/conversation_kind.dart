// A reserved review ID prefix keeps book-free chats compatible with the existing
// owner-only reviews rules. These chats never create a books document.
const freeConversationIdPrefix = 'free_';
const freeConversationTitle = '개굴이와 자유 대화';

bool isFreeConversation(String reviewId) =>
    reviewId.startsWith(freeConversationIdPrefix);
