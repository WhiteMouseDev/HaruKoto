import 'package:flutter/material.dart';

import '../data/models/chat_message_model.dart';
import '../data/models/feedback_model.dart';
import 'conversation_feedback_page.dart';

MaterialPageRoute<void> conversationFeedbackRoute({
  required String conversationId,
  FeedbackSummary? initialFeedback,
  String? initialFeedbackError,
  VoidCallback? onRetryVoiceCall,
  List<VocabularyItem>? vocabulary,
  bool isScenarioPractice = false,
}) {
  return MaterialPageRoute(
    builder: (_) => ConversationFeedbackPage(
      conversationId: conversationId,
      initialFeedback: initialFeedback,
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
}) {
  final route = conversationFeedbackRoute(
    conversationId: conversationId,
    initialFeedback: initialFeedback,
    initialFeedbackError: initialFeedbackError,
    onRetryVoiceCall: onRetryVoiceCall,
    vocabulary: vocabulary,
    isScenarioPractice: isScenarioPractice,
  );
  final navigator = Navigator.of(context);
  if (replace) {
    navigator.pushReplacement(route);
    return;
  }
  navigator.push(route);
}
