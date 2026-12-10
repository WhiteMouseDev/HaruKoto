import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/feedback_model.dart';
import '../data/models/chat_response_models.dart';
import 'chat_provider.dart';

typedef ConversationReadKey = ({String ownerAccountId, String conversationId});

final conversationDetailProvider = FutureProvider.autoDispose
    .family<AccountChatRead<ConversationDetail>, ConversationReadKey>(
  (ref, key) => readAccountChat(
      ref, (repository) => repository.fetchConversation(key.conversationId),
      expectedOwnerAccountId: key.ownerAccountId),
  retry: (_, __) => null,
);

final conversationFeedbackProvider = FutureProvider.autoDispose
    .family<AccountChatRead<FeedbackSummary?>, ConversationReadKey>(
  (ref, key) => readAccountChat(
      ref,
      (repository) async =>
          (await repository.fetchConversation(key.conversationId))
              .feedbackSummary,
      expectedOwnerAccountId: key.ownerAccountId),
  retry: (_, __) => null,
);
