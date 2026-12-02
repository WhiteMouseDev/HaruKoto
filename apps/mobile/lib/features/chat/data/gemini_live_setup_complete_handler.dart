import 'dart:async';

import 'gemini_live_events.dart';
import 'gemini_live_greeting_sender.dart';
import 'gemini_live_reconnect_coordinator.dart';

enum _GreetingPhase {
  waitingForSetup,
  preparingPlayback,
  waitingForTurn,
  waitingForPlayback,
  confirmed,
  finished,
}

class GeminiLiveSetupCompleteHandler {
  GeminiLiveSetupCompleteHandler({
    required GeminiLiveReconnectCoordinator reconnectCoordinator,
    required GeminiLiveGreetingSender greetingSender,
    required Future<bool> Function() preparePlayback,
    required Future<bool> Function() waitForPlaybackCompletion,
    Future<bool> Function()? waitForPlaybackStart,
    required Future<void> Function() startRecording,
    required void Function(GeminiLiveState state) emitState,
    required bool Function() isActive,
    required void Function(bool) onFirstGreetingPlaybackChanged,
    void Function(bool)? onFirstGreetingPlayingChanged,
    Duration greetingTimeout = const Duration(seconds: 8),
  })  : _reconnectCoordinator = reconnectCoordinator,
        _greetingSender = greetingSender,
        _preparePlayback = preparePlayback,
        _waitForPlaybackCompletion = waitForPlaybackCompletion,
        _waitForPlaybackStart = waitForPlaybackStart,
        _startRecording = startRecording,
        _emitState = emitState,
        _isActive = isActive,
        _onFirstGreetingPlaybackChanged = onFirstGreetingPlaybackChanged,
        _onFirstGreetingPlayingChanged = onFirstGreetingPlayingChanged,
        _greetingTimeout = greetingTimeout;

  final GeminiLiveReconnectCoordinator _reconnectCoordinator;
  final GeminiLiveGreetingSender _greetingSender;
  final Future<bool> Function() _preparePlayback;
  final Future<bool> Function() _waitForPlaybackCompletion;
  final Future<bool> Function()? _waitForPlaybackStart;
  final Future<void> Function() _startRecording;
  final void Function(GeminiLiveState state) _emitState;
  final bool Function() _isActive;
  final void Function(bool) _onFirstGreetingPlaybackChanged;
  final void Function(bool)? _onFirstGreetingPlayingChanged;
  final Duration _greetingTimeout;
  Timer? _greetingTimer;
  bool _recordingRequested = false;
  bool _canConfirmGreeting = true;
  bool _receivedGreetingAudio = false;
  bool _greetingPlaying = false;
  _GreetingPhase _phase = _GreetingPhase.waitingForSetup;

  void handle() {
    if (!_isActive() || _reconnectCoordinator.isConnected) return;
    final firstSetup = _phase == _GreetingPhase.waitingForSetup;
    if (firstSetup) _phase = _GreetingPhase.preparingPlayback;
    _reconnectCoordinator.markConnected();
    _emitState(GeminiLiveState.connected);
    if (!_isActive()) return;
    if (firstSetup) {
      if (_phase != _GreetingPhase.preparingPlayback) return;
      unawaited(_preparePlaybackAndSendGreeting());
    } else {
      // The first greeting's turnComplete may have been lost when the previous
      // connection closed. A resumed session can be waiting for user input.
      _startRecordingWithoutConfirmation();
    }
  }

  void handleModelTurnComplete() {
    if (_phase != _GreetingPhase.waitingForTurn) return;
    if (!_canConfirmGreeting || !_receivedGreetingAudio) {
      _startRecordingWithoutConfirmation();
      return;
    }
    _phase = _GreetingPhase.waitingForPlayback;
    unawaited(_confirmGreetingPlayback());
  }

  void handleModelAudio() {
    if (_phase == _GreetingPhase.waitingForTurn) {
      if (!_receivedGreetingAudio && _canConfirmGreeting) {
        unawaited(_confirmGreetingPlaybackStart());
      }
      _receivedGreetingAudio = true;
      return;
    }
    handleModelOutput();
  }

  void handleModelOutput() {
    if (_phase == _GreetingPhase.waitingForPlayback ||
        _phase == _GreetingPhase.confirmed) {
      _startRecordingWithoutConfirmation();
    }
  }

  void handleLearnerRequest() {
    // An overlapping instruction makes the model turn ambiguous.
    _canConfirmGreeting = false;
    _setGreetingPlaying(false);
    handleModelOutput();
  }

  void handleModelInterrupted() {
    if (_phase == _GreetingPhase.waitingForSetup ||
        _phase == _GreetingPhase.finished) {
      return;
    }
    _startRecordingWithoutConfirmation();
  }

  Future<void> _confirmGreetingPlayback() async {
    var played = false;
    try {
      played = await _waitForPlaybackCompletion();
    } catch (_) {
      // An unavailable or failed playback signal can't confirm readiness.
    }
    if (_phase != _GreetingPhase.waitingForPlayback) return;
    if (!played ||
        !_canConfirmGreeting ||
        !_isActive() ||
        !_reconnectCoordinator.isConnected) {
      _startRecordingWithoutConfirmation();
      return;
    }
    _cancelGreetingTimer();
    _phase = _GreetingPhase.confirmed;
    _setGreetingPlaying(false);
    _onFirstGreetingPlaybackChanged(true);
    _startRecordingOnce();
  }

  Future<void> _confirmGreetingPlaybackStart() async {
    final waitForPlaybackStart = _waitForPlaybackStart;
    if (waitForPlaybackStart == null) return;
    try {
      final started = await waitForPlaybackStart();
      if (started &&
          _canConfirmGreeting &&
          _isActive() &&
          _reconnectCoordinator.isConnected &&
          (_phase == _GreetingPhase.waitingForTurn ||
              _phase == _GreetingPhase.waitingForPlayback)) {
        _setGreetingPlaying(true);
      }
    } catch (_) {
      // The listening cue requires a native render acknowledgement.
    }
  }

  void _setGreetingPlaying(bool playing) {
    if (_greetingPlaying == playing) return;
    _greetingPlaying = playing;
    _onFirstGreetingPlayingChanged?.call(playing);
  }

  void _startRecordingWithoutConfirmation() {
    cancelPendingGreeting();
    _startRecordingOnce();
  }

  void _startRecordingOnce() {
    if (_recordingRequested ||
        !_isActive() ||
        !_reconnectCoordinator.isConnected) {
      return;
    }
    _recordingRequested = true;
    unawaited(_startRecording());
  }

  Future<void> _preparePlaybackAndSendGreeting() async {
    if (!await _preparePlayback() ||
        _phase != _GreetingPhase.preparingPlayback ||
        !_isActive() ||
        !_reconnectCoordinator.isConnected) {
      return;
    }
    // Keep the existing fallback deadline even if server generation finishes
    // but native playback can't be confirmed in time.
    _greetingTimer =
        Timer(_greetingTimeout, _startRecordingWithoutConfirmation);
    _phase = _GreetingPhase.waitingForTurn;
    if (!_greetingSender.send()) _canConfirmGreeting = false;
  }

  void cancelPendingGreeting() {
    _cancelGreetingTimer();
    if (_phase == _GreetingPhase.waitingForSetup ||
        _phase == _GreetingPhase.finished) {
      return;
    }
    final wasConfirmed = _phase == _GreetingPhase.confirmed;
    _phase = _GreetingPhase.finished;
    _setGreetingPlaying(false);
    if (wasConfirmed) _onFirstGreetingPlaybackChanged(false);
  }

  void _cancelGreetingTimer() {
    _greetingTimer?.cancel();
    _greetingTimer = null;
  }
}
