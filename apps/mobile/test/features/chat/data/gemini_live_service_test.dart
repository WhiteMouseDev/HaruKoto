import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_audio_adapter.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_reconnect_coordinator.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_service.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_transport.dart';

void main() {
  group('GeminiLiveService', () {
    testWidgets(
      'listening requires native onset and stops when playback ends',
      (tester) async {
        final transport = _FakeGeminiLiveTransport();
        final audio = _PlaybackCompletionAudioAdapter();
        final confirmations = <bool>[];
        final playing = <bool>[];
        final service = await _connectForGreeting(
          tester,
          transport,
          audio,
          confirmations,
        );
        service.onFirstGreetingPlayingChanged = playing.add;

        transport.emitMessage(_modelAudioFrame());
        transport.emitMessage(_modelAudioFrame());
        await tester.pump();
        expect(audio.startWaitCalls, 1);
        expect(playing, isEmpty);
        expect(audio.startCalls, 0);

        audio.onset.complete(true);
        await tester.pump();
        expect(playing, [true]);
        expect(confirmations, isEmpty);
        expect(audio.startCalls, 0);

        transport.emitMessage('{"serverContent":{"turnComplete":true}}');
        await tester.pump();
        expect(playing, [true]);
        audio.completion.complete(true);
        await tester.pump();
        expect(playing, [true, false]);
        expect(confirmations, [true]);
        expect(audio.startCalls, 1);
        await service.end();
      },
    );

    testWidgets('late onset after reconnection is ignored', (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final playing = <bool>[];
      final service = await _connectForGreeting(tester, transport, audio, []);
      service.onFirstGreetingPlayingChanged = playing.add;

      transport.emitMessage(_modelAudioFrame());
      await tester.pump();
      expect(audio.startWaitCalls, 1);
      transport.emitDone();
      await tester.pump(const Duration(seconds: 1));
      transport.emitMessage('{"setupComplete":{}}');
      await tester.pump();
      audio.onset.complete(true);
      await tester.pump();

      expect(playing, isEmpty);
      expect(audio.startCalls, 1);
      await service.end();
    });

    testWidgets('help dismisses the old first greeting status', (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final playing = <bool>[];
      final service = await _connectForGreeting(tester, transport, audio, []);
      service.onFirstGreetingPlayingChanged = playing.add;

      transport.emitMessage(_modelAudioFrame());
      await tester.pump();
      audio.onset.complete(true);
      await tester.pump();
      expect(playing, [true]);

      expect(await service.requestHelp(GeminiLiveHelpAction.repeat), isTrue);
      expect(playing, [true, false]);
      await service.end();
    });

    testWidgets('waits for the last greeting PCM and clears on new model audio',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);

      transport.emitMessage(_modelAudioFrame(turnComplete: true));
      await tester.pump();
      expect(audio.waitCalls, 1);
      expect(audio.audioAtWait, ['AQI=']);
      expect(audio.startCalls, 0);
      expect(confirmations, isEmpty);
      transport.emitMessage('{"serverContent":{"turnComplete":true}}');
      await tester.pump();
      expect(audio.waitCalls, 1);

      audio.completion.complete(true);
      await tester.pump();
      expect(confirmations, [true]);
      expect(audio.startCalls, 1);
      transport.emitMessage(_modelAudioFrame());
      await tester.pump();

      expect(confirmations, [true, false]);
      expect(audio.startCalls, 1);
      await service.end();
    });

    testWidgets('a turn without PCM cannot confirm older buffered playback',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter()..playBase64Pcm('AQI=');
      audio.completion.complete(true);
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);

      transport.emitMessage('{"serverContent":{"turnComplete":true}}');
      await tester.pump();

      expect(audio.waitCalls, 0);
      expect(audio.startCalls, 1);
      expect(confirmations, isEmpty);
      await service.end();
    });

    testWidgets('an unconfirmed playback falls back without showing readiness',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);

      transport.emitMessage(_modelAudioFrame(turnComplete: true));
      await tester.pump();
      audio.completion.complete(false);
      await tester.pump();

      expect(audio.waitCalls, 1);
      expect(audio.startCalls, 1);
      expect(confirmations, isEmpty);
      await service.end();
    });

    testWidgets('legacy audio starts once without a confirmation wait',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _FakeGeminiLiveAudioAdapter();
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);

      transport.emitMessage(_modelAudioFrame(turnComplete: true));
      await tester.pump();

      expect(audio.startCalls, 1);
      expect(confirmations, isEmpty);
      await service.end();
    });

    testWidgets('help sent during a greeting makes that turn unconfirmed',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);

      expect(await service.requestHelp(GeminiLiveHelpAction.repeat), isTrue);
      transport.emitMessage(_modelAudioFrame(turnComplete: true));
      await tester.pump();

      expect(audio.waitCalls, 0);
      expect(audio.startCalls, 1);
      expect(confirmations, isEmpty);
      await service.end();
    });

    testWidgets('interrupted turn in the same frame is never confirmed',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);

      transport.emitMessage(
        _modelAudioFrame(turnComplete: true, interrupted: true),
      );
      await tester.pump();
      audio.completion.complete(true);
      await tester.pump();

      expect(audio.waitCalls, 0);
      expect(audio.startCalls, 1);
      expect(confirmations, isEmpty);
      await service.end();
    });

    testWidgets('an old playback must not confirm after reconnect',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);
      transport.emitMessage(_modelAudioFrame(turnComplete: true));
      await tester.pump();
      expect(audio.waitCalls, 1);

      transport.emitDone();
      await tester.pump();
      audio.completion.complete(true);
      await tester.pump();
      expect(confirmations, isEmpty);
      expect(audio.startCalls, 0);

      await tester.pump(const Duration(seconds: 1));
      transport.emitMessage('{"setupComplete":{}}');
      await tester.pump();
      expect(audio.startCalls, 1);
      expect(confirmations, isEmpty);
      await service.end();
    });

    testWidgets('the original greeting deadline bounds pending playback',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _PlaybackCompletionAudioAdapter();
      final confirmations = <bool>[];
      final service =
          await _connectForGreeting(tester, transport, audio, confirmations);
      await tester.pump(const Duration(seconds: 7));
      transport.emitMessage(_modelAudioFrame(turnComplete: true));
      await tester.pump();
      expect(audio.startCalls, 0);

      await tester.pump(const Duration(seconds: 1));
      expect(audio.startCalls, 1);
      audio.completion.complete(true);
      await tester.pump();
      expect(confirmations, isEmpty);
      await service.end();
    });

    for (final stop in [false, true]) {
      testWidgets('suspension or stop discards pending playback (stop $stop)',
          (tester) async {
        final transport = _FakeGeminiLiveTransport();
        final audio = _PlaybackCompletionAudioAdapter();
        final confirmations = <bool>[];
        final service =
            await _connectForGreeting(tester, transport, audio, confirmations);
        transport.emitMessage(_modelAudioFrame(turnComplete: true));
        await tester.pump();
        expect(audio.waitCalls, 1);

        if (stop) {
          await service.end();
        } else {
          await service.suspendMicrophone();
        }
        audio.completion.complete(true);
        await tester.pump();

        expect(audio.startCalls, 0);
        expect(confirmations, isEmpty);
        if (!stop) {
          expect(await service.resumeMicrophone(), isTrue);
          expect(confirmations, isEmpty);
          await service.end();
        }
      });
    }

    testWidgets('a silent greeting opens the mic after eight seconds once',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _FakeGeminiLiveAudioAdapter();
      final service = GeminiLiveService(
        wsUri: 'wss://example.test/live',
        token: 'token',
        model: 'gemini-live',
        transport: transport,
        audioAdapter: audio,
      );
      addTearDown(service.dispose);
      final starting = service.start();
      await tester.pump();
      transport.emitMessage('{"setupComplete":{}}');
      await tester.pump();
      await starting;
      expect(audio.startCalls, 0);
      await tester.pump(const Duration(seconds: 8));
      expect(audio.startCalls, 1);
      expect(transport.sent, hasLength(2)); // setup and one greeting only.
      transport.emitMessage('{"serverContent":{"turnComplete":true}}');
      await tester.pump();
      expect(audio.startCalls, 1);
      await service.end();
    });

    testWidgets('suspension survives greeting timeout and resumes explicitly',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audio = _FakeGeminiLiveAudioAdapter();
      final service = GeminiLiveService(
        wsUri: 'wss://example.test/live',
        token: 'token',
        model: 'gemini-live',
        transport: transport,
        audioAdapter: audio,
      );
      addTearDown(service.dispose);
      var interruptions = 0;
      var microphoneStarts = 0;
      service.onMicrophoneInterrupted = () => interruptions++;
      service.onMicrophoneStarted = () => microphoneStarts++;
      final starting = service.start();
      await tester.pump();
      transport.emitMessage('{"setupComplete":{}}');
      await tester.pump();
      await starting;
      service.isMuted = true;
      await service.suspendMicrophone();
      await tester.pump(const Duration(seconds: 8));
      transport.emitMessage('{"serverContent":{"turnComplete":true}}');
      await tester.pump();
      expect(audio.startCalls, 0);
      expect(interruptions, 1);
      expect(microphoneStarts, 0);
      expect(await service.resumeMicrophone(), isTrue);
      expect(audio.startCalls, 1);
      expect(microphoneStarts, 1);
      expect(service.isMuted, isTrue);
      await service.end();
      expect(await service.resumeMicrophone(), isFalse);
    });

    testWidgets('blocks mic audio until the resumed setup is complete',
        (tester) async {
      final transport = _FakeGeminiLiveTransport();
      final audioAdapter = _FakeGeminiLiveAudioAdapter();
      final service = GeminiLiveService(
        wsUri: 'wss://example.test/live',
        token: 'token',
        model: 'gemini-live',
        transport: transport,
        audioAdapter: audioAdapter,
      );
      addTearDown(service.dispose);
      final connecting = service.start();
      await tester.pump();
      transport.emitMessage('{"setupComplete":{}}');
      await tester.pump();
      await connecting;
      transport.emitMessage('{"serverContent":{"turnComplete":true}}');
      await tester.pump();
      transport.emitMessage(
          '{"sessionResumptionUpdate":{"resumable":true,"newHandle":"resume-1"}}');
      transport.emitMessage('{"goAway":{}}');

      final beforeReconnect = transport.sent.length;
      audioAdapter.emitRecordedAudio(Uint8List.fromList([1, 2]));
      expect(transport.sent, hasLength(beforeReconnect));

      await tester.pump(const Duration(seconds: 1));
      expect(transport.connectCalls, 2);
      final beforeSetupComplete = transport.sent.length;
      audioAdapter.emitRecordedAudio(Uint8List.fromList([3, 4]));
      expect(transport.sent, hasLength(beforeSetupComplete));

      transport.emitMessage('{"setupComplete":{}}');
      await tester.pump();
      audioAdapter.emitRecordedAudio(Uint8List.fromList([5, 6]));
      expect(transport.sent, hasLength(beforeSetupComplete + 1));
      final payload = jsonDecode(transport.sent.last) as Map<String, dynamic>;
      final input = payload['realtimeInput'] as Map<String, dynamic>;
      expect((input['audio'] as Map<String, dynamic>)['data'],
          base64Encode([5, 6]));
      expect(audioAdapter.startCalls, 1);
      await service.end();
    });

    test('help uses the current session and preserves mute and transcript',
        () async {
      final transport = _FakeGeminiLiveTransport();
      final reconnectCoordinator = GeminiLiveReconnectCoordinator();
      final service = GeminiLiveService(
        wsUri: 'wss://example.test/live',
        token: 'token',
        model: 'gemini-live',
        transport: transport,
        audioAdapter: _FakeGeminiLiveAudioAdapter(),
        reconnectCoordinator: reconnectCoordinator,
      );
      expect(await service.requestHelp(GeminiLiveHelpAction.repeat), isFalse);
      final connecting = service.start();
      await Future<void>.delayed(Duration.zero);
      expect(await service.requestHelp(GeminiLiveHelpAction.repeat), isFalse);
      transport.emitMessage('{"setupComplete":{}}');
      await connecting;
      service.isMuted = true;

      expect(
        await service.requestHelp(
          GeminiLiveHelpAction.meaning,
          targetText: '何名様ですか。',
        ),
        isTrue,
      );
      final payload = jsonDecode(transport.sent.last) as Map<String, dynamic>;
      final input = payload['realtimeInput'] as Map<String, dynamic>;
      expect(input['text'], contains('何名様ですか。'));
      expect(input['text'], contains('韓国語'));
      expect(service.isMuted, isTrue);
      expect(service.transcript, isEmpty);

      reconnectCoordinator.requestReconnect();
      final beforeReconnectHelp = transport.sent.length;
      expect(await service.requestHelp(GeminiLiveHelpAction.repeat), isFalse);
      expect(transport.sent, hasLength(beforeReconnectHelp));

      await service.end();
      final sentCount = transport.sent.length;
      expect(
          await service.requestHelp(GeminiLiveHelpAction.replyHint), isFalse);
      expect(transport.sent, hasLength(sentCount));
    });

    test('a connected greeting reports readiness only after recording starts',
        () async {
      final transport = _FakeGeminiLiveTransport();
      final recording = Completer<GeminiLiveAudioStartResult>();
      final audioAdapter =
          _FakeGeminiLiveAudioAdapter(startResult: recording.future);
      final service = GeminiLiveService(
        wsUri: 'wss://example.test/live',
        token: 'token/with/slash',
        model: 'gemini-live',
        characterName: 'ハル',
        scenarioGreeting: 'カスタム挨拶',
        userNickname: 'Tester',
        audioAdapter: audioAdapter,
        transport: transport,
      );
      final states = <GeminiLiveState>[];
      service.onStateChange = states.add;
      var microphoneStarts = 0;
      service.onMicrophoneStarted = () => microphoneStarts++;

      final connecting = service.start();
      await Future<void>.delayed(Duration.zero);

      expect(transport.connectCalls, 1);
      expect(
        transport.lastUri.toString(),
        'wss://example.test/live?access_token=token/with/slash',
      );
      expect(states, [GeminiLiveState.connecting]);

      final setup = jsonDecode(transport.sent.single) as Map<String, dynamic>;
      expect((setup['setup'] as Map<String, dynamic>)['model'], 'gemini-live');

      transport.emitMessage('{"setupComplete":{}}');
      await connecting;
      await Future<void>.delayed(Duration.zero);

      expect(states, [GeminiLiveState.connecting, GeminiLiveState.connected]);
      expect(audioAdapter.prepareCalls, 1);
      expect(audioAdapter.startCalls, 0);
      expect(microphoneStarts, 0);
      expect(transport.sent, hasLength(2));

      final greeting = jsonDecode(transport.sent[1]) as Map<String, dynamic>;
      final greetingInput = greeting['realtimeInput'] as Map<String, dynamic>;
      expect(greetingInput['text'], 'カスタム挨拶');

      transport.emitMessage('{"serverContent":{"turnComplete":true}}');
      await Future<void>.delayed(Duration.zero);

      expect(audioAdapter.startCalls, 1);
      expect(microphoneStarts, 0);
      recording.complete(GeminiLiveAudioStartResult.started);
      await Future<void>.delayed(Duration.zero);
      expect(microphoneStarts, 1);
      transport.emitMessage('{"serverContent":{"turnComplete":true}}');
      await Future<void>.delayed(Duration.zero);
      expect(microphoneStarts, 1);

      audioAdapter.emitRecordedAudio(Uint8List.fromList([1, 2, 3]));

      final audio = jsonDecode(transport.sent[2]) as Map<String, dynamic>;
      final realtimeInput = audio['realtimeInput'] as Map<String, dynamic>;
      final chunk = realtimeInput['audio'] as Map<String, dynamic>;
      expect(chunk['mimeType'], 'audio/pcm;rate=16000');
      expect(chunk['data'], base64Encode([1, 2, 3]));

      await service.end();

      expect(audioAdapter.stopCalls, 1);
      expect(transport.closeCalls, 1);
      expect(states, [
        GeminiLiveState.connecting,
        GeminiLiveState.connected,
        GeminiLiveState.ending,
        GeminiLiveState.ended,
      ]);
    });

    test('start reports an error without connecting when model is empty',
        () async {
      final transport = _FakeGeminiLiveTransport();
      final service = GeminiLiveService(
        wsUri: 'wss://example.test/live',
        token: 'token',
        model: '',
        transport: transport,
        audioAdapter: _FakeGeminiLiveAudioAdapter(),
      );
      final states = <GeminiLiveState>[];
      final errors = <String>[];
      service.onStateChange = states.add;
      service.onError = errors.add;

      await service.start();

      expect(transport.connectCalls, 0);
      expect(errors, ['음성 모델이 설정되지 않았습니다']);
      expect(states, [GeminiLiveState.error]);
    });
  });
}

Future<GeminiLiveService> _connectForGreeting(
  WidgetTester tester,
  _FakeGeminiLiveTransport transport,
  GeminiLiveAudioAdapter audio,
  List<bool> confirmations,
) async {
  final service = GeminiLiveService(
    wsUri: 'wss://example.test/live',
    token: 'token',
    model: 'gemini-live',
    transport: transport,
    audioAdapter: audio,
  );
  addTearDown(service.dispose);
  service.onFirstGreetingPlaybackChanged = confirmations.add;
  final starting = service.start();
  await tester.pump();
  transport.emitMessage('{"setupComplete":{}}');
  await tester.pump();
  await starting;
  return service;
}

String _modelAudioFrame({
  bool turnComplete = false,
  bool interrupted = false,
}) {
  return jsonEncode({
    'serverContent': {
      'modelTurn': {
        'parts': [
          {
            'inlineData': {'data': 'AQI='},
          },
        ],
      },
      'turnComplete': turnComplete,
      'interrupted': interrupted,
    },
  });
}

class _PlaybackCompletionAudioAdapter extends _FakeGeminiLiveAudioAdapter
    implements
        GeminiLiveAudioPlaybackCompletionSource,
        GeminiLiveAudioPlaybackStartSource {
  final onset = Completer<bool>();
  final completion = Completer<bool>();
  int startWaitCalls = 0;
  int waitCalls = 0;
  List<String> audioAtWait = [];

  @override
  Future<bool> waitForPlaybackStart() {
    startWaitCalls++;
    return onset.future;
  }

  @override
  Future<bool> waitForPlaybackCompletion() {
    waitCalls++;
    audioAtWait = List.of(playedAudio);
    return completion.future;
  }
}

class _FakeGeminiLiveTransport implements GeminiLiveTransport {
  int connectCalls = 0;
  int closeCalls = 0;
  Uri? lastUri;
  final sent = <String>[];
  void Function(dynamic raw)? _onMessage;
  void Function(Object error)? _onError;
  void Function()? _onDone;
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Future<void> connect(
    Uri uri, {
    required void Function(dynamic raw) onMessage,
    required void Function(Object error) onError,
    required void Function() onDone,
  }) async {
    connectCalls++;
    lastUri = uri;
    _onMessage = onMessage;
    _onError = onError;
    _onDone = onDone;
    _connected = true;
  }

  @override
  void send(String data) {
    sent.add(data);
  }

  void emitMessage(dynamic raw) {
    _onMessage?.call(raw);
  }

  void emitError(Object error) {
    _onError?.call(error);
  }

  void emitDone() {
    _connected = false;
    _onDone?.call();
  }

  @override
  Future<void> close() async {
    closeCalls++;
    _connected = false;
  }
}

class _FakeGeminiLiveAudioAdapter implements GeminiLiveAudioAdapter {
  _FakeGeminiLiveAudioAdapter({this.startResult});

  final Future<GeminiLiveAudioStartResult>? startResult;
  int prepareCalls = 0;
  int startCalls = 0;
  int stopCalls = 0;
  int disposeCalls = 0;
  final playedAudio = <String>[];
  void Function(Uint8List data)? _onData;

  @override
  Future<GeminiLiveAudioPlaybackPrepareResult> preparePlayback() async {
    prepareCalls++;
    return GeminiLiveAudioPlaybackPrepareResult.ready;
  }

  @override
  Future<GeminiLiveAudioStartResult> startRecording({
    required void Function(Uint8List data) onData,
  }) async {
    startCalls++;
    _onData = onData;
    return await startResult ?? GeminiLiveAudioStartResult.started;
  }

  void emitRecordedAudio(Uint8List data) {
    _onData?.call(data);
  }

  @override
  Future<void> stopRecording() async {
    stopCalls++;
  }

  @override
  void playBase64Pcm(String base64Data) {
    playedAudio.add(base64Data);
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}
