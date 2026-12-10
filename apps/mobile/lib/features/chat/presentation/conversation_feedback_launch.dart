import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/current_account_provider.dart';

import '../data/models/chat_message_model.dart';
import '../data/models/feedback_model.dart';
import 'conversation_feedback_page.dart';

MaterialPageRoute<void> conversationFeedbackRoute(
  BuildContext context, {
  required String conversationId,
  FeedbackSummary? initialFeedback,
  String? initialFeedbackError,
  VoidCallback? onRetryVoiceCall,
  List<VocabularyItem>? vocabulary,
  bool isScenarioPractice = false,
  String? ownerAccountId,
}) {
  final owner = ownerAccountId ??
      ProviderScope.containerOf(context, listen: false)
          .read(currentAccountIdProvider);
  return MaterialPageRoute(
    builder: (_) => ConversationFeedbackPage(
      conversationId: conversationId,
      initialFeedback: initialFeedback,
      ownerAccountId: owner,
      initialFeedbackError: initialFeedbackError,
      onRetryVoiceCall: onRetryVoiceCall,
      vocabulary: vocabulary,
      isScenarioPractice: isScenarioPractice,
    ),
  );
}

void openConversationFeedbackPage(
  BuildContext context, {
  required String conversationId,
  FeedbackSummary? initialFeedback,
  String? initialFeedbackError,
  VoidCallback? onRetryVoiceCall,
  List<VocabularyItem>? vocabulary,
  bool isScenarioPractice = false,
  bool replace = false,
  String? ownerAccountId,
}) {
  final route = conversationFeedbackRoute(
    context,
    conversationId: conversationId,
    initialFeedback: initialFeedback,
    initialFeedbackError: initialFeedbackError,
    onRetryVoiceCall: onRetryVoiceCall,
    vocabulary: vocabulary,
    isScenarioPractice: isScenarioPractice,
    ownerAccountId: ownerAccountId,
  );
  final navigator = Navigator.of(context);
  if (replace) {
    navigator.pushReplacement(route);
    return;
  }
  navigator.push(route);
}
