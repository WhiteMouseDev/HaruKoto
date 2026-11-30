import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/features/chat/data/chat_repository.dart';
import 'package:harukoto_mobile/features/chat/data/models/feedback_model.dart';
import 'package:harukoto_mobile/features/chat/providers/call_analysis_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/chat_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/voice_call_session_provider.dart';

void main() {
  group('CallAnalysisController', () {
    test('leaving immediately cannot cancel the first durable save', () async {
      final repository = _FakeChatRepository(
          response: const LiveFeedbackResponse(
              conversationId: 'stable-id', xpEarned: 0, events: []));
      final release = Completer<void>();
      repository.blocker = release.future;
      final container = ProviderContainer(overrides: [
        chatRepositoryProvider.overrideWith((ref) => repository)
      ]);
      addTearDown(container.dispose);
      final controller = container.read(callAnalysisProvider.notifier);
      final owner = Object();
      final saving = controller.analyze(
          const VoiceCallAnalysisRequest(
              conversationId: 'stable-id',
              transcript: [
                {'role': 'user', 'text': 'こんにちは'}
              ],
              durationSeconds: 20,
              analysisEnabled: false),
          owner: owner);
      controller.cancel(owner);
      expect(repository.calls, 1);
      release.complete();
      await saving;
      expect(repository.calls, 1);
      expect(repository.lastConversationId, 'stable-id');
    });

    test('analyze completes with feedback result', () async {
      final repository = _FakeChatRepository(
        response: LiveFeedbackResponse(
          conversationId: 'conversation-1',
          feedbackSummary: _feedbackSummary(),
          xpEarned: 12,
          events: const [],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          chatRepositoryProvider.overrideWith((ref) => repository),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(callAnalysisProvider.notifier);
      await notifier.analyze(
        const VoiceCallAnalysisRequest(
          transcript: [
            {'role': 'user', 'text': 'こんにちは'},
          ],
          durationSeconds: 22,
          characterId: 'char-1',
          scenarioId: 'scenario-1',
        ),
      );

      final state = container.read(callAnalysisProvider);
      expect(repository.calls, 1);
      expect(repository.lastDurationSeconds, 22);
      expect(repository.lastCharacterId, 'char-1');
      expect(repository.lastScenarioId, 'scenario-1');
      expect(state.status, CallAnalysisStatus.completed);
      expect(state.recordSaved, isTrue);
      expect(state.statusMessage, '피드백을 만들었어요');
      expect(state.conversationId, 'conversation-1');
      expect(state.feedbackSummary, isNotNull);
    });

    test('does not resubmit a call when the first save response was lost',
        () async {
      final repository = _FakeChatRepository(
        errorsBeforeSuccess: 1,
        response: const LiveFeedbackResponse(
          conversationId: 'conversation-2',
          xpEarned: 0,
          events: [],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          chatRepositoryProvider.overrideWith((ref) => repository),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(callAnalysisProvider.notifier);
      await notifier.analyze(
        const VoiceCallAnalysisRequest(
          transcript: [
            {'role': 'user', 'text': 'もしもし'},
          ],
          durationSeconds: 18,
        ),
      );

      expect(container.read(callAnalysisProvider).status,
          CallAnalysisStatus.error);

      await notifier.retry();

      final state = container.read(callAnalysisProvider);
      expect(repository.calls, 1);
      expect(state.status, CallAnalysisStatus.error);
      expect(state.conversationId, isNull);
    });

    for (final feedbackError in ['no_transcript', 'generation_failed']) {
      test('analyze propagates $feedbackError when backend classifies failure',
          () async {
        final repository = _FakeChatRepository(
          response: LiveFeedbackResponse(
            conversationId: 'conversation-$feedbackError',
            feedbackError: feedbackError,
            xpEarned: 0,
            events: const [],
          ),
        );
        final container = ProviderContainer(
          overrides: [
            chatRepositoryProvider.overrideWith((ref) => repository),
          ],
        );
        addTearDown(container.dispose);

        await container.read(callAnalysisProvider.notifier).analyze(
              const VoiceCallAnalysisRequest(
                transcript: [
                  {'role': 'user', 'text': ''},
                ],
                durationSeconds: 3,
              ),
            );

        final state = container.read(callAnalysisProvider);
        expect(
            state.status,
            feedbackError == 'generation_failed'
                ? CallAnalysisStatus.error
                : CallAnalysisStatus.completed);
        expect(state.feedbackSummary, isNull);
        expect(state.feedbackError, feedbackError);
      });
    }

    test('generation failure retries using the saved conversation id',
        () async {
      final repository = _FakeChatRepository(
        response: const LiveFeedbackResponse(
          conversationId: 'saved-1',
          feedbackError: 'generation_failed',
          xpEarned: 0,
          events: [],
        ),
      );
      final container = ProviderContainer(overrides: [
        chatRepositoryProvider.overrideWith((ref) => repository),
      ]);
      addTearDown(container.dispose);
      final notifier = container.read(callAnalysisProvider.notifier);
      await notifier.analyze(const VoiceCallAnalysisRequest(
        transcript: [
          {'role': 'user', 'text': 'こんにちは'}
        ],
        durationSeconds: 20,
      ));
      repository.response = LiveFeedbackResponse(
        conversationId: 'saved-1',
        feedbackSummary: _feedbackSummary(),
        xpEarned: 0,
        events: const [],
      );
      await notifier.retry();
      expect(repository.lastConversationId, 'saved-1');
      expect(repository.calls, 2);
      expect(container.read(callAnalysisProvider).status,
          CallAnalysisStatus.completed);
    });

    test('saving without analysis sends the flag and reports a saved call',
        () async {
      final repository = _FakeChatRepository(
          response: const LiveFeedbackResponse(
        conversationId: 'saved-short',
        xpEarned: 0,
        events: [],
      ));
      final container = ProviderContainer(overrides: [
        chatRepositoryProvider.overrideWith((ref) => repository),
      ]);
      addTearDown(container.dispose);
      await container.read(callAnalysisProvider.notifier).analyze(
            const VoiceCallAnalysisRequest(
                transcript: [], durationSeconds: 2, analysisEnabled: false),
          );
      expect(repository.lastAnalysisEnabled, isFalse);
      final state = container.read(callAnalysisProvider);
      expect(state.status, CallAnalysisStatus.completed);
      expect(state.feedbackError, 'analysis_skipped');
    });

    test('analyze reports an error when backend returns no conversation id',
        () async {
      final repository = _FakeChatRepository(
        response: const LiveFeedbackResponse(
          conversationId: '',
          xpEarned: 0,
          events: [],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          chatRepositoryProvider.overrideWith((ref) => repository),
        ],
      );
      addTearDown(container.dispose);

      await container.read(callAnalysisProvider.notifier).analyze(
            const VoiceCallAnalysisRequest(
              transcript: [
                {'role': 'user', 'text': 'こんにちは'},
              ],
              durationSeconds: 12,
            ),
          );

      final state = container.read(callAnalysisProvider);
      expect(state.status, CallAnalysisStatus.error);
      expect(state.errorMessage, '분석 결과를 불러오지 못했습니다.');
    });
  });
}

class _FakeChatRepository extends ChatRepository {
  _FakeChatRepository({
    required this.response,
    this.errorsBeforeSuccess = 0,
  });

  LiveFeedbackResponse response;
  final int errorsBeforeSuccess;
  int calls = 0;
  Future<void>? blocker;
  int? lastDurationSeconds;
  String? lastCharacterId;
  String? lastScenarioId;
  String? lastConversationId;
  bool? lastAnalysisEnabled;

  @override
  Future<LiveFeedbackResponse> sendLiveFeedback({
    required List<Map<String, String>> transcript,
    required int durationSeconds,
    bool analysisEnabled = true,
    String? conversationId,
    String? scenarioId,
    String? characterId,
  }) async {
    calls++;
    await blocker;
    lastDurationSeconds = durationSeconds;
    lastCharacterId = characterId;
    lastScenarioId = scenarioId;
    lastConversationId = conversationId;
    lastAnalysisEnabled = analysisEnabled;

    if (calls <= errorsBeforeSuccess) {
      throw Exception('analysis failed');
    }
    return response;
  }
}

FeedbackSummary _feedbackSummary() {
  return const FeedbackSummary(
    overallScore: 88,
    fluency: 84,
    accuracy: 86,
    vocabularyDiversity: 90,
    naturalness: 89,
    strengths: ['자연스러운 인사'],
    improvements: ['속도를 조금만 늦추기'],
    recommendedExpressions: [],
    corrections: [],
    translatedTranscript: [],
  );
}
