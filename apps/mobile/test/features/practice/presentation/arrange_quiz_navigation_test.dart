import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/connectivity_service.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/features/home/data/models/dashboard_model.dart';
import 'package:harukoto_mobile/features/home/providers/home_provider.dart';
import 'package:harukoto_mobile/features/practice/presentation/practice_page.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_question_model.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_result_model.dart';
import 'package:harukoto_mobile/features/study/data/models/saved_quiz_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/presentation/quiz_launch.dart';
import 'package:harukoto_mobile/features/study/presentation/quiz_page.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/wrong_answer_list.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';
import 'package:harukoto_mobile/shared/widgets/bottom_nav.dart';
import 'package:harukoto_mobile/shared/widgets/main_shell.dart';
import 'package:harukoto_mobile/shared/widgets/tts_play_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _start = ValueKey('practice-start-quiz');
const _action = ValueKey('sentence-arrange-action');

void main() {
  testWidgets('tab exit waits for durable arranged answers before navigating',
      (tester) async {
    final repository = _ArrangeRepository();
    final router = await _pumpShell(tester, repository);
    await tester.tap(find.byKey(_start));
    await tester.pumpAndSettle();

    expect(find.text('첫 문장'), findsOneWidget);
    final nav = find.byType(BottomNav);
    final action = find.byKey(_action);
    expect(nav, findsOneWidget);
    expect(tester.widget<BottomNav>(nav).currentIndex, 2);
    expect(tester.getTopLeft(nav).dy - tester.getBottomLeft(action).dy, 40);
    await tester.tap(find.bySemanticsLabel('퀴즈 탭'));
    await tester.pumpAndSettle();
    expect(find.text('퀴즈를 종료할까요?'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('sentence-arrange-bank-0')));
    await tester.pump();
    await tester.tap(action);
    await tester.pump();
    expect(find.text('정답이에요!'), findsOneWidget);
    expect(repository.writes, ['first']);

    final home = find.bySemanticsLabel('홈 탭');
    await tester.tap(home);
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.byType(QuizPage), findsOneWidget);
    expect(find.text('정답이에요!'), findsOneWidget);

    await tester.tap(home);
    await tester.pumpAndSettle();
    await tester.tap(find.text('종료'));
    await tester.pump();
    await tester.pump();
    expect(find.text('답안을 저장하고 있어요'), findsOneWidget);
    expect(find.byType(QuizPage), findsOneWidget);

    repository.firstWrite.completeError(TimeoutException('offline'));
    await tester.pumpAndSettle();
    expect(find.byType(QuizPage), findsOneWidget);
    expect(find.text('답안을 저장하지 못했어요. 다시 시도해주세요.'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/practice');

    await tester.tap(home);
    await tester.pumpAndSettle();
    await tester.tap(find.text('종료'));
    await tester.pumpAndSettle();
    expect(find.byType(QuizPage), findsNothing);
    expect(find.text('테스트 홈'), findsOneWidget);
    expect(repository.writes, ['first', 'first']);

    await tester.tap(find.bySemanticsLabel('퀴즈 탭'));
    await tester.pumpAndSettle();
    final saved = find.descendant(
      of: find.byKey(const ValueKey('saved-quiz-arrange-session')),
      matching: find.byType(FilledButton),
    );
    await tester.ensureVisible(saved);
    await tester.pumpAndSettle();
    await tester.tap(saved);
    await tester.pumpAndSettle();
    expect(repository.resumes, ['arrange-session']);
    expect(find.text('두 번째 문장'), findsOneWidget);
    expect(find.byType(BottomNav), findsOneWidget);
    final secondBank = [
      for (var index = 0; index < 3; index++)
        tester
            .getTopLeft(
              find.byKey(ValueKey('sentence-arrange-bank-$index')),
            )
            .dx,
    ];

    await tester.tap(find.byKey(const ValueKey('sentence-arrange-bank-0')));
    await tester.pumpAndSettle();
    expect(repository.writes, ['first', 'first']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('종료'));
    await tester.pumpAndSettle();
    expect(find.byType(QuizPage), findsNothing);
    expect(repository.writes, ['first', 'first']);

    await tester.ensureVisible(saved);
    await tester.pumpAndSettle();
    await tester.tap(saved);
    await tester.pumpAndSettle();
    expect(find.text('두 번째 문장'), findsOneWidget);
    expect(
      [
        for (var index = 0; index < 3; index++)
          tester
              .getTopLeft(
                find.byKey(ValueKey('sentence-arrange-bank-$index')),
              )
              .dx,
      ],
      secondBank,
    );
    final answerArea =
        find.byKey(const ValueKey('sentence-arrange-answer-area'));
    expect(
      find.descendant(of: answerArea, matching: find.text('本')),
      findsNothing,
    );
    Navigator.of(tester.element(find.byType(QuizPage))).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('saved list stays on back and closes on an approved tab switch',
      (tester) async {
    await _pumpShell(tester, _ArrangeRepository(hasSavedQuiz: true));
    final showAll = find.byKey(const ValueKey('saved-quizzes-show-all'));
    await tester.ensureVisible(showAll);
    await tester.pumpAndSettle();
    await tester.tap(showAll);
    await tester.pumpAndSettle();
    final savedLabel = find.text('저장된 퀴즈 전체 보기');
    expect(savedLabel, findsOneWidget);

    final resume = find.text('이어서 풀기');
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(find.byType(BottomNav), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('퀴즈를 종료할까요?'), findsOneWidget);
    await tester.tap(find.text('종료'));
    await tester.pumpAndSettle();
    expect(savedLabel, findsOneWidget);

    await tester.tap(resume);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('학습 탭'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('종료'));
    await tester.pumpAndSettle();
    expect(savedLabel, findsNothing);
    expect(find.byType(QuizPage), findsNothing);
    expect(find.text('테스트 학습'), findsOneWidget);
  });

  testWidgets('ordinary Practice quizzes stay full screen', (tester) async {
    await _pumpShell(tester, _ArrangeRepository());
    await tester.tap(find.byKey(const ValueKey('practice-category-LISTENING')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_start));
    await tester.pumpAndSettle();
    expect(find.byType(QuizPage), findsOneWidget);
    expect(find.byType(BottomNav), findsNothing);
    Navigator.of(tester.element(find.byType(QuizPage))).pop();
    await tester.pumpAndSettle();
  });

  for (final resumed in [false, true]) {
    testWidgets(
        'retry from an arrangement result launches a new arrangement '
        'for a ${resumed ? 'resumed' : 'stage'} quiz', (tester) async {
      final repository = _ArrangeRepository();
      repository.firstWrite.complete();
      await _pumpShell(tester, repository);
      unawaited(openQuizPageForSession(
        tester.element(find.byType(PracticePage)),
        quizType: resumed ? 'SENTENCE_ARRANGE' : 'SENTENCE',
        jlptLevel: 'N4',
        count: 7,
        mode: resumed ? null : 'arrange',
        resumeSessionId: resumed ? 'arrange-session' : null,
        stageId: resumed ? null : 'original-stage',
        onSelectPracticeTab: (_) {},
      ));
      await tester.pumpAndSettle();

      final action = find.byKey(_action);
      for (final slot in [0, 1]) {
        await tester.tap(find.byKey(ValueKey('sentence-arrange-bank-$slot')));
        await tester.pump();
        await tester.tap(action);
        await tester.pump();
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      final wrongList = find.text('틀린 문제 1개');
      await tester.ensureVisible(wrongList);
      await tester.tap(wrongList);
      await tester.pumpAndSettle();
      expect(find.text('두 번째 문장'), findsOneWidget);
      expect(find.byType(TtsPlayButton), findsNothing);
      expect(
        find.descendant(
          of: find.byType(WrongAnswerList),
          matching: find.text(''),
        ),
        findsNothing,
      );
      final retry = find.text('한 번 더 도전');
      await tester.scrollUntilVisible(retry, 150,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('오답 복습하기'), findsNothing);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(repository.starts.last, (
        quizType: 'SENTENCE_ARRANGE',
        jlptLevel: 'N4',
        count: resumed ? 2 : 7,
        mode: 'arrange',
        stageId: resumed ? null : 'original-stage',
      ));
      expect(repository.starts.length, resumed ? 1 : 2);
      expect(repository.resumes.length, resumed ? 1 : 0);
      expect(find.text('첫 문장'), findsOneWidget);
      expect(find.byType(BottomNav), findsOneWidget);
      Navigator.of(tester.element(find.byType(QuizPage))).pop();
      await tester.pumpAndSettle();
    });
  }

  testWidgets(
      'a lost start response returns to the saved quiz without retrying',
      (tester) async {
    final repository = _ArrangeRepository(loseStartResponse: true);
    final router = await _pumpShell(tester, repository);
    final initialSavedListReads = repository.savedListReads;
    await tester.tap(find.byKey(_start));
    await tester.pumpAndSettle();

    expect(find.text('퀴즈를 불러오지 못했어요'), findsOneWidget);
    expect(find.textContaining('퀴즈 탭에서 저장된 퀴즈를 확인해 주세요.'), findsOneWidget);
    expect(find.text('다시 불러오기'), findsNothing);
    expect(repository.startCalls, 1);
    expect(repository.savedListReads, initialSavedListReads + 1);

    await tester.tap(find.text('돌아가기'));
    await tester.pumpAndSettle();

    expect(find.byType(QuizPage), findsNothing);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/practice');
    expect(find.byKey(const ValueKey('saved-quiz-arrange-session')),
        findsOneWidget);
    expect(repository.startCalls, 1);
    expect(repository.savedListReads, initialSavedListReads + 1);
  });
}

Future<GoRouter> _pumpShell(
  WidgetTester tester,
  _ArrangeRepository repository,
) async {
  await tester.binding.setSurfaceSize(const Size(375, 820));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final router = GoRouter(
    initialLocation: '/practice',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          for (final (path, label) in [
            ('/home', '테스트 홈'),
            ('/study', '테스트 학습'),
            ('/practice', ''),
            ('/chat', '테스트 실전회화'),
            ('/my', '테스트 마이페이지'),
          ])
            StatefulShellBranch(routes: [
              GoRoute(
                path: path,
                builder: (context, state) => path == '/practice'
                    ? const PracticePage(initialCategory: 'SENTENCE_ARRANGE')
                    : Scaffold(body: Center(child: Text(label))),
              ),
            ]),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, __) => null,
      overrides: [
        currentAccountIdProvider.overrideWithValue('arrange-nav-test'),
        currentAccountReaderProvider
            .overrideWithValue(() => 'arrange-nav-test'),
        connectivityProvider.overrideWith((ref) => Stream.value(true)),
        sharedPreferencesProvider.overrideWithValue(prefs),
        dashboardProvider
            .overrideWith((ref) async => DashboardModel.fromJson({})),
        studyRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

class _ArrangeRepository extends Fake implements StudyRepository {
  _ArrangeRepository({
    this.hasSavedQuiz = false,
    this.loseStartResponse = false,
  });

  static const _questions = [
    QuizQuestionModel(
      questionId: 'first',
      questionText: '첫 문장',
      koreanSentence: '첫 문장',
      japaneseSentence: '猫',
      options: [],
      correctOptionId: '',
      tokens: ['猫'],
      distractors: ['犬'],
    ),
    QuizQuestionModel(
      questionId: 'second',
      questionText: '두 번째 문장',
      koreanSentence: '두 번째 문장',
      japaneseSentence: '本',
      options: [],
      correctOptionId: '',
      tokens: ['本'],
      distractors: ['机', '椅子'],
    ),
  ];

  final firstWrite = Completer<void>();
  final writes = <String>[];
  final _saved = <String>{};
  final resumes = <String>[];
  final starts = <({
    String quizType,
    String jlptLevel,
    int count,
    String? mode,
    String? stageId,
  })>[];
  final bool loseStartResponse;
  int startCalls = 0;
  int savedListReads = 0;
  bool hasSavedQuiz;
  bool _completed = false;

  @override
  Future<({String sessionId, List<QuizQuestionModel> questions, String? mode})>
      startQuiz({
    required String quizType,
    required String jlptLevel,
    required int count,
    String? mode,
    String? stageId,
  }) async {
    startCalls++;
    starts.add((
      quizType: quizType,
      jlptLevel: jlptLevel,
      count: count,
      mode: mode,
      stageId: stageId,
    ));
    if (loseStartResponse) {
      hasSavedQuiz = true;
      throw TimeoutException('The started session response was lost');
    }
    if (quizType != 'SENTENCE_ARRANGE') {
      return (
        sessionId: 'standard-session',
        questions: const [
          QuizQuestionModel(
            questionId: 'standard',
            questionText: '보통 문제',
            options: [QuizOption(id: 'correct', text: '답')],
            correctOptionId: 'correct',
          ),
        ],
        mode: null,
      );
    }
    if (mode != 'arrange') {
      return (
        sessionId: 'empty-session',
        questions: const <QuizQuestionModel>[],
        mode: 'normal',
      );
    }
    return (
      sessionId: _completed ? 'retry-arrange-session' : 'arrange-session',
      questions: _questions,
      mode: 'arrange'
    );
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
      sessions: [
        if (hasSavedQuiz)
          SavedQuizModel(
            id: 'arrange-session',
            quizType: 'SENTENCE_ARRANGE',
            jlptLevel: 'N5',
            mode: 'arrange',
            totalQuestions: _questions.length,
            answeredCount: _saved.length,
            remainingCount: _questions.length - _saved.length,
            startedAt: '2026-12-01T00:00:00Z',
            resumeStatus: 'available',
          ),
      ],
    );
  }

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
    resumes.add(sessionId);
    return (
      sessionId: sessionId,
      questions: _questions,
      answeredQuestionIds: _saved.toList(),
      correctCount: _saved.length,
      quizType: 'SENTENCE_ARRANGE',
      mode: 'arrange',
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
    writes.add(questionId);
    if (writes.length == 1) await firstWrite.future;
    _saved.add(questionId);
    hasSavedQuiz = true;
  }

  @override
  Future<QuizResultModel> completeQuiz(String sessionId,
      {String? stageId}) async {
    _completed = true;
    return const QuizResultModel(
      correctCount: 1,
      totalQuestions: 2,
      xpEarned: 10,
      accuracy: 50,
      currentXp: 10,
      xpForNext: 100,
      level: 1,
      events: [],
    );
  }

  @override
  Future<List<WrongAnswerModel>> fetchWrongAnswersBySession(
    String sessionId,
  ) async =>
      [
        WrongAnswerModel.fromJson({
          'questionId': 'second',
          'word': '두 번째 문장',
          'meaningKo': null,
        }),
      ];
}
