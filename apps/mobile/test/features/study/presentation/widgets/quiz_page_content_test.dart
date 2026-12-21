import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/core/providers/learning_text_size_provider.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_question_model.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/cloze_quiz.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/four_choice_quiz.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/quiz_page_content.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/quiz_saving_overlay.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/quiz_special_mode_content.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/quiz_standard_mode_content.dart';
import 'package:harukoto_mobile/features/study/providers/quiz_session_provider.dart';
import 'package:harukoto_mobile/shared/widgets/bottom_nav.dart';
import 'package:harukoto_mobile/shared/widgets/learning_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('QuizPageContent', () {
    testWidgets(
        'all saved answers allow completion without reading a missing question',
        (tester) async {
      var completed = 0;
      await _pumpQuizPageContent(
        tester,
        session: QuizSessionState(
            loading: false,
            questions: [_multipleChoiceQuestion()],
            currentIndex: 1),
        onComplete: () => completed++,
      );
      expect(find.text('모든 답안이 저장됐어요'), findsOneWidget);
      expect(find.byType(FourChoiceQuiz), findsNothing);
      await tester.tap(find.text('결과 확인하기'));
      expect(completed, 1);
    });

    testWidgets('shows loading state', (tester) async {
      await _pumpQuizPageContent(
        tester,
        session: const QuizSessionState(loading: true),
      );

      expect(find.text('퀴즈를 준비하고 있어요...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('shows a recoverable load error instead of review empty state',
        (tester) async {
      var retried = false;
      await _pumpQuizPageContent(tester,
          session: const QuizSessionState(
            loading: false,
            resolvedMode: 'review',
            loadError: '로그인이 필요합니다.',
          ),
          onRetryLoad: () => retried = true);
      expect(find.text('퀴즈를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('로그인이 필요합니다.'), findsOneWidget);
      expect(find.text('복습할 문제가 없어요!'), findsNothing);
      await tester.tap(find.text('다시 불러오기'));
      await tester.pump();
      expect(retried, isTrue);
    });

    testWidgets('uncertain new-start failure offers exit without a POST retry',
        (tester) async {
      var exited = false;
      await _pumpQuizPageContent(tester,
          session: const QuizSessionState(
            loading: false,
            loadError: '잠시 후 다시 시도해 주세요.',
          ),
          onExit: () => exited = true);
      expect(find.text('다시 불러오기'), findsNothing);
      expect(find.textContaining('퀴즈 탭에서 저장된 퀴즈를 확인해 주세요.'), findsOneWidget);
      expect(find.text('이 레벨의 콘텐츠를 준비하고 있어요'), findsNothing);
      await tester.tap(find.text('돌아가기'));
      expect(exited, isTrue);
    });

    testWidgets('shows review empty state and exits', (tester) async {
      var exited = false;

      await _pumpQuizPageContent(
        tester,
        session: const QuizSessionState(
          loading: false,
          resolvedMode: 'review',
        ),
        onExit: () {
          exited = true;
        },
      );

      expect(find.text('복습할 문제가 없어요!'), findsOneWidget);

      await tester.tap(find.text('돌아가기'));
      await tester.pump();

      expect(exited, isTrue);
    });

    testWidgets('grades the selected vocabulary option only after confirmation',
        (tester) async {
      String? selectedOptionId;

      await _pumpQuizPageContent(
        tester,
        session: QuizSessionState(
          loading: false,
          questions: [_multipleChoiceQuestion()],
        ),
        onAnswer: (optionId) {
          selectedOptionId = optionId;
        },
      );

      expect(find.text('N5 단어퀴즈'), findsOneWidget);
      expect(find.byType(QuizStandardModeContent), findsOneWidget);
      expect(find.byType(FourChoiceQuiz), findsOneWidget);
      expect(find.text('食べる'), findsOneWidget);
      expect(find.text('たべる'), findsOneWidget);

      final confirm = find.widgetWithText(FilledButton, '정답 확인');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      final firstOption = find.text('먹다');
      final secondOption = find.text('보다');
      final firstPosition = tester.getCenter(firstOption);
      final secondPosition = tester.getCenter(secondOption);
      await tester.tap(firstOption);
      await tester.pump();
      expect(selectedOptionId, isNull);
      final choices =
          tester.widget<FourChoiceQuiz>(find.byType(FourChoiceQuiz));
      expect(choices.selectedOptionId, 'o1');
      expect(choices.answered, isFalse);
      expect(tester.getCenter(firstOption), firstPosition);
      expect(tester.getCenter(secondOption), secondPosition);

      await tester.tap(confirm);
      expect(selectedOptionId, 'o1');
    });

    testWidgets('uses the resumed quiz type for immediate grading',
        (tester) async {
      String? selectedOptionId;
      await _pumpQuizPageContent(
        tester,
        session: QuizSessionState(
          loading: false,
          sessionQuizType: 'GRAMMAR',
          questions: [_multipleChoiceQuestion()],
        ),
        onAnswer: (optionId) => selectedOptionId = optionId,
      );

      expect(find.text('정답 확인'), findsNothing);
      await tester.tap(find.text('먹다'));
      expect(selectedOptionId, 'o1');
    });

    testWidgets('forwards cloze option id through special answer callback',
        (tester) async {
      String? capturedQuestionId;
      bool? capturedIsCorrect;
      String? capturedQuestionType;
      String? capturedOptionId;

      await _pumpQuizPageContent(
        tester,
        session: QuizSessionState(
          loading: false,
          resolvedMode: 'cloze',
          questions: [_clozeQuestion()],
        ),
        onSubmitSpecialAnswer: (
          questionId,
          isCorrect,
          questionType, {
          optionId,
        }) {
          capturedQuestionId = questionId;
          capturedIsCorrect = isCorrect;
          capturedQuestionType = questionType;
          capturedOptionId = optionId;
        },
      );

      final clozeQuiz = tester.widget<ClozeQuiz>(find.byType(ClozeQuiz));
      clozeQuiz.onAnswer('q-cloze', 'o2', true);

      expect(find.byType(QuizSpecialModeContent), findsOneWidget);
      expect(capturedQuestionId, 'q-cloze');
      expect(capturedIsCorrect, isTrue);
      expect(capturedQuestionType, 'CLOZE');
      expect(capturedOptionId, 'o2');
    });

    testWidgets('large arrangement text leaves room to read the first choices',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(402, 874));
      tester.platformDispatcher.textScaleFactorTestValue = 53 / 17;
      tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.view.resetPadding();
      });
      await _pumpQuizPageContent(
        tester,
        quizType: 'SENTENCE_ARRANGE',
        session: const QuizSessionState(
          loading: false,
          resolvedMode: 'arrange',
          questions: [
            QuizQuestionModel(
              questionId: 'a1',
              questionText: '과일 중에서 사과를 가장 좋아합니다',
              options: [],
              correctOptionId: '',
              tokens: ['くだもの', 'の', 'なか', 'で', 'りんご', 'が', 'いちばん', 'すきです'],
            ),
          ],
        ),
        bottomNavigationBar: BottomNav(currentIndex: 2, onTap: (_) {}),
      );
      await tester.pumpAndSettle();

      expect(find.text('N5 문장배열'), findsOneWidget);
      final scroll = find.byType(SingleChildScrollView);
      final viewport = tester.getRect(scroll);
      final choices = [
        for (var index = 0; index < 8; index++)
          tester.getRect(find.descendant(
            of: find.byKey(ValueKey('sentence-arrange-bank-$index')),
            matching: find.byType(Text),
          )),
      ];
      final top =
          choices.map((choice) => choice.top).reduce((a, b) => a < b ? a : b);
      expect(
        choices.where((choice) => choice.top == top),
        everyElement(
            predicate<Rect>((choice) => choice.bottom <= viewport.bottom)),
      );
      expect(find.descendant(of: scroll, matching: find.text('정답 확인')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final (device, viewport, systemScale) in [
      ('compact iOS', const Size(375, 667), 53 / 17),
      ('compact Android', const Size(320, 600), 2.0),
    ]) {
      for (final size in [
        LearningTextSize.system,
        LearningTextSize.extraLarge
      ]) {
        testWidgets(
            '$device ${size.name} keeps quiz actions visible after grading',
            (tester) async {
          await tester.binding.setSurfaceSize(viewport);
          tester.platformDispatcher.textScaleFactorTestValue = systemScale;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
          addTearDown(() async {
            await tester.binding.setSurfaceSize(null);
            tester.platformDispatcher.clearTextScaleFactorTestValue();
            tester.view.resetPadding();
          });
          var completed = 0;
          final grades = <bool>[];
          await _pumpQuizPageContent(
            tester,
            quizType: 'SENTENCE_ARRANGE',
            learningTextSize: size,
            session: const QuizSessionState(
              loading: false,
              resolvedMode: 'arrange',
              questions: [
                QuizQuestionModel(
                  questionId: 'arrange-1',
                  questionText: '일본어와 영어 중에서 어느 것이 어렵습니까',
                  tokens: [
                    'にほんご',
                    'と',
                    'えいご',
                    'と',
                    'どちら',
                    'が',
                    'むずかしい',
                    'です',
                    'か',
                  ],
                  distractors: ['ぼうし', 'くち', 'いす'],
                  options: [],
                  correctOptionId: '',
                ),
                QuizQuestionModel(
                  questionId: 'arrange-2',
                  questionText: '아침에 일어나서 세수를 하고 밥을 먹습니다',
                  tokens: [
                    'あさ',
                    'おきて',
                    'かお',
                    'を',
                    'あらって',
                    'ごはん',
                    'を',
                    'たべます',
                  ],
                  distractors: ['くち', 'いす', 'めがね'],
                  options: [],
                  correctOptionId: '',
                ),
              ],
            ),
            bottomNavigationBar: BottomNav(currentIndex: 2, onTap: (_) {}),
            onSubmitSpecialAnswer: (_, isCorrect, __, {optionId}) {
              grades.add(isCorrect);
            },
            onComplete: () => completed++,
          );
          await tester.pumpAndSettle();
          final scroll = find.byType(SingleChildScrollView);
          final action = find.byKey(const ValueKey('sentence-arrange-action'));

          for (final (count, nextLabel) in [(9, '다음 문제'), (8, '결과 보기')]) {
            for (var slot = 0; slot < count; slot++) {
              final choice = find.descendant(
                of: find.byKey(ValueKey('sentence-arrange-bank-$slot')),
                matching: find.byType(OutlinedButton),
              );
              await tester.ensureVisible(choice);
              await tester.tap(choice);
              await tester.pumpAndSettle();
            }
            await tester.ensureVisible(action);
            await tester.tap(action);
            await tester.pumpAndSettle();

            expect(find.text(nextLabel).hitTestable(), findsOneWidget);
            expect(tester.getRect(action).bottom,
                lessThanOrEqualTo(tester.getRect(scroll).bottom + 0.5));
            await tester.tap(action);
            await tester.pumpAndSettle();
          }
          expect(grades, [true, true]);
          expect(completed, 1);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets(
        'saving blocks duplicate result actions while preserving the quiz',
        (tester) async {
      var nextCalls = 0;
      await _pumpQuizPageContent(
        tester,
        session: QuizSessionState(
            loading: false,
            questions: [_multipleChoiceQuestion()],
            answered: true,
            isCorrect: true,
            completing: true),
        onNext: () => nextCalls++,
      );
      expect(find.text('답안 저장 중'), findsOneWidget);
      final barrier = find.descendant(
        of: find.byType(QuizSavingOverlay),
        matching: find.byType(ModalBarrier),
      );
      expect(tester.widget<ModalBarrier>(barrier).dismissible, isFalse);
      expect(find.byType(FourChoiceQuiz), findsOneWidget);
      await tester.tap(find.text('결과 보기'), warnIfMissed: false);
      expect(nextCalls, 0);
    });

    testWidgets('maximum text keeps saving centered and retry reachable',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 320));
      tester.platformDispatcher.textScaleFactorTestValue = 53 / 17;
      tester.view.padding = const FakeViewPadding(top: 16, bottom: 20);
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.view.resetPadding();
      });
      final session = QuizSessionState(
        loading: false,
        questions: [_multipleChoiceQuestion()],
        currentIndex: 1,
      );
      await _pumpQuizPageContent(tester,
          session: session.copyWith(completing: true));

      final saving = find.text('답안 저장 중');
      expect(tester.getCenter(saving).dx, 160);
      expect(tester.getRect(saving).left, greaterThanOrEqualTo(24));
      expect(tester.widget<Text>(saving).textAlign, TextAlign.center);
      expect(tester.takeException(), isNull);

      const message = '답안을 저장하지 못했어요. 인터넷에 다시 연결하고 다시 시도해주세요.';
      var retries = 0;
      await _pumpQuizPageContent(tester,
          session: session.copyWith(
            completionError: const ApiException(message: message),
          ),
          onComplete: () => retries++);
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      final retry = find.widgetWithText(FilledButton, '다시 시도');
      expect(retry.hitTestable(), findsOneWidget);
      expect(tester.getRect(retry).bottom, lessThanOrEqualTo(300));
      await tester.tap(retry);
      expect(retries, 1);
      expect(tester.takeException(), isNull);
    });

    for (final mode in [null, 'matching']) {
      testWidgets('save failure offers a persistent retry in $mode mode',
          (tester) async {
        var retryCalls = 0;
        await _pumpQuizPageContent(
          tester,
          session: QuizSessionState(
              loading: false,
              resolvedMode: mode,
              questions: [_multipleChoiceQuestion()],
              completionError:
                  const ApiException(message: '답안을 저장하지 못했어요. 다시 시도해주세요.')),
          onComplete: () => retryCalls++,
        );
        await tester.pump(const Duration(seconds: 10));
        expect(find.text('답안을 저장하지 못했어요. 다시 시도해주세요.'), findsOneWidget);
        await tester.tap(find.text('다시 시도'));
        expect(retryCalls, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('fully saved resumed $mode quiz can request its result',
          (tester) async {
        var completionCalls = 0;
        final session = QuizSessionState(
            loading: false,
            resolvedMode: mode,
            questions: [_multipleChoiceQuestion()],
            currentIndex: 1);
        await _pumpQuizPageContent(tester,
            session: session, onComplete: () => completionCalls++);
        expect(session.headerCount, mode == null ? '1/1' : '1/1 저장');
        expect(find.text('모든 답안이 저장됐어요'), findsOneWidget);
        await tester.tap(find.text('결과 확인하기'));
        expect(completionCalls, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

Future<void> _pumpQuizPageContent(
  WidgetTester tester, {
  required QuizSessionState session,
  String quizType = 'VOCABULARY',
  String jlptLevel = 'N5',
  VoidCallback? onBackRequested,
  VoidCallback? onExit,
  ValueChanged<String>? onAnswer,
  VoidCallback? onNext,
  VoidCallback? onComplete,
  QuizSpecialAnswerHandler? onSubmitSpecialAnswer,
  VoidCallback? onRetryLoad,
  Widget? bottomNavigationBar,
  LearningTextSize learningTextSize = LearningTextSize.system,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentAccountIdProvider.overrideWithValue('test-account'),
        currentAccountReaderProvider.overrideWithValue(() => 'test-account'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
      ],
      child: MaterialApp(
        builder: (context, child) => LearningTextSizeScope(
          size: learningTextSize,
          child: child!,
        ),
        home: QuizPageContent(
          session: session,
          quizType: quizType,
          jlptLevel: jlptLevel,
          bottomNavigationBar: bottomNavigationBar,
          onBackRequested: onBackRequested ?? () {},
          onExit: onExit ?? () {},
          onRetryLoad: onRetryLoad,
          onAnswer: onAnswer ?? (_) {},
          onNext: onNext ?? () {},
          onComplete: onComplete ?? () {},
          onSubmitSpecialAnswer: onSubmitSpecialAnswer ??
              (
                _,
                __,
                ___, {
                optionId,
              }) {},
        ),
      ),
    ),
  );
}

QuizQuestionModel _multipleChoiceQuestion() {
  return const QuizQuestionModel(
    questionId: 'q-1',
    questionText: '食べる',
    questionSubText: 'たべる',
    options: [
      QuizOption(id: 'o1', text: '먹다'),
      QuizOption(id: 'o2', text: '보다'),
    ],
    correctOptionId: 'o1',
  );
}

QuizQuestionModel _clozeQuestion() {
  return const QuizQuestionModel(
    questionId: 'q-cloze',
    questionText: '私は ____ を 食べます。',
    sentence: '私は {blank} を 食べます。',
    translation: '저는 ____ 를 먹습니다.',
    options: [
      QuizOption(id: 'o1', text: 'りんご'),
      QuizOption(id: 'o2', text: 'ごはん'),
    ],
    correctOptionId: 'o2',
  );
}
