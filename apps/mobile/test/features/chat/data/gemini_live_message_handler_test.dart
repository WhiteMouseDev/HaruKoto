import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/features/chat/data/gemini_live_message_handler.dart';

void main() {
  group('GeminiLiveMessageHandler', () {
    test('setupComplete emits the setup action', () {
      final handler = GeminiLiveMessageHandler();

      final actions = handler.handle({'setupComplete': {}});

      expect(actions.map((action) => action.type), [
        GeminiLiveMessageActionType.setupComplete,
      ]);
    });

    test('sessionResumptionUpdate emits the latest handle', () {
      final handler = GeminiLiveMessageHandler();

      final actions = handler.handle({
        'sessionResumptionUpdate': {
          'resumable': true,
          'newHandle': 'resume-1',
        },
      });

      expect(actions.single.type,
          GeminiLiveMessageActionType.updateResumptionHandle);
      expect(actions.single.text, 'resume-1');
    });

    test('non-resumable and empty updates do not replace a saved handle', () {
      final handler = GeminiLiveMessageHandler();

      for (final update in [
        {'resumable': false},
        {'resumable': false, 'newHandle': ''},
        {'resumable': false, 'newHandle': 'unusable'},
        {'resumable': true, 'newHandle': ''},
        {'resumable': true},
        {'newHandle': 'unconfirmed'},
      ]) {
        expect(handler.handle({'sessionResumptionUpdate': update}), isEmpty);
      }
    });

    test('goAway emits reconnect action', () {
      final handler = GeminiLiveMessageHandler();

      final actions = handler.handle({'goAway': {}});

      expect(actions.single.type, GeminiLiveMessageActionType.reconnect);
    });

    test('serverContent produces ordered delta transcript and audio actions',
        () {
      final handler = GeminiLiveMessageHandler();

      final actions = handler.handle({
        'serverContent': {
          'inputTranscription': {'text': 'もしもし'},
          'outputTranscription': {'text': 'やっほー'},
          'modelTurn': {
            'parts': [
              {
                'inlineData': {'data': 'audio-1'},
              },
            ],
          },
          'turnComplete': true,
        },
      });

      expect(actions.map((action) => action.type), [
        GeminiLiveMessageActionType.aiTextDelta,
        GeminiLiveMessageActionType.transcriptEntry,
        GeminiLiveMessageActionType.audioChunk,
        GeminiLiveMessageActionType.transcriptEntry,
        GeminiLiveMessageActionType.modelTurnComplete,
      ]);
      expect(actions[0].text, 'やっほー');
      expect(actions[1].transcriptEntry?.role, 'user');
      expect(actions[1].transcriptEntry?.text, 'もしもし');
      expect(actions[2].text, 'audio-1');
      expect(actions[3].transcriptEntry?.role, 'assistant');
      expect(actions[3].transcriptEntry?.text, 'やっほー');
      expect(handler.transcript.map((entry) => entry.text), [
        'もしもし',
        'やっほー',
      ]);
    });

    test('serverContent emits every audio chunk in a multi-part model turn',
        () {
      final handler = GeminiLiveMessageHandler();

      final actions = handler.handle({
        'serverContent': {
          'modelTurn': {
            'parts': [
              {
                'inlineData': {'data': 'audio-1'},
              },
              {
                'inlineData': {'data': 'audio-2'},
              },
            ],
          },
        },
      });

      expect(actions.map((action) => action.type), [
        GeminiLiveMessageActionType.audioChunk,
        GeminiLiveMessageActionType.audioChunk,
      ]);
      expect(actions.map((action) => action.text), ['audio-1', 'audio-2']);
    });

    test('interrupted flushes pending assistant transcript', () {
      final handler = GeminiLiveMessageHandler();

      handler.handle({
        'serverContent': {
          'outputTranscription': {'text': '途中まで'},
        },
      });
      final actions = handler.handle({
        'serverContent': {'interrupted': true},
      });

      expect(actions.map((action) => action.type), [
        GeminiLiveMessageActionType.transcriptEntry,
        GeminiLiveMessageActionType.modelInterrupted,
      ]);
      expect(actions.first.transcriptEntry?.role, 'assistant');
      expect(actions.first.transcriptEntry?.text, '途中まで');
    });

    test('flushPendingTranscript flushes buffered user and assistant text', () {
      final handler = GeminiLiveMessageHandler();

      handler.handle({
        'serverContent': {
          'inputTranscription': {'text': 'ユーザー'},
          'outputTranscription': {'text': 'AI'},
        },
      });
      final entries = handler.flushPendingTranscript();

      expect(entries.map((entry) => entry.role), ['user', 'assistant']);
      expect(entries.map((entry) => entry.text), ['ユーザー', 'AI']);
      expect(handler.transcript.length, 2);
    });
  });
}
