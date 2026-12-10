import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/constants/colors.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/core/providers/device_settings_provider.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/core/providers/study_clock_provider.dart';
import 'package:harukoto_mobile/core/settings/device_settings.dart';
import 'package:harukoto_mobile/core/theme/haru_typography.dart';
import 'package:harukoto_mobile/features/home/data/models/dashboard_model.dart';
import 'package:harukoto_mobile/features/home/providers/home_provider.dart';
import 'package:harukoto_mobile/features/practice/presentation/practice_page.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_question_model.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_result_model.dart';
import 'package:harukoto_mobile/features/study/data/models/quiz_session_model.dart';
import 'package:harukoto_mobile/features/study/data/models/review_summary_model.dart';
import 'package:harukoto_mobile/features/study/data/models/saved_quiz_model.dart';
import 'package:harukoto_mobile/features/study/domain/study_repository.dart';
import 'package:harukoto_mobile/features/study/presentation/quiz_page.dart';
import 'package:harukoto_mobile/features/study/presentation/quiz_result_page.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/free_quiz_sheet.dart';
import 'package:harukoto_mobile/features/study/providers/quiz_session_service.dart';
import 'package:harukoto_mobile/features/study/providers/saved_quiz_provider.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';
import 'package:harukoto_mobile/shared/widgets/app_skeleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _start = ValueKey('practice-start-quiz');

void main() {
  group('PracticePage', () {
    testWidgets('frames the tab around quiz actions and records',
        (tester) async {
      await _pumpPracticePage(tester);

      expect(find.text('단어 퀴즈 풀기'), findsOneWidget);
      expect(find.text('10문제'), findsOneWidget);
      expect(find.text('퀴즈 풀기'), findsOneWidget);
      expect(find.textContaining('기본 모드'), findsNothing);
      expect(find.text('퀴즈 기록'), findsOneWidget);
      expect(find.text('0개'), findsNWidgets(3));
      expect(find.text('오늘의 단어 학습'), findsNothing);
      expect(find.text('학습 관리'), findsNothing);

      final titleStyle = tester.widget<Text>(find.text('단어 퀴즈 풀기')).style!;
      expect(titleStyle.fontFamily, 'Pretendard');
      expect(titleStyle.fontSize, 18);
      expect(titleStyle.fontWeight, FontWeight.w600);
      expect(titleStyle.letterSpacing, closeTo(-0.45, 0.001));

      final cta = find.byKey(_start);
      final ctaStyle = tester.widget<FilledButton>(cta).style!;
      expect(tester.getSize(cta).height, 48);
      expect(ctaStyle.minimumSize?.resolve({})?.height, 42);
      expect(ctaStyle.backgroundColor?.resolve({}), AppColors.brandPink);
      expect(ctaStyle.textStyle?.resolve({}), HaruTypography.krCompactButton);

      for (final (type, label) in [
        ('VOCABULARY', '단어'),
        ('GRAMMAR', '문법'),
        ('KANJI', '한자'),
        ('LISTENING', '리스닝'),
        ('SENTENCE_ARRANGE', '문장배열'),
      ]) {
        final tab = find.byKey(ValueKey('practice-category-$type'));
        final text = find.descendant(of: tab, matching: find.text(label));
        final tabStyle = tester.widget<TextButton>(tab).style!;
        expect(tester.getSize(tab).height, 48);
        expect(
          tabStyle.backgroundColor?.resolve({}),
          type == 'VOCABULARY'
              ? AppColors.redesignStrong
              : AppColors.redesignControl,
        );
        expect(
          tester.getCenter(text).dy,
          closeTo(tester.getCenter(tab).dy - 1, 0.001),
        );
        if (type == 'SENTENCE_ARRANGE') expect(tester.getSize(tab).width, 84);
      }
    });

    for (final category in ['VOCABULARY', 'GRAMMAR']) {
      testWidgets('$category enters its own free quiz with four-choice default',
          (tester) async {
        await _pumpPracticePage(tester);
        await tester.tap(
          find.byKey(ValueKey('practice-category-$category')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(_start));
        await tester.pumpAndSettle();

        final sheet = tester.widget<FreeQuizSheet>(find.byType(FreeQuizSheet));
        expect(sheet.initialSelection.type, category);
        expect(sheet.initialSelection.mode, 'normal');
        final sheetLabels = find.descendant(
          of: find.byType(FreeQuizSheet),
          matching: find.text('4지선다'),
        );
        expect(sheetLabels, findsOneWidget);
        expect(find.byType(QuizPage), findsNothing);
      });
    }

    for (final mode in VocabularyQuizGradingMode.values) {
      testWidgets('new vocabulary quiz uses ${mode.name} grading',
          (tester) async {
        final repository = _QuizStartSpy(questions: _vocabularyQuestions);
        await _pumpPracticePage(tester, repository: repository);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(PracticePage)),
        );
        if (mode == VocabularyQuizGradingMode.immediate) {
          await container
              .read(deviceSettingsProvider.notifier)
              .setVocabularyQuizGradingMode(mode);
        }

        await tester.tap(find.byKey(_start));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, '퀴즈 시작'));
        await tester.pumpAndSettle();

        final answer = find.text('먹다');
        final confirm = find.widgetWithText(FilledButton, '정답 확인');
        await tester.tap(answer);
        await tester.pumpAndSettle();
        if (mode == VocabularyQuizGradingMode.confirm) {
          expect(repository.answers, isEmpty);
          expect(find.text('정답이에요!'), findsNothing);
          await tester.tap(confirm);
          await tester.pumpAndSettle();
        } else {
          expect(confirm, findsNothing);
        }
        expect(repository.answers, [('q1', 'o1')]);
        expect(find.text('정답이에요!'), findsOneWidget);
        expect(find.text('見る'), findsNothing);

        await tester.tap(answer);
        await tester.pumpAndSettle();
        expect(repository.answers, [('q1', 'o1')]);
        await tester.tap(find.widgetWithText(FilledButton, '다음 문제'));
        await tester.pumpAndSettle();
        expect(find.text('見る'), findsOneWidget);
        if (mode == VocabularyQuizGradingMode.immediate) {
          await tester.tap(find.text('보다'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('결과 보기'));
          await tester.pumpAndSettle();
          final retry = find.text('한 번 더 도전');
          await tester.ensureVisible(retry);
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(find.text('食べる'), findsOneWidget);
          expect(find.text('정답 확인'), findsNothing);
          expect(repository.starts, [
            ('VOCABULARY', 'N5', 10, null),
            ('VOCABULARY', 'N5', 10, null),
          ]);
        }
        Navigator.of(tester.element(find.byType(QuizPage))).pop();
        await tester.pumpAndSettle();
      });
    }

    for (final savedMode in ['normal', 'smart']) {
      testWidgets('saved $savedMode vocabulary resumes with the right grading',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(375, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final repository = _QuizStartSpy(
          questions: _vocabularyQuestions,
          resumeMode: savedMode,
        );
        await _pumpPracticePage(
          tester,
          repository: repository,
          incomplete: IncompleteSessionModel(
            id: 'test-session',
            quizType: 'VOCABULARY',
            jlptLevel: 'N5',
            totalQuestions: 2,
            answeredCount: 1,
            correctCount: 1,
            startedAt: '2026-05-11T00:00:00Z',
            mode: savedMode,
          ),
        );
        await ProviderScope.containerOf(
                tester.element(find.byType(PracticePage)))
            .read(deviceSettingsProvider.notifier)
            .setVocabularyQuizGradingMode(VocabularyQuizGradingMode.immediate);

        final resume = find.descendant(
          of: find.byKey(const ValueKey('saved-quiz-test-session')),
          matching: find.widgetWithText(FilledButton, '퀴즈 풀기'),
        );
        await tester.ensureVisible(resume);
        await tester.tap(resume);
        await tester.pumpAndSettle();
        expect(find.text('見る'), findsOneWidget);
        expect(find.text('食べる'), findsNothing);
        await tester.tap(find.text('보다'));
        await tester.pumpAndSettle();

        if (savedMode == 'smart') {
          expect(find.text('정답 확인'), findsOneWidget);
          expect(repository.answers, isEmpty);
        } else {
          expect(find.text('정답 확인'), findsNothing);
          expect(repository.answers, [('q2', 'o2')]);
        }
        Navigator.of(tester.element(find.byType(QuizPage))).pop();
        await tester.pumpAndSettle();
      });
    }

    testWidgets('starts sentence arrange as a quiz-specific category',
        (tester) async {
      final repository = _QuizStartSpy();
      await _pumpPracticePage(
        tester,
        initialCategory: 'SENTENCE_ARRANGE',
        repository: repository,
      );

      expect(find.text('문장배열 퀴즈 풀기'), findsOneWidget);
      await tester.tap(find.byKey(_start));
      await tester.pumpAndSettle();

      expect(find.byType(FreeQuizSheet), findsNothing);
      expect(find.byType(QuizPage), findsOneWidget);
      expect(repository.starts, [('SENTENCE_ARRANGE', 'N5', 10, 'arrange')]);
      Navigator.of(tester.element(find.byType(QuizPage))).pop();
      await tester.pumpAndSettle();
    });

    testWidgets('keeps saved quizzes accessible across category changes',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _pumpPracticePage(
        tester,
        incomplete: const IncompleteSessionModel(
          id: 'session-1',
          quizType: 'GRAMMAR',
          jlptLevel: 'N5',
          totalQuestions: 10,
          answeredCount: 3,
          correctCount: 2,
          startedAt: '2026-05-11T00:00:00Z',
        ),
      );

      expect(find.text('단어 퀴즈 풀기'), findsOneWidget);
      expect(find.text('진행 중인 퀴즈 이어풀기'), findsOneWidget);
      expect(find.text('3/10문제 저장됨'), findsOneWidget);
      expect(find.text('전체 보기'), findsOneWidget);

      await tester.tap(find.text('문법'));
      await tester.pumpAndSettle();

      expect(find.text('문법 퀴즈 풀기'), findsOneWidget);
      expect(find.text('3/10문제 저장됨'), findsOneWidget);
    });

    for (final hasSavedQuiz in [false, true]) {
      testWidgets(
          'saved lookup leaves the quiz records in place: $hasSavedQuiz',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var saved = Completer<IncompleteSessionModel?>();
        await _pumpPracticePage(tester, loadSaved: () => saved.future);
        expect(find.bySemanticsLabel('저장된 퀴즈 확인 중'), findsOneWidget);
        final history = find.text('퀴즈 기록');
        final link = find.text('학습한 단어');
        final initial = tester.getTopLeft(history);
        final initialLink = tester.getTopLeft(link);
        const session = IncompleteSessionModel(
          id: 'session-1',
          quizType: 'GRAMMAR',
          jlptLevel: 'N5',
          totalQuestions: 10,
          answeredCount: 3,
          correctCount: 2,
          startedAt: '2026-05-11T00:00:00Z',
        );
        saved.complete(hasSavedQuiz ? session : null);
        await tester.pumpAndSettle();

        final card = find.byKey(const ValueKey('saved-quiz-session-1'));
        expect(card, hasSavedQuiz ? findsOneWidget : findsNothing);
        expect(tester.getTopLeft(history), initial);
        expect(tester.getTopLeft(link), initialLink);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(PracticePage)),
        );
        saved = Completer<IncompleteSessionModel?>();
        container.invalidate(savedQuizListProvider);
        await tester.pump();
        await tester.pump();
        expect(card, hasSavedQuiz ? findsOneWidget : findsNothing);
        expect(find.bySemanticsLabel('저장된 퀴즈 확인 중'), findsNothing);
        expect(tester.getTopLeft(history), initial);
        expect(tester.getTopLeft(link), initialLink);
        saved.complete(hasSavedQuiz ? session : null);
        await tester.pumpAndSettle();
      });
    }

    testWidgets('refresh retains metrics for the same account and Korean day',
        (tester) async {
      var signedIn = 'first';
      var now = DateTime.utc(2026, 11, 30, 14);
      Future<DashboardModel> response =
          Future.value(_dashboard(total: 10, correct: 8));
      await _pumpPracticePage(
        tester,
        loadDashboard: () => response,
        studyClock: () => now,
        signedIn: () => signedIn,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PracticePage)),
      );
      expect(find.text('10개'), findsOneWidget);

      final refresh = Completer<DashboardModel>();
      response = refresh.future;
      container.invalidate(dashboardProvider);
      await tester.pump();
      await tester.pump();
      expect(find.text('10개'), findsOneWidget);
      expect(find.bySemanticsLabel('오늘의 기록 불러오는 중'), findsNothing);
      refresh.complete(_dashboard(total: 12, correct: 9));
      await tester.pumpAndSettle();
      expect(find.text('12개'), findsOneWidget);

      final newDate = Completer<DashboardModel>();
      response = newDate.future;
      now = DateTime.utc(2026, 11, 30, 15);
      container.read(studyDateProvider.notifier).refresh();
      await tester.pump();
      await tester.pump();
      expect(find.text('12개'), findsNothing);
      expect(find.bySemanticsLabel('오늘의 기록 불러오는 중'), findsOneWidget);
      newDate.complete(_dashboard(total: 6, correct: 4));
      await tester.pumpAndSettle();
      expect(find.text('6개'), findsOneWidget);

      final newAccount = Completer<DashboardModel>();
      response = newAccount.future;
      signedIn = 'second';
      container.invalidate(currentAccountIdProvider);
      await tester.pump();
      await tester.pump();
      expect(find.text('6개'), findsNothing);
      expect(find.bySemanticsLabel('오늘의 기록 불러오는 중'), findsOneWidget);
      newAccount.complete(_dashboard(total: 20, correct: 19));
      await tester.pumpAndSettle();
      expect(find.text('20개'), findsOneWidget);
    });

    testWidgets('today counts all completed quizzes across category changes',
        (tester) async {
      await _pumpPracticePage(tester,
          loadDashboard: () async => _dashboard(total: 10, correct: 8));

      expect(find.bySemanticsLabel('푼 문제 10개'), findsOneWidget);
      expect(find.bySemanticsLabel('정답 8개'), findsOneWidget);
      expect(find.bySemanticsLabel('오답 2개'), findsOneWidget);

      final metric = tester.widget<Text>(find.text('10개'));
      final unitStyle = (metric.textSpan! as TextSpan).children!.single.style!;
      expect(metric.style!.fontSize, 18);
      expect(metric.style!.fontWeight, FontWeight.w600);
      expect(unitStyle.fontSize, 13);
      expect(unitStyle.fontWeight, FontWeight.w400);
      expect(unitStyle.letterSpacing, closeTo(-0.325, 0.001));

      await tester.tap(find.byKey(const ValueKey('practice-category-GRAMMAR')));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('푼 문제 10개'), findsOneWidget);
      expect(find.bySemanticsLabel('오답 2개'), findsOneWidget);
    });

    for (final (width, scale) in [(375.0, 1.0), (320.0, 2.0)]) {
      testWidgets('temporary metrics failure keeps history at $width/$scale',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var fetched = Future.value(_dashboard(total: 10, correct: 8));
        var reads = 0;
        await _pumpPracticePage(tester, textScale: scale, loadDashboard: () {
          reads++;
          return fetched;
        });
        final container = ProviderScope.containerOf(
          tester.element(find.byType(PracticePage)),
        );
        final history = find.text('퀴즈 기록');
        final initial = tester.getTopLeft(history);
        final failure = Completer<DashboardModel>();
        fetched = failure.future;
        container.invalidate(dashboardProvider);
        await tester.pump();
        expect(tester.getTopLeft(history), initial);

        failure.completeError(
            const ApiException(message: 'Unavailable', statusCode: 503));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('푼 문제 10개'), findsOneWidget);
        expect(find.bySemanticsLabel('정답 8개'), findsOneWidget);
        expect(find.bySemanticsLabel('오답 2개'), findsOneWidget);
        expect(find.text('오늘의 기록을 확인하지 못했어요'), findsNothing);
        expect(tester.getTopLeft(history), initial);

        final retry = Completer<DashboardModel>();
        fetched = retry.future;
        final retryButton = find.byKey(const ValueKey('practice-today-retry'));
        final retryAction = tester.widget<TextButton>(retryButton).onPressed!;
        retryAction();
        retryAction();
        await tester.pump();
        expect(reads, 3);
        expect(find.bySemanticsLabel('푼 문제 10개'), findsOneWidget);
        expect(tester.getTopLeft(history), initial);
        retry.complete(_dashboard(total: 12, correct: 10));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('푼 문제 12개'), findsOneWidget);
        expect(retryButton, findsNothing);
        expect(tester.getTopLeft(history), initial);
      });
    }

    testWidgets('hard error drops previous metrics even on a later timeout',
        (tester) async {
      var fetched = Future.value(_dashboard(total: 14, correct: 8));
      await _pumpPracticePage(tester, loadDashboard: () => fetched);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PracticePage)),
      );
      expect(find.bySemanticsLabel('푼 문제 14개'), findsOneWidget);

      final forbidden = Completer<DashboardModel>();
      fetched = forbidden.future;
      container.invalidate(dashboardProvider);
      await tester.pump();
      forbidden.completeError(
          const ApiException(message: 'Forbidden', statusCode: 403));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('푼 문제 14개'), findsNothing);
      expect(find.text('오늘의 기록을 확인하지 못했어요'), findsOneWidget);

      final retry = Completer<DashboardModel>();
      fetched = retry.future;
      await tester.tap(find.byKey(const ValueKey('practice-today-retry')));
      await tester.pump();
      retry.completeError(
          const ApiException(message: 'Unavailable', statusCode: 503));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('푼 문제 14개'), findsNothing);
      expect(find.text('오늘의 기록을 확인하지 못했어요'), findsOneWidget);
    });

    testWidgets('a completed quiz refreshes today records in place',
        (tester) async {
      var completed = false;
      await _pumpPracticePage(
        tester,
        loadDashboard: () async =>
            completed ? _dashboard(total: 10, correct: 7) : _dashboard(),
        repository: _QuizStartSpy(onComplete: () => completed = true),
      );
      expect(find.bySemanticsLabel('푼 문제 0개'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(PracticePage)),
      );
      await container.read(quizSessionServiceProvider).completeQuiz('q1');
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('푼 문제 10개'), findsOneWidget);
      expect(find.bySemanticsLabel('정답 7개'), findsOneWidget);
      expect(find.bySemanticsLabel('오답 3개'), findsOneWidget);
    });

    testWidgets(
        'saved quiz reads refresh at completion and stay fresh on close',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var dashboardReads = 0;
      var completed = false;
      final repository = _QuizStartSpy(
        questions: _vocabularyQuestions,
        resumeMode: 'normal',
        onComplete: () => completed = true,
      );
      await _pumpPracticePage(
        tester,
        repository: repository,
        loadDashboard: () async {
          dashboardReads++;
          return completed ? _dashboard(total: 2, correct: 2) : _dashboard();
        },
        incomplete: const IncompleteSessionModel(
          id: 'test-session',
          quizType: 'VOCABULARY',
          jlptLevel: 'N5',
          totalQuestions: 2,
          answeredCount: 1,
          correctCount: 1,
          startedAt: '2026-05-11T00:00:00Z',
          mode: 'normal',
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PracticePage)),
      );
      final dashboard = container.listen(dashboardProvider, (_, __) {});
      final review = container.listen(reviewSummaryProvider('N5'), (_, __) {});
      await container
          .read(deviceSettingsProvider.notifier)
          .setVocabularyQuizGradingMode(VocabularyQuizGradingMode.immediate);
      await tester.pumpAndSettle();
      expect(repository.reviewReads, 1);
      final resume = find.descendant(
        of: find.byKey(const ValueKey('saved-quiz-test-session')),
        matching: find.widgetWithText(FilledButton, '퀴즈 풀기'),
      );
      await tester.ensureVisible(resume);
      await tester.tap(resume);
      await tester.pumpAndSettle();
      await tester.tap(find.text('보다'));
      await tester.pumpAndSettle();
      expect(repository.answers, [('q2', 'o2')]);

      final beforeCompletion = dashboardReads;
      await tester.tap(find.text('결과 보기'));
      await tester.pumpAndSettle();
      final result = find.byType(QuizResultPage);
      expect(result, findsOneWidget);
      expect(dashboardReads, beforeCompletion + 1);
      expect(repository.savedReads, 1);
      expect(repository.reviewReads, 2);

      Navigator.of(tester.element(result)).pop();
      await tester.pumpAndSettle();
      expect(result, findsNothing);
      expect(find.bySemanticsLabel('푼 문제 2개'), findsOneWidget);
      expect(dashboardReads, beforeCompletion + 1);
      expect(repository.savedReads, 1);
      expect(repository.reviewReads, 2);
      dashboard.close();
      review.close();
    });

    testWidgets('today records distinguish loading, error and retry',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final first = Completer<DashboardModel>();
      var reads = 0;
      await _pumpPracticePage(tester, loadDashboard: () async {
        reads++;
        return reads == 1 ? first.future : _dashboard(total: 5, correct: 5);
      });
      expect(find.bySemanticsLabel('오늘의 기록 불러오는 중'), findsOneWidget);
      expect(find.byType(AppSkeletonBlock), findsNWidgets(3));
      expect(find.text('오늘 푼 퀴즈'), findsOneWidget);
      expect(find.text('정답'), findsOneWidget);
      expect(find.text('오답'), findsOneWidget);
      expect(find.text('0개'), findsNothing);

      first.completeError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.text('오늘의 기록을 확인하지 못했어요'), findsOneWidget);
      expect(find.byType(AppSkeletonBlock), findsNothing);
      expect(find.text('0개'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('practice-today-retry')));
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.bySemanticsLabel('푼 문제 5개'), findsOneWidget);
      expect(find.bySemanticsLabel('오답 0개'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('five category controls fit narrow dark mode and larger text',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _pumpPracticePage(
        tester,
        brightness: Brightness.dark,
        textScale: 2,
      );
      final tabStrip = find.byWidgetPredicate((widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.horizontal);
      await tester.drag(tabStrip, const Offset(-250, 0));
      await tester.pumpAndSettle();
      final sentences =
          find.byKey(const ValueKey('practice-category-SENTENCE_ARRANGE'));
      await tester.tap(sentences);
      await tester.pumpAndSettle();
      expect(find.text('문장배열 퀴즈 풀기'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

Future<void> _pumpPracticePage(
  WidgetTester tester, {
  String? initialCategory,
  IncompleteSessionModel? incomplete,
  Future<DashboardModel> Function()? loadDashboard,
  Future<IncompleteSessionModel?> Function()? loadSaved,
  DateTime Function()? studyClock,
  String Function()? signedIn,
  StudyRepository? repository,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      retry: (count, error) => null,
      overrides: [
        currentAccountIdProvider.overrideWith((ref) {
          return signedIn?.call() ?? 'test-account';
        }),
        currentAccountReaderProvider
            .overrideWithValue(signedIn ?? () => 'test-account'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        if (studyClock != null)
          studyClockProvider.overrideWithValue(studyClock),
        dashboardProvider.overrideWith((ref) {
          ref.watch(currentAccountIdProvider);
          ref.watch(studyDateProvider);
          return loadDashboard?.call() ?? Future.value(_dashboard());
        }),
        if (repository != null)
          studyRepositoryProvider.overrideWithValue(repository),
        savedQuizListProvider.overrideWith(
          () => _SavedList(incomplete, loadSaved),
        ),
        quizStatsProvider((level: 'N5', type: 'VOCABULARY')).overrideWith(
          (ref) => Future.value(_stats()),
        ),
        quizStatsProvider((level: 'N5', type: 'GRAMMAR')).overrideWith(
          (ref) => Future.value(_stats()),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: PracticePage(initialCategory: initialCategory),
      ),
    ),
  );

  await tester.pump();
  await tester.pump();
}

class _SavedList extends SavedQuizList {
  _SavedList(this.session, this.loadSaved);
  final IncompleteSessionModel? session;
  final Future<IncompleteSessionModel?> Function()? loadSaved;
  @override
  Future<SavedQuizListState> build() async {
    final account = ref.watch(currentAccountIdProvider);
    final saved = loadSaved == null ? session : await loadSaved!();
    return SavedQuizListState(
      accountId: account,
      sessions: saved == null ? [] : [SavedQuizModel.fromLegacy(saved)],
    );
  }
}

StudyStatsModel _stats() {
  return const StudyStatsModel(
    totalCount: 20,
    studiedCount: 5,
    progress: 25,
  );
}

DashboardModel _dashboard({int total = 0, int correct = 0}) =>
    DashboardModel.fromJson({
      'today': {'totalAnswers': total, 'correctAnswers': correct},
    });

const _vocabularyOptions = [
  QuizOption(id: 'o1', text: '먹다'),
  QuizOption(id: 'o2', text: '보다'),
  QuizOption(id: 'o3', text: '읽다'),
  QuizOption(id: 'o4', text: '걷다'),
];

const _vocabularyQuestions = [
  QuizQuestionModel(
    questionId: 'q1',
    questionText: '食べる',
    options: _vocabularyOptions,
    correctOptionId: 'o1',
  ),
  QuizQuestionModel(
    questionId: 'q2',
    questionText: '見る',
    options: _vocabularyOptions,
    correctOptionId: 'o2',
  ),
];

class _QuizStartSpy extends Fake implements StudyRepository {
  _QuizStartSpy({
    this.onComplete,
    this.questions = const [],
    this.resumeMode,
  });

  final VoidCallback? onComplete;
  final List<QuizQuestionModel> questions;
  final String? resumeMode;
  final starts = <(String, String, int, String?)>[];
  final answers = <(String, String)>[];
  var savedReads = 0;
  var reviewReads = 0;

  @override
  Future<SavedQuizPageModel> fetchIncompleteQuizzes({
    int limit = 20,
    String? cursor,
    String? quizType,
    String? jlptLevel,
  }) async {
    savedReads++;
    return const SavedQuizPageModel(sessions: []);
  }

  @override
  Future<ReviewSummaryModel> fetchReviewSummary(String jlptLevel) async {
    reviewReads++;
    return const ReviewSummaryModel(
      wordDue: 0,
      grammarDue: 0,
      totalDue: 0,
      wordNew: 0,
      grammarNew: 0,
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
  }) async {
    starts.add((quizType, jlptLevel, count, mode));
    return (
      sessionId: 'test-session',
      questions: questions,
      mode: mode,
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
      })> resumeQuiz(String sessionId) async => (
        sessionId: sessionId,
        questions: questions,
        answeredQuestionIds: ['q1'],
        correctCount: 1,
        quizType: 'VOCABULARY',
        mode: resumeMode,
      );

  @override
  Future<void> answerQuestion({
    required String sessionId,
    required String questionId,
    required String selectedOptionId,
    required bool isCorrect,
    required int timeSpentSeconds,
    required String questionType,
  }) async {
    answers.add((questionId, selectedOptionId));
  }

  @override
  Future<QuizResultModel> completeQuiz(String sessionId,
      {String? stageId}) async {
    onComplete?.call();
    return QuizResultModel.fromJson({
      'totalQuestions': questions.length,
      'correctCount': questions.length,
    });
  }

  @override
  Future<List<WrongAnswerModel>> fetchWrongAnswersBySession(
    String sessionId,
  ) async =>
      [];
}
