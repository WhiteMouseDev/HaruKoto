import '../data/gemini_live_service.dart';

class VoiceCallLiveEventBinder {
  const VoiceCallLiveEventBinder({
    required this.service,
    required this.isActive,
    required this.onStateChange,
    required this.onAiTextDelta,
    required this.onTranscriptEntry,
    required this.onError,
    this.onFirstGreetingPlaybackChanged,
    this.onFirstGreetingPlayingChanged,
    this.onMicrophoneStarted,
    this.onMicrophoneInterrupted,
  });

  final GeminiLiveService service;
  final bool Function() isActive;
  final void Function(GeminiLiveState state) onStateChange;
  final void Function(String text) onAiTextDelta;
  final void Function(TranscriptEntry entry) onTranscriptEntry;
  final void Function(String message) onError;
  final void Function(bool)? onFirstGreetingPlaybackChanged;
  final void Function(bool)? onFirstGreetingPlayingChanged;
  final void Function()? onMicrophoneStarted;
  final void Function()? onMicrophoneInterrupted;

  void bind() {
    service.onStateChange = (liveState) {
      if (!isActive()) return;
      onStateChange(liveState);
    };

    service.onAiTextDelta = (text) {
      if (!isActive()) return;
      onAiTextDelta(text);
    };

    service.onTranscriptEntry = (entry) {
      if (!isActive()) return;
      onTranscriptEntry(entry);
    };

    service.onError = (message) {
      if (!isActive()) return;
      onError(message);
    };
    service.onFirstGreetingPlaybackChanged = (confirmed) {
      if (!isActive()) return;
      onFirstGreetingPlaybackChanged?.call(confirmed);
    };
    service.onFirstGreetingPlayingChanged = (playing) {
      if (!isActive()) return;
      onFirstGreetingPlayingChanged?.call(playing);
    };
    service.onMicrophoneStarted = () {
      if (!isActive()) return;
      onMicrophoneStarted?.call();
    };
    service.onMicrophoneInterrupted = () {
      if (!isActive()) return;
      onMicrophoneInterrupted?.call();
    };
  }
}
