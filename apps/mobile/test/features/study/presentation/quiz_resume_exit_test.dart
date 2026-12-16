import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/features/home/data/models/dashboard_model.dart';
import 'package:harukoto_mobile/features/home/providers/home_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_question_model.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_session_model.dart';
import 'package:harukoto_mobile/features/study/data/models/saved_quiz_model.dart';
import 'package:harukoto_mobile/features/study/data/models/smart_preview_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/presentation/quiz_page.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/quiz_page_content.dart';
import 'package:harukoto_mobile/features/study/providers/quiz_session_provider.dart';
import 'package:harukoto_mobile/features/study/providers/saved_quiz_provider.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('exit dialog fits both actions at maximum text on a narrow phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    tester.platformDispatcher.textScaleFactorTestValue = 53 / 17;
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentAccountIdProvider.overrideWithValue('quiz-answer-fixture'),
      currentAccountReaderProvider
          .overrideWithValue(() => 'quiz-answer-fixture'),
      studyRepositoryProvider.overrideWithValue(_DelayedAnswerRepository()),
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: QuizPage(count: 2)),
    ));
    try {
      await tester.pumpAndSettle();
      tester
          .widget<QuizPageContent>(find.byType(QuizPageContent))
          .onBackRequested();
      await tester.pumpAndSettle();
      final exit = find.widgetWithText(OutlinedButton, '종료');
      final cancel = find.widgetWithText(FilledButton, '취소');
      expect(tester.getRect(exit).bottom, lessThan(tester.getRect(cancel).top));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(Duration.zero);
      container.dispose();
    }
  });

  for (final failFirstSave in [false, true]) {
    testWidgets(
        'partial exit drains POST, blocks failed writes and retries (failFirst=$failFirstSave)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repository = _DelayedAnswerRepository()
        ..failedWrites = failFirstSave ? 1 : 0;
      var dashboardReads = 0;
      final container = ProviderContainer(overrides: [
        dashboardProvider.overrideWith((ref) async {
          dashboardReads++;
          return DashboardModel.fromJson({
            'today': {
              'vocabularyGoal': {
                'date': '2026-10-30',
                'answeredCount': repository.savedAnswers,
              },
            },
          });
        }),
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentAccountIdProvider.overrideWithValue('quiz-answer-fixture'),
        currentAccountReaderProvider
            .overrideWithValue(() => 'quiz-answer-fixture'),
        studyRepositoryProvider.overrideWithValue(repository),
      ]);
      try {
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Consumer(builder: (context, ref, child) {
              final progress = ref.watch(incompleteQuizProvider).value;
              final daily = ref.watch(dashboardProvider).value;
              final saved = ref.watch(savedQuizListProvider).value;
              final preview = ref
                  .watch(smartPreviewProvider(
                      (category: 'VOCABULARY', jlptLevel: 'N5')))
                  .value;
              return Scaffold(
                  body: Column(children: [
                Text('저장 ${progress?.answeredCount ?? 0}/2'),
                Text(
                    '오늘 ${daily?.today.vocabularyGoal?.answeredCount ?? 0}/20'),
                Text('목록 ${saved?.sessions.length ?? 0}개'),
                Text('복습 ${preview?.sessionDistribution.review ?? 0}문제'),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    quizRoute(const QuizPage(count: 2)),
                  ),
                  child: const Text('퀴즈 열기'),
                ),
                if (progress != null)
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      quizRoute(QuizPage(
                        count: progress.totalQuestions,
                        resumeSessionId: progress.id,
                      )),
                    ),
                    child: const Text('이어 풀기'),
                  ),
              ]));
            }),
          ),
        ));
        await tester.pumpAndSettle();
        expect(repository.sessionReads, 1);
        expect(dashboardReads, 1);
        expect(repository.savedListReads, 1);
        expect(repository.previewReads, 1);
        expect(find.text('복습 2문제'), findsOneWidget);
        await tester.tap(find.text('퀴즈 열기'));
        await tester.pumpAndSettle();
        final confirm = find.widgetWithText(FilledButton, '정답 확인');
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tester.tap(find.text('개'));
        await tester.pump();
        expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
        expect(repository.writeAttempts, isEmpty);
        expect(find.text('아쉬워요!'), findsNothing);
        await tester.tap(find.text('고양이'));
        await tester.pump();
        expect(repository.writeAttempts, isEmpty);
        expect(find.text('정답이에요!'), findsNothing);

        await tester.tap(confirm);
        await tester.tap(confirm);
        await tester.pump();
        expect(find.text('정답이에요!'), findsOneWidget);
        expect(find.text('다음 문제'), findsOneWidget);
        const confirmedAnswer = (
          sessionId: 'same-session',
          questionId: 'q1',
          selectedOptionId: 'correct',
          isCorrect: true,
        );
        expect(repository.writeAttempts, [confirmedAnswer]);
        if (!failFirstSave) {
          final next = find.widgetWithText(FilledButton, '다음 문제');
          await tester.tap(next);
          await tester.tap(next);
          await tester.pump();
          expect(find.text('Q2'), findsOneWidget);
          expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
          expect(repository.writeAttempts, [confirmedAnswer]);
        }

        void requestExit() => tester
            .widget<QuizPageContent>(find.byType(QuizPageContent))
            .onBackRequested();

        requestExit();
        if (!failFirstSave) {
          requestExit();
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget);
          expect(tester.getCenter(find.text('종료')).dx,
              lessThan(tester.getCenter(find.text('취소')).dx));
          await tester.tap(find.text('취소'));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsNothing);
          expect(find.byType(QuizPage), findsOneWidget);
          expect(container.read(quizSessionProvider).sessionId, 'same-session');
          expect(find.text('답안 저장 중'), findsNothing);
          requestExit();
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text('종료'));
        await tester.pump();
        await tester.pump();
        expect(find.byType(QuizPage), findsOneWidget);
        expect(find.text('답안 저장 중'), findsOneWidget);
        expect(repository.sessionReads, 1);

        repository.answerWrite.complete();
        await tester.pumpAndSettle();
        if (failFirstSave) {
          expect(find.byType(QuizPage), findsOneWidget);
          expect(find.text('답안을 저장하지 못했어요. 다시 시도해주세요.'), findsOneWidget);
          expect(find.text('답안 저장 중'), findsNothing);
          expect(repository.sessionReads, 1);
          expect(dashboardReads, 1);
          expect(repository.savedListReads, 1);
          expect(repository.previewReads, 1);
          tester
              .widget<QuizPageContent>(find.byType(QuizPageContent))
              .onBackRequested();
          await tester.pumpAndSettle();
          await tester.tap(find.text('종료'));
          await tester.pumpAndSettle();
        }
        expect(find.byType(QuizPage), findsNothing);
        expect(find.text('저장 1/2'), findsOneWidget);
        expect(repository.sessionReads, 2);
        expect(find.text('오늘 1/20'), findsOneWidget);
        expect(find.text('목록 1개'), findsOneWidget);
        expect(find.text('복습 1문제'), findsOneWidget);
        expect(dashboardReads, 2);
        expect(repository.savedListReads, 2);
        expect(repository.previewReads, 2);
        final expectedWrites = [
          confirmedAnswer,
          if (failFirstSave) confirmedAnswer,
        ];
        expect(repository.writeAttempts, expectedWrites);

        await tester.tap(find.text('이어 풀기'));
        await tester.pumpAndSettle();
        expect(repository.resumeRequests, ['same-session']);
        expect(find.text('Q2'), findsOneWidget);
        expect(find.text('犬'), findsOneWidget);
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

        if (!failFirstSave) {
          await tester.tap(find.text('토끼'));
          await tester.pump();
          expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
          requestExit();
          await tester.pumpAndSettle();
          await tester.tap(find.text('종료'));
          await tester.pumpAndSettle();
          expect(repository.writeAttempts, expectedWrites);
          expect(find.text('저장 1/2'), findsOneWidget);
          expect(find.text('복습 1문제'), findsOneWidget);
          expect(dashboardReads, 2);
          expect(repository.sessionReads, 2);
          expect(repository.savedListReads, 2);
          expect(repository.previewReads, 2);

          await tester.tap(find.text('이어 풀기'));
          await tester.pumpAndSettle();
          expect(find.text('Q2'), findsOneWidget);
          expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        }
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(Duration.zero);
        container.dispose();
      }
    });
  }
}

class _DelayedAnswerRepository extends Fake implements StudyRepository {
  static const _questions = [
    QuizQuestionModel(
      questionId: 'q1',
      questionText: '猫',
      options: [
        QuizOption(id: 'correct', text: '고양이'),
        QuizOption(id: 'dog', text: '개'),
        QuizOption(id: 'bird', text: '새'),
        QuizOption(id: 'fish', text: '물고기'),
      ],
      correctOptionId: 'correct',
    ),
    QuizQuestionModel(
      questionId: 'q2',
      questionText: '犬',
      options: [
        QuizOption(id: 'correct', text: '개'),
        QuizOption(id: 'rabbit', text: '토끼'),
      ],
      correctOptionId: 'correct',
    ),
  ];

  final answerWrite = Completer<void>();
  final _savedQuestionIds = <String>{};
  final writeAttempts = <({
    String sessionId,
    String questionId,
    String selectedOptionId,
    bool isCorrect,
  })>[];
  final resumeRequests = <String>[];
  int get savedAnswers => _savedQuestionIds.length;

  int sessionReads = 0;
  int savedListReads = 0;
  int previewReads = 0;
  int failedWrites = 0;

  IncompleteSessionModel get _summary => IncompleteSessionModel(
        id: 'same-session',
        quizType: 'VOCABULARY',
        jlptLevel: 'N5',
        totalQuestions: 2,
        answeredCount: savedAnswers,
        correctCount: savedAnswers,
        startedAt: '2026-10-19T01:00:00Z',
      );

  @override
  Future<IncompleteSessionModel?> fetchIncompleteQuiz() async {
    sessionReads++;
    return _summary;
  }

  @override
  Future<SavedQuizPageModel> fetchIncompleteQuizzes({
    int limit = 20,
    String? cursor,
    String? quizType,
    String? jlptLevel,
  }) async {
    savedListReads++;
    return SavedQuizPageModel(
      sessions: [if (savedAnswers > 0) SavedQuizModel.fromLegacy(_summary)],
    );
  }

  @override
  Future<SmartPreviewModel> fetchSmartPreview({
    String category = 'VOCABULARY',
    String jlptLevel = 'N5',
  }) async {
    previewReads++;
    final review = 2 - savedAnswers;
    return SmartPreviewModel(
      poolSize: PoolSize(newReady: 0, reviewDue: review, retryDue: 0),
      sessionDistribution: SessionDistribution(
          newCount: 0, review: review, retry: 0, total: review),
      dailyGoal: 20,
      todayCompleted: savedAnswers,
      overallProgress:
          OverallProgress(total: 2, studied: 0, mastered: 0, percentage: 0),
    );
  }

  @override
  Future<({String sessionId, List<QuizQuestionModel> questions, String? mode})>
      startQuiz({
    required String quizType,
    required String jlptLevel,
    required int count,
    String? mode,
    String? stageId,
  }) async =>
          (
            sessionId: 'same-session',
            mode: null,
            questions: _questions,
          );

  @override
  Future<
      ({
        String sessionId,
        List<QuizQuestionModel> questions,
        List<String> answeredQuestionIds,
        int correctCount,
        String? quizType,
        String? mode,
      })> resumeQuiz(String sessionId) async {
    resumeRequests.add(sessionId);
    return (
      sessionId: sessionId,
      questions: _questions,
      answeredQuestionIds: _savedQuestionIds.toList(),
      correctCount: savedAnswers,
      quizType: 'VOCABULARY',
      mode: 'normal',
    );
  }

  @override
  Future<void> answerQuestion({
    required String sessionId,
    required String questionId,
    required String selectedOptionId,
    required bool isCorrect,
    required int timeSpentSeconds,
    required String questionType,
  }) async {
    writeAttempts.add((
      sessionId: sessionId,
      questionId: questionId,
      selectedOptionId: selectedOptionId,
      isCorrect: isCorrect,
    ));
    await answerWrite.future;
    if (failedWrites > 0) {
      failedWrites--;
      throw TimeoutException('Synthetic failed POST');
    }
    _savedQuestionIds.add(questionId);
  }
}
