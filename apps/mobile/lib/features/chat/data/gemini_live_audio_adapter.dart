import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:record/record.dart';

import 'gemini_live_audio_environment.dart';
import 'gemini_live_audio_output_gate.dart';
import 'gemini_live_native_pcm_output.dart';

typedef GeminiLiveAudioOutputSetup = Future<void> Function({
  required int sampleRate,
  required int channelCount,
});
typedef GeminiLiveAudioThresholdSetter = Future<void> Function(int threshold);
typedef GeminiLiveAudioOutputFeed = Future<void> Function(PcmArrayInt16 buffer);
typedef GeminiLiveAudioOutputRelease = Future<void> Function();
typedef GeminiLiveAudioOutputSupportChecker = bool Function();

enum GeminiLiveAudioStartResult {
  started,
  permissionDenied,
  permissionCheckFailed,
  unavailable,
}

enum GeminiLiveAudioPlaybackPrepareResult {
  ready,
  unsupported,
  unavailable,
}

abstract class GeminiLiveAudioAdapter {
  Future<GeminiLiveAudioPlaybackPrepareResult> preparePlayback();

  Future<GeminiLiveAudioStartResult> startRecording({
    required void Function(Uint8List data) onData,
  });

  Future<void> stopRecording();

  void playBase64Pcm(String base64Data);

  Future<void> dispose();
}

abstract interface class GeminiLiveAudioInterruptionSource {
  set onMicrophoneInterrupted(void Function()? callback);
}

abstract interface class GeminiLiveAudioPlaybackCompletionSource {
  Future<bool> waitForPlaybackCompletion();
}

abstract interface class GeminiLiveAudioPlaybackStartSource {
  Future<bool> waitForPlaybackStart();
}

class DefaultGeminiLiveAudioAdapter
    implements
        GeminiLiveAudioAdapter,
        GeminiLiveAudioInterruptionSource,
        GeminiLiveAudioPlaybackCompletionSource,
        GeminiLiveAudioPlaybackStartSource {
  static final _outputGate = GeminiLiveAudioOutputGate();
  static const _sampleRate = 24000;
  static const _channelCount = 1;

  DefaultGeminiLiveAudioAdapter({
    AudioRecorder? recorder,
    GeminiLiveAudioOutputSetup? setupOutput,
    GeminiLiveAudioThresholdSetter? setFeedThreshold,
    GeminiLiveAudioOutputFeed? feedOutput,
    GeminiLiveAudioOutputRelease? releaseOutput,
    GeminiLiveAudioOutputSupportChecker? isOutputSupported,
    bool useNativePlayback = false,
  })  : _recorder = recorder ?? AudioRecorder(),
        _setupOutput = setupOutput ??
            (({
              required int sampleRate,
              required int channelCount,
            }) =>
                FlutterPcmSound.setup(
                  sampleRate: sampleRate,
                  channelCount: channelCount,
                )),
        _setFeedThreshold =
            setFeedThreshold ?? FlutterPcmSound.setFeedThreshold,
        _feedOutput = feedOutput ?? FlutterPcmSound.feed,
        _releaseOutput = releaseOutput ?? FlutterPcmSound.release,
        _isOutputSupported =
            isOutputSupported ?? isGeminiLivePcmOutputSupported,
        _nativeOutput = useNativePlayback &&
                !kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS)
            ? const GeminiLiveNativePcmOutput()
            : null;

  final AudioRecorder _recorder;
  final GeminiLiveAudioOutputSetup _setupOutput;
  final GeminiLiveAudioThresholdSetter _setFeedThreshold;
  final GeminiLiveAudioOutputFeed _feedOutput;
  final GeminiLiveAudioOutputRelease _releaseOutput;
  final GeminiLiveAudioOutputSupportChecker _isOutputSupported;
  final GeminiLiveNativePcmOutput? _nativeOutput;
  StreamSubscription<Uint8List>? _recorderSub;
  StreamSubscription<RecordState>? _recorderStateSub;
  bool _recordingExpected = false;
  bool _observedRecording = false;
  @override
  void Function()? onMicrophoneInterrupted;
  Future<void> _playbackQueue = Future<void>.value();
  bool _outputReady = false;
  bool _usingNativeOutput = false;
  bool _nativePlaybackIntact = false;
  bool _disposed = false;
  Future<void>? _disposal;

  @override
  Future<GeminiLiveAudioPlaybackPrepareResult> preparePlayback() async {
    if (_disposed) return GeminiLiveAudioPlaybackPrepareResult.unavailable;
    if (_outputReady && _outputGate.owns(this)) {
      return GeminiLiveAudioPlaybackPrepareResult.ready;
    }

    try {
      if (!_isOutputSupported()) {
        debugPrint(
          '[GeminiLive] PCM output disabled for this runtime environment',
        );
        return GeminiLiveAudioPlaybackPrepareResult.unsupported;
      }

      await _outputGate.prepare(
        this,
        setup: _preparePlaybackOutput,
        release: _releasePlaybackOutput,
      );
      if (_disposed) {
        await _releaseReadyOutput();
        return GeminiLiveAudioPlaybackPrepareResult.unavailable;
      }
      _outputReady = true;
      return GeminiLiveAudioPlaybackPrepareResult.ready;
    } catch (e) {
      _outputReady = false;
      debugPrint('[GeminiLive] Playback setup failed: $e');
      return GeminiLiveAudioPlaybackPrepareResult.unavailable;
    }
  }

  Future<void> _preparePlaybackOutput() async {
    final nativeOutput = _nativeOutput;
    if (nativeOutput != null && await _tryPrepareNativeOutput(nativeOutput)) {
      _usingNativeOutput = true;
      _nativePlaybackIntact = true;
      return;
    }
    await _prepareLegacyOutput();
  }

  Future<bool> _tryPrepareNativeOutput(
    GeminiLiveNativePcmOutput nativeOutput,
  ) async {
    try {
      if (await nativeOutput.prepare(
        sampleRate: _sampleRate,
        channelCount: _channelCount,
      )) {
        return true;
      }
    } on MissingPluginException {
      return false;
    } catch (error) {
      debugPrint('[GeminiLive] Native PCM setup failed: $error');
    }
    await nativeOutput.release();
    return false;
  }

  Future<void> _prepareLegacyOutput() async {
    await _setupOutput(sampleRate: _sampleRate, channelCount: _channelCount);
    await _setFeedThreshold(8000);
  }

  Future<void> _releasePlaybackOutput() async {
    _nativePlaybackIntact = false;
    if (_usingNativeOutput) {
      await _nativeOutput!.release();
      _usingNativeOutput = false;
    } else {
      await _releaseOutput();
    }
  }

  @override
  Future<GeminiLiveAudioStartResult> startRecording({
    required void Function(Uint8List data) onData,
  }) async {
    if (_disposed) return GeminiLiveAudioStartResult.unavailable;
    await stopRecording();
    if (_disposed) return GeminiLiveAudioStartResult.unavailable;

    try {
      if (!await _recorder.hasPermission()) {
        return GeminiLiveAudioStartResult.permissionDenied;
      }
    } catch (e) {
      debugPrint('[GeminiLive] Microphone permission check failed: $e');
      return GeminiLiveAudioStartResult.permissionCheckFailed;
    }
    if (_disposed) return GeminiLiveAudioStartResult.unavailable;

    final playbackResult = await preparePlayback();
    if (_disposed ||
        playbackResult == GeminiLiveAudioPlaybackPrepareResult.unavailable) {
      return GeminiLiveAudioStartResult.unavailable;
    }

    try {
      _recorderStateSub ??= _recorder.onStateChanged().listen(
        (state) {
          if (state == RecordState.pause || state == RecordState.stop) {
            if (_observedRecording) _notifyMicrophoneInterrupted();
          } else if (state == RecordState.record && _recordingExpected) {
            _observedRecording = true;
          } else if (state == RecordState.record) {
            // Some platforms resume after an interruption automatically.
            // Keep the explicit suspension until the learner resumes.
            unawaited(stopRecording().catchError((Object error) {
              debugPrint('[GeminiLive] Unexpected recorder resume: $error');
            }));
          }
        },
        onError: (Object _) => _notifyMicrophoneInterrupted(),
      );
      _recordingExpected = true;
      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
      );

      if (_disposed || !_recordingExpected) {
        // record can finish creating its Dart stream after native stop/dispose
        // completed. Do not attach the live callback to that late stream.
        await stream.listen((_) {}).cancel();
        if (_disposed) {
          await _recorder.dispose();
        } else {
          await _recorder.stop();
        }
        return GeminiLiveAudioStartResult.unavailable;
      }

      _recorderSub = stream.listen(
        onData,
        onError: (Object _) => _notifyMicrophoneInterrupted(),
        onDone: _notifyMicrophoneInterrupted,
      );
      return GeminiLiveAudioStartResult.started;
    } catch (e) {
      _recordingExpected = false;
      await _releaseReadyOutput();
      debugPrint('[GeminiLive] Recording start failed: $e');
      return GeminiLiveAudioStartResult.unavailable;
    }
  }

  @override
  Future<void> stopRecording() async {
    _recordingExpected = false;
    _observedRecording = false;
    await _recorderSub?.cancel();
    _recorderSub = null;
    if (await _recorder.isRecording()) {
      await _recorder.stop();
    }
  }

  @override
  void playBase64Pcm(String base64Data) {
    if (_disposed || !_outputReady || !_outputGate.owns(this)) return;

    try {
      final bytes = base64Decode(base64Data);
      if (bytes.isEmpty || bytes.lengthInBytes.isOdd) {
        _nativePlaybackIntact = false;
      }
      _playbackQueue = _playbackQueue.catchError((_) {}).then((_) async {
        if (_disposed || !_outputReady) return;
        await _outputGate.feed(this, () => _feedPlaybackOutput(bytes));
      }).catchError((Object e) {
        _outputReady = false;
        unawaited(_releaseReadyOutput());
        debugPrint('[GeminiLive] Audio playback error: $e');
      });
    } catch (e) {
      _nativePlaybackIntact = false;
      debugPrint('[GeminiLive] Audio playback error: $e');
    }
  }

  Future<void> _feedPlaybackOutput(Uint8List bytes) async {
    if (_usingNativeOutput) {
      try {
        if (!await _nativeOutput!.feed(bytes)) {
          // A route transition can reject a buffer while the native player
          // remains usable. Keep its audio session and disqualify this greeting.
          _nativePlaybackIntact = false;
        }
        return;
      } catch (error) {
        debugPrint('[GeminiLive] Native PCM feed failed: $error');
      }
      await _releasePlaybackOutput();
      // A failed feed may have accepted part of this chunk. Use the fallback
      // for subsequent chunks without replaying audio already accepted.
      await _prepareLegacyOutput();
      return;
    }
    final byteData = ByteData.sublistView(bytes);
    final samples = List<int>.generate(
      byteData.lengthInBytes ~/ 2,
      (i) => byteData.getInt16(i * 2, Endian.little),
    );
    await _feedOutput(PcmArrayInt16.fromList(samples));
  }

  bool get _canConfirmPlayback =>
      !_disposed &&
      _outputReady &&
      _usingNativeOutput &&
      _nativePlaybackIntact &&
      _outputGate.owns(this);

  @override
  Future<bool> waitForPlaybackStart() async {
    if (!_canConfirmPlayback) return false;
    try {
      // This wait runs alongside feeds. Draining the queue here could delay
      // the cue behind a PCM chunk that has already started playing.
      final started = await _nativeOutput!.waitForPlaybackStart();
      return started && _canConfirmPlayback;
    } catch (error) {
      debugPrint('[GeminiLive] Native PCM start unavailable: $error');
      return false;
    }
  }

  @override
  Future<bool> waitForPlaybackCompletion() async {
    if (!_canConfirmPlayback) return false;
    await _playbackQueue;
    if (!_canConfirmPlayback) return false;
    try {
      final completed = await _nativeOutput!.waitForPlaybackCompletion();
      return completed && _canConfirmPlayback;
    } catch (error) {
      debugPrint('[GeminiLive] Native PCM completion unavailable: $error');
      return false;
    }
  }

  @override
  Future<void> dispose() {
    _disposed = true;
    return _disposal ??= _dispose();
  }

  Future<void> _dispose() async {
    try {
      await stopRecording();
    } finally {
      try {
        await _recorderStateSub?.cancel();
        _recorderStateSub = null;
        await _recorder.dispose();
      } finally {
        await _playbackQueue.catchError((_) {});
        await _releaseReadyOutput();
      }
    }
  }

  void _notifyMicrophoneInterrupted() {
    if (!_recordingExpected) return;
    _recordingExpected = false;
    _observedRecording = false;
    onMicrophoneInterrupted?.call();
  }

  Future<void> _releaseReadyOutput() async {
    if (_outputGate.owns(this)) {
      try {
        await _outputGate.release(this);
      } catch (e) {
        debugPrint('[GeminiLive] Audio output release failed: $e');
      } finally {
        _outputReady = false;
      }
    }
  }
}
