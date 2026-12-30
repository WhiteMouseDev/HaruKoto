import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:confetti/confetti.dart';
import 'package:go_router/go_router.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_question_model.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_result_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/presentation/quiz_result_page.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';

void main() {
  group('QuizResultPage', () {
    for (final launchPath in ['/home', '/practice']) {
      testWidgets('Home closes the quiz stack after launch from $launchPath',
          (tester) async {
        await _prepareViewport(tester);
        final rootNavigator = GlobalKey<NavigatorState>();
        final router = GoRouter(
          navigatorKey: rootNavigator,
          initialLocation: launchPath,
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (_, __, shell) => shell,
              branches: [
                for (final path in ['/home', '/practice'])
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: path,
                        builder: (_, __) => Scaffold(body: Text('tab:$path')),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            studyRepositoryProvider.overrideWithValue(_FakeStudyRepository()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ));
        await tester.pumpAndSettle();
        expect(find.text('tab:$launchPath'), findsOneWidget);

        unawaited(rootNavigator.currentState!.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('earlier-result')),
          ),
        ));
        await tester.pumpAndSettle();
        unawaited(rootNavigator.currentState!.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => QuizResultPage(
              result: _buildResult(correctCount: 10, totalQuestions: 10),
              quizType: 'VOCABULARY',
              jlptLevel: 'N4',
              sessionId: 'home-from-result',
              returnToPreviousResult: true,
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('홈으로 돌아가기'), 300);
        await tester.tap(find.text('홈으로 돌아가기'));
        await tester.pumpAndSettle();

        expect(router.routeInformationProvider.value.uri.path, '/home');
        expect(find.text('tab:/home'), findsOneWidget);
        expect(find.text('퀴즈 결과'), findsNothing);
        expect(rootNavigator.currentState!.canPop(), isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    for (final brightness in Brightness.values) {
      testWidgets('result remains usable at 320px and 2x text in $brightness',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var retryCalls = 0;
        await tester.pumpWidget(ProviderScope(
          overrides: [
            studyRepositoryProvider.overrideWithValue(_FakeStudyRepository())
          ],
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2),
                    disableAnimations: true),
                child: child!),
            home: QuizResultPage(
              result: _buildResult(correctCount: 99, totalQuestions: 100),
              quizType: 'VOCABULARY',
              jlptLevel: 'N4',
              sessionId: 'large-text',
              retryLauncher: (_) async {
                retryCalls++;
              },
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byType(ConfettiWidget), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.text('한 번 더 도전'), 350,
            scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('한 번 더 도전'));
        expect(retryCalls, 1);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      });
    }
    testWidgets('malformed wrong-answer content is visible as an error',
        (tester) async {
      final repository = _FakeStudyRepository()..loadError = TypeError();
      await _pumpResult(tester, repository);
      expect(find.text('오답을 불러오지 못했어요'), findsOneWidget);
      expect(find.text('다시 불러오기'), findsOneWidget);
      expect(find.text('이번 퀴즈에는 오답이 없어요'), findsNothing);
      expect(find.text('오답 복습하기'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('score uses the submitted result, separate from wrong details',
        (tester) async {
      await _pumpResult(tester, _FakeStudyRepository(), correctCount: 6);
      await tester.pumpAndSettle();

      expect(find.text('퀴즈 결과'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('6개'), findsOneWidget);
      expect(find.text('4개'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('틀린 문제 1개'), findsOneWidget);
      expect(find.text('다음 레벨까지 58XP'), findsOneWidget);
      expect(find.text('42/100 XP'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('loading wrong answers is visible and cannot launch review',
        (tester) async {
      final repository = _FakeStudyRepository()
        ..gate = Completer<List<WrongAnswerModel>>();
      var reviews = 0;
      await _pumpResult(tester, repository,
          reviewLauncher: (_) async => reviews++);
      expect(find.text('이번 퀴즈의 오답을 불러오고 있어요'), findsOneWidget);
      expect(find.text('오답 복습하기'), findsNothing);
      expect(reviews, 0);
      repository.gate!.complete(repository.answers);
      await tester.pump();
      await tester.pump();
      expect(find.text('틀린 문제 1개'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('GET error shows retry and reloads only the original session',
        (tester) async {
      final repository = _FakeStudyRepository()..failedLoads = 1;
      var reviews = 0;
      await _pumpResult(tester, repository,
          reviewLauncher: (_) async => reviews++);
      expect(find.text('오답을 불러오지 못했어요'), findsOneWidget);
      expect(find.text('로그인이 필요합니다.'), findsOneWidget);
      expect(find.text('이번 퀴즈에는 오답이 없어요'), findsNothing);
      expect(find.text('오답 복습하기'), findsNothing);
      expect(reviews, 0);
      await tester.ensureVisible(find.text('다시 불러오기'));
      await tester.tap(find.text('다시 불러오기'));
      await tester.pump();
      await tester.pump();
      expect(repository.sessionIds, ['session-1', 'session-1']);
      expect(find.text('틀린 문제 1개'), findsOneWidget);
      expect(find.text('오답을 불러오지 못했어요'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('all-correct result has a genuine no-wrong-answers state',
        (tester) async {
      final repository = _FakeStudyRepository();
      await _pumpResult(tester, repository, correctCount: 10);
      expect(find.text('이번 퀴즈에는 오답이 없어요'), findsOneWidget);
      expect(find.text('오답 복습하기'), findsNothing);
      expect(find.text('어순 해설'), findsNothing);
      expect(find.text('다시 불러오기'), findsNothing);
      expect(repository.fetchWrongAnswersCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('perfect arrangement results reveal the reviewed examples',
        (tester) async {
      const title = '수영을 하러 바다에 갑니다';
      const note = '목적지를 먼저 말할 수도 있어요.';
      final repository = _FakeStudyRepository();
      await _pumpResult(
        tester,
        repository,
        correctCount: 10,
        arrangeQuestions: const [
          QuizQuestionModel(
            questionId: 'with-examples',
            questionText: title,
            options: [],
            correctOptionId: '',
            tokens: ['およぎ', 'に', 'うみ', 'に', 'いきます'],
            alternateTokenOrders: [
              ['うみ', 'に', 'およぎ', 'に', 'いきます'],
            ],
            wordOrderNote: note,
          ),
          QuizQuestionModel(
            questionId: 'without-note',
            questionText: '검수 해설이 없는 문항',
            options: [],
            correctOptionId: '',
            tokens: ['えき', 'に', 'ばす', 'で', 'いきます'],
            alternateTokenOrders: [
              ['ばす', 'で', 'えき', 'に', 'いきます'],
            ],
          ),
          QuizQuestionModel(
            questionId: 'without-alternate',
            questionText: '대체 어순이 없는 문항',
            options: [],
            correctOptionId: '',
            tokens: ['こんにちは'],
            wordOrderNote: note,
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.text('100%'), findsOneWidget);
      expect(find.text('어순 해설'), findsOneWidget);
      expect(find.text('검수 해설이 없는 문항'), findsNothing);
      expect(find.text('대체 어순이 없는 문항'), findsNothing);
      expect(find.text('대표 예문'), findsNothing);

      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text('대표 예문'), findsOneWidget);
      expect(_spokenExample('およぎにうみにいきます'), findsOneWidget);
      expect(find.text('이렇게도 말해요'), findsOneWidget);
      expect(_spokenExample('うみにおよぎにいきます'), findsOneWidget);
      expect(find.text(note), findsOneWidget);
      expect(repository.fetchWrongAnswersCalls, 0);

      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text('대표 예문'), findsNothing);
      expect(find.text('이렇게도 말해요'), findsNothing);
      expect(find.text(note), findsNothing);
    });

    testWidgets('arrangement without reviewed examples keeps scrolling actions',
        (tester) async {
      await _pumpResult(
        tester,
        _FakeStudyRepository(),
        correctCount: 10,
        arrangeQuestions: const [
          QuizQuestionModel(
            questionId: 'without-reviewed-note',
            questionText: '버스로 역에 갑니다',
            options: [],
            correctOptionId: '',
            tokens: ['えき', 'に', 'ばす', 'で', 'いきます'],
            alternateTokenOrders: [
              ['ばす', 'で', 'えき', 'に', 'いきます'],
            ],
            wordOrderNote: ' ',
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.text('어순 해설'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('한 번 더 도전'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('expanded examples wrap above an actionable compact footer',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var retryCalls = 0;
      const tokens = ['雨が降っても、', 'みんな', 'いっしょに', 'リレーを', 'します。'];
      const renderedTokens = [
        '雨\u2060が\u2060降\u2060っ\u2060て\u2060も\u2060、',
        'み\u2060ん\u2060な',
        'い\u2060っ\u2060し\u2060ょ\u2060に',
        'リ\u2060レ\u2060ー\u2060を',
        'し\u2060ま\u2060す\u2060。',
      ];
      const longToken = '来週の学校の運動会では、雨が降ってもみんないっしょにリレーをします。';
      const titles = ['첫 번째 문항', '두 번째 문항', '세 번째 문항'];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studyRepositoryProvider.overrideWithValue(_FakeStudyRepository()),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: const EdgeInsets.only(bottom: 24),
              ),
              child: child!,
            ),
            home: QuizResultPage(
              result: _buildResult(correctCount: 3, totalQuestions: 3),
              quizType: 'GRAMMAR',
              jlptLevel: 'N4',
              sessionId: 'compact-examples',
              retryLauncher: (_) async => retryCalls++,
              arrangeQuestions: [
                for (var index = 0; index < titles.length; index++)
                  QuizQuestionModel(
                    questionId: 'example-$index',
                    questionText: titles[index],
                    options: const [],
                    correctOptionId: '',
                    tokens: tokens,
                    alternateTokenOrders: [
                      const ['みんな', '雨が降っても', 'いっしょに', 'リレーを', 'します。'],
                      if (index == titles.length - 1) const [longToken],
                    ],
                    wordOrderNote: '운동회를 문장 앞에 두면 먼저 화제로 꺼내요.',
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final retry = find.text('한 번 더 도전');
      final retryStart = tester.getRect(retry);
      for (final title in titles) {
        final cardTitle = find.text(title);
        await tester.scrollUntilVisible(cardTitle, 100);
        await Scrollable.ensureVisible(tester.element(cardTitle),
            alignment: 0.25);
        await tester.pumpAndSettle();
        await tester.tap(cardTitle.hitTestable());
        await tester.pumpAndSettle();
        expect(retry.hitTestable(), findsOneWidget);
        expect(tester.getRect(retry), retryStart);
      }

      expect(find.text('대표 예문'), findsNWidgets(3));
      expect(find.text('이렇게도 말해요'), findsNWidgets(3));
      final japanese = tokens.join();
      final example = _spokenExample(japanese).last;
      final display = tester.widget<Text>(example).data!;
      expect(display, renderedTokens.join());
      final semantics = tester.ensureSemantics();
      try {
        await tester.pump();
        expect(tester.getSemantics(example).label, japanese);
      } finally {
        semantics.dispose();
      }

      final paragraph = _exampleParagraph(tester, example);
      final lines = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: display.length),
      );
      expect(lines.map((box) => box.top).toSet().length, greaterThan(1));
      expect(lines.every((box) => box.right <= paragraph.size.width), isTrue);
      var offset = 0;
      for (final token in renderedTokens) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(
              baseOffset: offset, extentOffset: offset + token.length),
        );
        expect(boxes.map((box) => box.top).toSet(), hasLength(1));
        offset += token.length;
      }

      final emergencyExample = _spokenExample(longToken);
      final emergencyDisplay = tester.widget<Text>(emergencyExample).data!;
      expect(emergencyDisplay, longToken);
      final emergencyParagraph = _exampleParagraph(tester, emergencyExample);
      final emergencyLines = emergencyParagraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: emergencyDisplay.length),
      );
      expect(
          emergencyLines.map((box) => box.top).toSet().length, greaterThan(1));
      expect(
        emergencyLines
            .every((box) => box.right <= emergencyParagraph.size.width),
        isTrue,
      );

      final cards = [
        for (var index = 0; index < titles.length; index++)
          tester.getRect(
            find.byKey(ValueKey<String>('word-order-note:example-$index')),
          ),
      ];
      expect(cards[1].top - cards[0].bottom, closeTo(8, 0.1));
      expect(cards[2].top - cards[1].bottom, closeTo(8, 0.1));
      expect(tester.getRect(find.byType(ListView)).bottom,
          lessThan(retryStart.top));
      expect(retryStart.bottom, lessThan(568 - 24));
      expect(tester.takeException(), isNull);

      await tester.tap(retry);
      expect(retryCalls, 1);
    });

    testWidgets(
        'unexpected empty list offers retry without claiming all correct',
        (tester) async {
      final repository = _FakeStudyRepository()..answers = const [];
      await _pumpResult(tester, repository);
      expect(find.text('표시할 오답이 없어요'), findsOneWidget);
      expect(find.text('이번 퀴즈에는 오답이 없어요'), findsNothing);
      expect(find.text('다시 불러오기'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('review recommendation launches the review flow',
        (tester) async {
      final repository = _FakeStudyRepository();
      await _prepareViewport(tester);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studyRepositoryProvider.overrideWith((ref) => repository),
          ],
          child: MaterialApp(
            home: QuizResultPage(
              result: _buildResult(correctCount: 6, totalQuestions: 10),
              quizType: 'VOCABULARY',
              jlptLevel: 'N4',
              sessionId: 'session-1',
              reviewLauncher: (context) {
                return Navigator.of(context).pushReplacement<void, void>(
                  PageRouteBuilder<void>(
                    pageBuilder: (_, __, ___) => const Scaffold(
                      body: Center(
                        child: Text('review-route'),
                      ),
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
      await tester.pump();

      expect(repository.fetchWrongAnswersCalls, 1);
      expect(find.text('오답 복습하기'), findsOneWidget);

      await tester.ensureVisible(find.text('오답 복습하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('오답 복습하기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('review-route'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });

    testWidgets('retry button launches the retry flow', (tester) async {
      final repository = _FakeStudyRepository();
      await _prepareViewport(tester);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studyRepositoryProvider.overrideWith((ref) => repository),
          ],
          child: MaterialApp(
            home: QuizResultPage(
              result: _buildResult(correctCount: 10, totalQuestions: 10),
              quizType: 'GRAMMAR',
              jlptLevel: 'N3',
              sessionId: 'session-2',
              retryLauncher: (context) {
                return Navigator.of(context).pushReplacement<void, void>(
                  PageRouteBuilder<void>(
                    pageBuilder: (_, __, ___) => const Scaffold(
                      body: Center(
                        child: Text('retry-route'),
                      ),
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
      await tester.pump();

      expect(find.text('한 번 더 도전'), findsOneWidget);

      await tester.ensureVisible(find.text('한 번 더 도전'));
      await tester.tap(find.text('한 번 더 도전'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('retry-route'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });
  });
}

Finder _spokenExample(String sentence) => find.byWidgetPredicate(
      (widget) => widget is Text && widget.semanticsLabel == sentence,
    );

RenderParagraph _exampleParagraph(WidgetTester tester, Finder example) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: example, matching: find.byType(RichText)),
    );

Future<void> _pumpResult(WidgetTester tester, _FakeStudyRepository repository,
    {int correctCount = 6,
    QuizResultLaunch? reviewLauncher,
    List<QuizQuestionModel> arrangeQuestions = const []}) async {
  await _prepareViewport(tester);
  final container = ProviderContainer(overrides: [
    studyRepositoryProvider.overrideWithValue(repository),
  ]);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    container.dispose();
  });
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
        home: QuizResultPage(
      result: _buildResult(correctCount: correctCount, totalQuestions: 10),
      quizType: arrangeQuestions.isEmpty ? 'VOCABULARY' : 'SENTENCE_ARRANGE',
      jlptLevel: 'N5',
      sessionId: 'session-1',
      reviewLauncher: reviewLauncher,
      arrangeQuestions: arrangeQuestions,
    )),
  ));
  await tester.pump();
  await tester.pump();
}

class _FakeStudyRepository extends Fake implements StudyRepository {
  int fetchWrongAnswersCalls = 0;
  int failedLoads = 0;
  Object? loadError;
  Completer<List<WrongAnswerModel>>? gate;
  final sessionIds = <String>[];
  List<WrongAnswerModel> answers = const [
    WrongAnswerModel(questionId: 'q1', word: '学校', meaningKo: '학교'),
  ];

  @override
  Future<List<WrongAnswerModel>> fetchWrongAnswersBySession(
    String sessionId,
  ) async {
    fetchWrongAnswersCalls++;
    sessionIds.add(sessionId);
    if (loadError != null) throw loadError!;
    if (failedLoads > 0) {
      failedLoads--;
      throw const ApiException(message: 'private details', statusCode: 401);
    }
    return gate == null ? answers : gate!.future;
  }
}

QuizResultModel _buildResult({
  required int correctCount,
  required int totalQuestions,
}) {
  final accuracy =
      totalQuestions == 0 ? 0 : ((correctCount / totalQuestions) * 100).round();
  return QuizResultModel(
    correctCount: correctCount,
    totalQuestions: totalQuestions,
    xpEarned: 12,
    accuracy: accuracy,
    currentXp: 42,
    xpForNext: 100,
    level: 3,
    events: const [],
  );
}

Future<void> _prepareViewport(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}
