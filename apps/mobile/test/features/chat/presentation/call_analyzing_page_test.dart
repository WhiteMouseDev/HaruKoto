import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/constants/colors.dart';
import 'package:harukoto_mobile/features/chat/data/chat_repository.dart';
import 'package:harukoto_mobile/features/chat/data/models/conversation_journey_episode.dart';
import 'package:harukoto_mobile/features/chat/data/models/feedback_model.dart';
import 'package:harukoto_mobile/features/chat/presentation/call_analyzing_page.dart';
import 'package:harukoto_mobile/features/chat/presentation/conversation_feedback_page.dart';
import 'package:harukoto_mobile/features/chat/providers/chat_provider.dart';
import 'package:harukoto_mobile/features/chat/providers/voice_call_session_provider.dart';

void main() {
  group('CallAnalyzingPage', () {
    testWidgets('awaits save confirmation without depicting completed steps',
        (tester) async {
      final release = Completer<void>();
      final repository = _FakeChatRepository(
        response: const LiveFeedbackResponse(
          conversationId: '',
          xpEarned: 0,
          events: [],
        ),
        blocker: release.future,
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('read-owner'),
          currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
          chatRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          home: CallAnalyzingPage(
            request: VoiceCallAnalysisRequest(
              conversationId: 'prepared-call',
              transcript: [
                {'role': 'user', 'text': 'こんにちは'},
              ],
              durationSeconds: 24,
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(repository.calls, 1);
      expect(find.text('대화를 정리하고 있어요'), findsOneWidget);
      expect(find.text('기록 저장'), findsNothing);
      expect(find.text('완료'), findsNothing);
      expect(find.text('기록 다시 저장하기'), findsNothing);
      expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          isNull);

      release.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final overlay = find.descendant(
        of: find.byType(CallAnalyzingPage),
        matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
      );
      expect(
          tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(overlay).value,
          SystemUiOverlayStyle.light);
      expect(find.text('저장 상태를 확인하지 못했어요'), findsOneWidget);
      expect(find.text('기록 다시 저장하기'), findsOneWidget);
      expect(repository.ids, ['prepared-call']);
    });

    testWidgets('navigates to the feedback report after analysis completes',
        (tester) async {
      final repository = _FakeChatRepository(
        response: LiveFeedbackResponse(
          conversationId: 'conversation-1',
          feedbackSummary: _buildFeedbackSummary(),
          xpEarned: 8,
          events: const [],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAccountIdProvider.overrideWithValue('read-owner'),
            currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
            chatRepositoryProvider.overrideWith((ref) => repository),
          ],
          child: MaterialApp(
            home: CallAnalyzingPage(
              request: const VoiceCallAnalysisRequest(
                transcript: [
                  {'role': 'user', 'text': 'こんにちは'},
                ],
                durationSeconds: 24,
                characterName: 'Unknown',
                scenarioId: 'scenario-1',
              ),
              feedbackLauncher: (context, analysis) {
                return Navigator.of(context).pushReplacement<void, void>(
                  PageRouteBuilder<void>(
                    pageBuilder: (_, __, ___) => ConversationFeedbackPage(
                      conversationId: analysis.conversationId!,
                      initialFeedback: analysis.feedbackSummary,
                      ownerAccountId: 'read-owner',
                    ),
                    transitionDuration: Duration.zero,
                    reverseTransitionDuration: Duration.zero,
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 350));

      expect(repository.calls, 1);
      expect(find.text('회화 리포트'), findsOneWidget);
      expect(find.text('잘한 점'), findsOneWidget);
      expect(find.text('🦊'), findsNothing);
      expect(find.text('상세 점수 보기'), findsOneWidget);
    });

    testWidgets('scenario save status retries with the same prepared ID',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final blocked = Completer<void>();
      final repository = _FakeChatRepository(
        response: const LiveFeedbackResponse(
          conversationId: '',
          xpEarned: 0,
          events: [],
        ),
        nextResponse: LiveFeedbackResponse(
          conversationId: 'prepared-call',
          feedbackSummary: _buildFeedbackSummary(),
          xpEarned: 0,
          events: const [],
        ),
        blocker: blocked.future,
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('read-owner'),
          currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
          chatRepositoryProvider.overrideWithValue(repository)
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(body: Text('실전회화 홈')),
        ),
      ));
      unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const CallAnalyzingPage(
          request: VoiceCallAnalysisRequest(
            conversationId: 'prepared-call',
            scenarioId: 'scenario-1',
            transcript: [
              {'role': 'user', 'text': 'こんにちは'},
            ],
            durationSeconds: 24,
          ),
        ),
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('연습 마무리'), findsOneWidget);
      expect(find.text('대화를 정리하고 있어요'), findsOneWidget);
      expect(find.text('대화 기록을 저장했어요'), findsNothing);
      final analyzingPage = find.byType(CallAnalyzingPage);
      expect(
        tester
            .widget<Scaffold>(find.descendant(
              of: analyzingPage,
              matching: find.byType(Scaffold),
            ))
            .backgroundColor,
        AppColors.lightBackground,
      );
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 350));
      expect(analyzingPage, findsOneWidget);
      expect(ModalRoute.of(tester.element(analyzingPage))?.isCurrent, isTrue);

      blocked.complete();
      await tester.pumpAndSettle();
      expect(find.text('저장 상태를 확인하지 못했어요'), findsOneWidget);
      final retry = find.text('기록 다시 저장하기');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text('회화 리포트'), findsOneWidget);
      expect(repository.ids, ['prepared-call', 'prepared-call']);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'social call saves first and analyzes only after an explicit request',
        (tester) async {
      final repository = _FakeChatRepository(
          response: const LiveFeedbackResponse(
        conversationId: 'stable-id',
        xpEarned: 0,
        events: [],
      ));
      await tester.pumpWidget(ProviderScope(
          overrides: [
            currentAccountIdProvider.overrideWithValue('read-owner'),
            currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
            chatRepositoryProvider.overrideWith((ref) => repository),
          ],
          child: const MaterialApp(
              home: CallAnalyzingPage(
                  request: VoiceCallAnalysisRequest(
            conversationId: 'stable-id',
            transcript: [
              {'role': 'user', 'text': 'こんにちは'}
            ],
            durationSeconds: 24,
            characterName: '하루',
            analysisEnabled: false,
          )))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('하루와의 통화를 마쳤어요'), findsOneWidget);
      expect(find.text('원할 때 피드백 보기'), findsOneWidget);
      expect(repository.analysisFlags, [false]);
      await tester.pump(const Duration(seconds: 2));
      expect(repository.calls, 1);
      await tester.tap(find.text('원할 때 피드백 보기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(repository.analysisFlags, [false, true]);
      expect(repository.ids, ['stable-id', 'stable-id']);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });

    testWidgets('keeps a saved failed analysis available for retry',
        (tester) async {
      final repository = _FakeChatRepository(
        response: const LiveFeedbackResponse(
          conversationId: 'conversation-generation-failed',
          feedbackError: 'generation_failed',
          xpEarned: 0,
          events: [],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAccountIdProvider.overrideWithValue('read-owner'),
            currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
            chatRepositoryProvider.overrideWith((ref) => repository),
          ],
          child: const MaterialApp(
            home: CallAnalyzingPage(
              request: VoiceCallAnalysisRequest(
                transcript: [
                  {'role': 'user', 'text': 'こんにちは'},
                ],
                durationSeconds: 24,
                characterName: 'Unknown',
                scenarioId: 'scenario-1',
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 3));

      expect(repository.calls, 1);
      expect(find.text('피드백을 만들지 못했어요'), findsOneWidget);
      expect(find.text('피드백 다시 만들기'), findsOneWidget);
      expect(find.text('돌아가기'), findsOneWidget);
    });

    testWidgets(
        'saved pilot call offers optional goal check and existing feedback',
        (tester) async {
      final episode = tokyoFirstDayEpisodes[1];
      final repository = _FakeChatRepository(
        response: LiveFeedbackResponse(
          conversationId: 'pilot-call',
          feedbackSummary: _buildFeedbackSummary(),
          xpEarned: 8,
          events: const [],
        ),
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('read-owner'),
          currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
          chatRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => CallAnalyzingPage(
                      request: VoiceCallAnalysisRequest(
                        scenarioId: episode.scenarioId,
                        transcript: [
                          {'role': 'user', 'text': episode.examples.first},
                        ],
                        durationSeconds: 24,
                      ),
                    ),
                  ),
                ),
                child: const Text('실전회화'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('실전회화'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(find.text('내가 말해본 목표'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      await tester.tap(find.text(episode.goals.first));
      await tester.pump();
      expect(
          tester
              .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
              .value,
          isTrue);
      await tester.ensureVisible(find.text('원할 때 피드백 보기'));
      await tester.tap(find.text('원할 때 피드백 보기'));
      await tester.pumpAndSettle();
      expect(find.text('회화 리포트'), findsOneWidget);
      expect(repository.analysisFlags, [true]);

      await tester.tap(find.descendant(
          of: find.byType(AppBar), matching: find.byType(IconButton)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('연습 마치기'));
      await tester.tap(find.text('연습 마치기'));
      await tester.pumpAndSettle();
      expect(find.text('실전회화'), findsOneWidget);
      expect(repository.calls, 1);
    });

    testWidgets('saved pilot with a feedback error can retry the same record',
        (tester) async {
      final repository = _FakeChatRepository(
        response: const LiveFeedbackResponse(
          conversationId: 'pilot-call',
          feedbackError: 'generation_failed',
          xpEarned: 0,
          events: [],
        ),
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('read-owner'),
          currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
          chatRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          home: CallAnalyzingPage(
            request: VoiceCallAnalysisRequest(
              conversationId: 'pilot-call',
              scenarioId: tokyoFirstDayEpisodes[1].scenarioId,
              transcript: const [
                {'role': 'user', 'text': '荷物を預けてもいいですか。'},
              ],
              durationSeconds: 24,
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(find.text('피드백을 만들지 못했어요'), findsOneWidget);
      expect(find.text('피드백 다시 만들기'), findsNothing);
      expect(find.text('돌아가기'), findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('내가 말해본 목표'), findsOneWidget);
      expect(find.text('피드백을 만들지 못했어요'), findsOneWidget);
      await tester.ensureVisible(find.text('피드백 다시 만들기'));
      await tester.tap(find.text('피드백 다시 만들기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(repository.ids, ['pilot-call', 'pilot-call']);
      expect(find.text('피드백 다시 만들기'), findsOneWidget);
    });

    testWidgets(
        'after a retry the summary reopens its completed feedback without a request',
        (tester) async {
      final repository = _FakeChatRepository(
        response: const LiveFeedbackResponse(
          conversationId: 'pilot-call',
          feedbackError: 'generation_failed',
          xpEarned: 0,
          events: [],
        ),
        nextResponse: LiveFeedbackResponse(
          conversationId: 'pilot-call',
          feedbackSummary: _buildFeedbackSummary(),
          xpEarned: 0,
          events: const [],
        ),
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('read-owner'),
          currentAccountReaderProvider.overrideWithValue(() => 'read-owner'),
          chatRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          home: CallAnalyzingPage(
            request: VoiceCallAnalysisRequest(
              conversationId: 'pilot-call',
              scenarioId: tokyoFirstDayEpisodes[1].scenarioId,
              transcript: const [
                {'role': 'user', 'text': '荷物を預けてもいいですか。'},
              ],
              durationSeconds: 24,
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      final retry = find.text('피드백 다시 만들기');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(find.text('회화 리포트'), findsOneWidget);
      await tester.tap(find.byTooltip('뒤로 가기'));
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      final openFeedback = find.text('원할 때 피드백 보기');
      await tester.ensureVisible(openFeedback);
      await tester.tap(openFeedback);
      await tester.pumpAndSettle();
      expect(find.text('회화 리포트'), findsOneWidget);
      expect(repository.ids, ['pilot-call', 'pilot-call']);
    });
  });

  testWidgets('feedback highlights precede expandable details at large text',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('read-owner'),
          currentAccountReaderProvider.overrideWithValue(() => 'read-owner')
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const ConversationFeedbackPage(
            conversationId: 'feedback-report',
            ownerAccountId: 'read-owner',
            initialFeedback: FeedbackSummary(
              overallScore: 75,
              fluency: 70,
              accuracy: 60,
              vocabularyDiversity: 50,
              naturalness: 40,
              strengths: ['정중하게 부탁했어요.'],
              improvements: ['찾아갈 시간도 물어보세요.'],
              recommendedExpressions: [
                RecommendedExpression(
                  ja: '荷物を預けてもいいですか。',
                  ko: '짐을 맡겨도 될까요?',
                ),
                RecommendedExpression(
                  ja: '何時までですか。',
                  ko: '몇 시까지인가요?',
                ),
              ],
              corrections: [
                GrammarCorrection(
                  original: '荷物を預けていい。',
                  corrected: '荷物を預けてもいいですか。',
                  explanation: '정중한 질문 형태로 바꿨어요.',
                ),
              ],
              translatedTranscript: [
                TranslatedMessage(
                  role: 'user',
                  ja: '荷物を預けていい。',
                  ko: '짐을 맡겨도 돼.',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final recall = find.text('혼자 다시 말해보기');
    final save = find.text('단어장에 표현 저장');
    expect(tester.getCenter(recall).dy, lessThan(tester.getCenter(save).dy));
    await tester.scrollUntilVisible(find.text('잘한 점'), 120);
    await tester.scrollUntilVisible(find.text('다음에 해볼 것'), 120);

    final details = find.text('점수 · 교정 · 추가 표현');
    await tester.scrollUntilVisible(details, 160);
    expect(find.text('어휘 다양성'), findsNothing);
    await tester.tap(details);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('어휘 다양성'), 160);
    await tester.scrollUntilVisible(find.text('대화 내역'), 160);
    await tester.scrollUntilVisible(find.text('何時までですか。'), 160);
    expect(find.text('몇 시까지인가요?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeChatRepository extends ChatRepository {
  _FakeChatRepository(
      {required this.response, this.nextResponse, this.blocker});

  final LiveFeedbackResponse response;
  final LiveFeedbackResponse? nextResponse;
  final Future<void>? blocker;
  int calls = 0;
  final analysisFlags = <bool>[];
  final ids = <String?>[];

  @override
  Future<LiveFeedbackResponse> sendLiveFeedback({
    required List<Map<String, String>> transcript,
    required int durationSeconds,
    bool analysisEnabled = true,
    String? conversationId,
    String? scenarioId,
    String? characterId,
  }) async {
    final attempt = ++calls;
    analysisFlags.add(analysisEnabled);
    ids.add(conversationId);
    await blocker;
    return attempt == 1 ? response : nextResponse ?? response;
  }
}

FeedbackSummary _buildFeedbackSummary() {
  return const FeedbackSummary(
    overallScore: 91,
    fluency: 88,
    accuracy: 90,
    vocabularyDiversity: 87,
    naturalness: 92,
    strengths: ['자연스럽게 인사를 시작했어요'],
    improvements: ['문장을 조금 더 길게 말해보세요'],
    recommendedExpressions: [],
    corrections: [],
    translatedTranscript: [],
  );
}
