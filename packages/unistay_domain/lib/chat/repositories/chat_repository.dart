abstract interface class ChatRepository {
  Future<void> sendMessage(String conversationId, String text);
}
