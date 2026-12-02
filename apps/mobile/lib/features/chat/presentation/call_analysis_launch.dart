import 'package:flutter/material.dart';

import '../data/models/feedback_model.dart';
import '../providers/voice_call_session_provider.dart';
import 'call_analyzing_page.dart';

MaterialPageRoute<void> callAnalysisRoute(
  VoiceCallAnalysisRequest request, {
  ValueChanged<FeedbackSummary>? onFeedbackReady,
}) {
  return MaterialPageRoute(
    builder: (_) => CallAnalyzingPage(
      request: request,
      onFeedbackReady: onFeedbackReady,
    ),
  );
}

void openCallAnalysisPage(
  BuildContext context,
  VoiceCallAnalysisRequest request,
) {
  Navigator.of(context).pushReplacement(callAnalysisRoute(request));
}
