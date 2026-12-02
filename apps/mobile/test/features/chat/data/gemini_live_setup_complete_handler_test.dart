import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_greeting_sender.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_outbound_sender.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_reconnect_coordinator.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_setup_complete_handler.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_transport.dart';

void main() {
  group('GeminiLiveSetupCompleteHandler', () {
    test('resumption starts the mic when the greeting turn was lost', () async {
      final events = <String>[];
      final coordinator = GeminiLiveReconnectCoordinator();
      final handler = GeminiLiveSetupCompleteHandler(
        reconnectCoordinator: coordinator,
        greetingSender: GeminiLiveGreetingSender(
          outboundSender: GeminiLiveOutboundSender(
            transport: _RecordingGeminiLiveTransport(events),
          ),
        ),
        preparePlayback: () async => true,
        waitForPlaybackCompletion: () async => false,
        startRecording: () async => events.add('recording'),
        emitState: (state) => events.add('state:${state.name}'),
        isActive: () => true,
        onFirstGreetingPlaybackChanged: (_) => fail('no playback expected'),
      );

      handler.handle();
      await Future<void>.delayed(Duration.zero);
      expect(events, ['state:connected', 'send']);
      coordinator.requestReconnect();
      // The connection dropped during the greeting, so its turnComplete
      // never reached the client. Resumption may now wait for user input.
      handler.handle();
      await Future<void>.delayed(Duration.zero);
      expect(events.where((event) => event == 'recording'), hasLength(1));
      expect(events.where((event) => event == 'send'), hasLength(1));
      handler.handleModelTurnComplete();
      expect(events.where((event) => event == 'recording'), hasLength(1));
    });

    test(
        'marks connected, prepares playback, and delays recording until the first model turn ends',
        () async {
      final events = <String>[];
      final reconnectCoordinator = GeminiLiveReconnectCoordinator();
      final firstDecision = reconnectCoordinator.requestReconnect();
      final transport = _RecordingGeminiLiveTransport(events);
      final handler = GeminiLiveSetupCompleteHandler(
        reconnectCoordinator: reconnectCoordinator,
        greetingSender: GeminiLiveGreetingSender(
          outboundSender: GeminiLiveOutboundSender(transport: transport),
          characterName: 'ハル',
          scenarioGreeting: 'カスタム挨拶',
        ),
        emitState: (state) => events.add('state:${state.name}'),
        isActive: () => true,
        waitForPlaybackCompletion: () async => false,
        onFirstGreetingPlaybackChanged: (_) => fail('no playback expected'),
        preparePlayback: () {
          events.add('playback');
          return Future<bool>.value(true);
        },
        startRecording: () {
          events.add('recording');
          return Future<void>.value();
        },
      );

      handler.handle();
      await Future<void>.delayed(Duration.zero);
      expect(firstDecision.attempt, 1);
      expect(events, [
        'state:connected',
        'playback',
        'send',
      ]);

      handler.handleModelTurnComplete();
      handler.handleModelTurnComplete();

      expect(events, [
        'state:connected',
        'playback',
        'send',
        'recording',
      ]);

      final secondDecision = reconnectCoordinator.requestReconnect();
      expect(secondDecision.attempt, 1);
      handler.handle();
      await Future<void>.delayed(Duration.zero);
      expect(events.where((event) => event == 'send'), hasLength(1));
      expect(events.where((event) => event == 'recording'), hasLength(1));
    });

    test('late preparation cannot send a greeting after reconnect', () async {
      final events = <String>[];
      final coordinator = GeminiLiveReconnectCoordinator();
      final preparation = Completer<bool>();
      final handler = GeminiLiveSetupCompleteHandler(
        reconnectCoordinator: coordinator,
        greetingSender: GeminiLiveGreetingSender(
          outboundSender: GeminiLiveOutboundSender(
            transport: _RecordingGeminiLiveTransport(events),
          ),
        ),
        preparePlayback: () => preparation.future,
        waitForPlaybackCompletion: () async => fail('no playback expected'),
        startRecording: () async => events.add('recording'),
        emitState: (state) => events.add('state:${state.name}'),
        isActive: () => true,
        onFirstGreetingPlaybackChanged: (_) => fail('no playback expected'),
      );

      handler.handle();
      handler.handle(); // Duplicate setup does not start the microphone.
      handler.handleModelAudio();
      handler.handleModelTurnComplete();
      expect(events, ['state:connected']);

      handler.cancelPendingGreeting();
      coordinator.requestReconnect();
      handler.handle();
      preparation.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(events, ['state:connected', 'state:connected', 'recording']);
    });
  });
}

class _RecordingGeminiLiveTransport implements GeminiLiveTransport {
  _RecordingGeminiLiveTransport(this.events);

  final List<String> events;

  @override
  bool get isConnected => true;

  @override
  Future<void> connect(
    Uri uri, {
    required void Function(dynamic raw) onMessage,
    required void Function(Object error) onError,
    required void Function() onDone,
  }) async {}

  @override
  void send(String data) {
    events.add('send');
  }

  @override
  Future<void> close() async {}
}
