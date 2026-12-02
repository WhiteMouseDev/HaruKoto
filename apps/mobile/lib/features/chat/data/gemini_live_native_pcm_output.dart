import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;

class GeminiLiveNativePcmOutput {
  const GeminiLiveNativePcmOutput();

  static const _channel = MethodChannel('com.harukoto.app/live_pcm_output');

  Future<bool> prepare({
    required int sampleRate,
    required int channelCount,
  }) async {
    return await _channel.invokeMethod<bool>('prepare', {
          'sampleRate': sampleRate,
          'channelCount': channelCount,
        }) ??
        false;
  }

  Future<bool> feed(Uint8List bytes) async {
    return await _channel.invokeMethod<bool>('feed', bytes) ?? false;
  }

  Future<bool> waitForPlaybackCompletion() async {
    return await _channel.invokeMethod<bool>('playbackCompleted') ?? false;
  }

  Future<bool> waitForPlaybackStart() async {
    return await _channel.invokeMethod<bool>('playbackStarted') ?? false;
  }

  Future<void> release() => _channel.invokeMethod<void>('release');
}
