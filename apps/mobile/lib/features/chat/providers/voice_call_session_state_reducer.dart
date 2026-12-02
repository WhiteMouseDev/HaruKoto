import '../data/gemini_live_transcript.dart';
import 'voice_call_live_state_coordinator.dart';
import 'voice_call_session_state.dart';

class VoiceCallSessionStateReducer {
  const VoiceCallSessionStateReducer();

  VoiceCallSessionState fail(
    VoiceCallSessionState state,
    String? errorMessage, {
    bool canRetry = true,
  }) {
    return state.copyWith(
      status: VoiceCallStatus.error,
      firstGreetingPlaybackConfirmed: false,
      firstGreetingPlaying: false,
      microphoneStarted: false,
      errorMessage: errorMessage,
      canRetryConnection: canRetry,
    );
  }

  VoiceCallSessionState toggleMute(VoiceCallSessionState state) {
    return state.copyWith(isMuted: !state.isMuted);
  }

  VoiceCallSessionState toggleSubtitle(VoiceCallSessionState state) {
    return state.copyWith(showSubtitle: !state.showSubtitle);
  }

  VoiceCallSessionState applyLiveTransition(
    VoiceCallSessionState state,
    VoiceCallLiveStateTransition transition,
  ) {
    final connected = transition.status == VoiceCallStatus.connected;
    return state.copyWith(
      status: transition.status,
      firstGreetingPlaybackConfirmed:
          connected && state.firstGreetingPlaybackConfirmed,
      firstGreetingPlaying: connected && state.firstGreetingPlaying,
      // Reconnecting the transport alone does not stop native recording.
      microphoneStarted: state.microphoneStarted &&
          (connected || transition.status == VoiceCallStatus.connecting),
      hasConnected: state.hasConnected || connected,
      errorMessage: transition.clearErrorMessage ? null : state.errorMessage,
    );
  }

  VoiceCallSessionState appendAiTextDelta(
    VoiceCallSessionState state,
    String text,
  ) {
    return state.copyWith(
      currentAiText: state.receivingAiText ? state.currentAiText + text : text,
      firstGreetingPlaybackConfirmed: false,
      receivingAiText: true,
    );
  }

  VoiceCallSessionState applyTranscriptEntry(
    VoiceCallSessionState state,
    TranscriptEntry entry,
  ) {
    if (entry.role != 'assistant') return state;
    return state.copyWith(currentAiText: entry.text, receivingAiText: false);
  }

  VoiceCallSessionState setErrorMessage(
    VoiceCallSessionState state,
    String message,
  ) {
    return state.copyWith(errorMessage: message);
  }

  VoiceCallSessionState incrementDuration(VoiceCallSessionState state) {
    return state.copyWith(
      callDurationSeconds: state.callDurationSeconds + 1,
    );
  }
}
