import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/features/home/data/models/dashboard_model.dart';
import 'package:harukoto_mobile/features/home/providers/home_provider.dart';
import 'package:harukoto_mobile/features/study/data/models/lesson_models.dart';
import 'package:harukoto_mobile/features/study/data/models/review_summary_model.dart';
import 'package:harukoto_mobile/features/study/presentation/study_page.dart';
import 'package:harukoto_mobile/features/study/presentation/quiz_page.dart';
import 'package:harukoto_mobile/features/study/providers/lesson_pilot_telemetry_provider.dart';
import 'package:harukoto_mobile/features/study/providers/study_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:harukoto_mobile/features/study/providers/study_map_config.dart';
import 'package:harukoto_mobile/features/study/presentation/widgets/legacy_lesson_chapter_list.dart';

void main() {
  group('StudyPage', () {
    testWidgets('screen readers can open the level picker', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await _pumpStudyPage(tester, chapters: [], jlptLevel: 'N4');

        final node = tester.getSemantics(
          find.bySemanticsLabel('학습 급수 N4, 변경'),
        );
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        node.owner!.performAction(node.id, SemanticsAction.tap);
        await tester.pumpAndSettle();

        expect(find.text('JLPT 레벨 선택'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('rollback keeps the original list and recommendation',
        (tester) async {
      await _pumpStudyPage(
        tester,
        mapEnabled: false,
        chapters: [
          _chapter(chapterNo: 5, lessons: const [
            LessonSummaryModel(
                id: 'later-lesson',
                lessonNo: 5,
                chapterLessonNo: 1,
                title: 'Later lesson',
                topic: 'Topic',
                estimatedMinutes: 5,
                status: 'IN_PROGRESS',
                scoreCorrect: 0,
                scoreTotal: 0),
          ])
        ],
      );
      expect(find.byType(LegacyLessonChapterList), findsOneWidget);
      expect(find.byType(ChapterCard), findsOneWidget);
      expect(find.byType(LessonTile), findsOneWidget);
      expect(find.text('이어하기 · Ch.5 · 1/1'), findsOneWidget);
      expect(find.text('N5 학습 노선'), findsNothing);
    });

    testWidgets('shows recommended lesson copy for the first incomplete lesson',
        (tester) async {
      final events = <LessonPilotEvent>[];

      await _pumpStudyPage(
        tester,
        telemetryEvents: events,
        chapters: [
          _chapter(
            chapterNo: 1,
            lessons: const [
              LessonSummaryModel(
                id: 'lesson-1',
                lessonNo: 1,
                chapterLessonNo: 1,
                title: 'Lesson 1',
                topic: 'Intro',
                estimatedMinutes: 10,
                status: 'COMPLETED',
                scoreCorrect: 5,
                scoreTotal: 5,
              ),
              LessonSummaryModel(
                id: 'lesson-2',
                lessonNo: 2,
                chapterLessonNo: 2,
                title: 'Lesson 2',
                topic: 'Next',
                estimatedMinutes: 12,
                status: 'NOT_STARTED',
                scoreCorrect: 0,
                scoreTotal: 0,
              ),
            ],
          ),
        ],
      );

      expect(find.text('추천 레슨'), findsOneWidget);
      expect(find.text('1번 역 · 2번째 레슨'), findsOneWidget);
      expect(find.text('전체 보기'), findsNothing);
      expect(find.text('추천'), findsOneWidget);
      expect(find.text('학습 시작'), findsOneWidget);
      final lessonTitle = tester.widget<Text>(find.text('Lesson 2')).style!;
      expect(lessonTitle.fontSize, 18);
      expect(lessonTitle.fontWeight, FontWeight.w600);
      expect(lessonTitle.letterSpacing, -0.45);
      final location = tester.widget<Text>(find.text('1번 역 · 2번째 레슨')).style!;
      expect(location.fontSize, 13);
      expect(location.fontWeight, FontWeight.w400);
      expect(location.letterSpacing, -0.325);
      final station = find.byKey(const ValueKey('station-toggle-chapter-1'));
      final inlineLesson =
          find.byKey(const ValueKey('station-lesson-lesson-2'));
      expect(inlineLesson, findsNothing);
      await tester.ensureVisible(station);
      await tester.tap(station);
      await tester.pumpAndSettle();
      expect(inlineLesson, findsOneWidget);

      final viewedEvent = events.singleWhere(
        (event) => event.name == LessonPilotEventNames.lessonListViewed,
      );
      expect(viewedEvent.properties['source'], 'study_home');
      expect(viewedEvent.properties['jlptLevel'], 'N5');
      expect(viewedEvent.properties['chapterCount'], 1);
      expect(viewedEvent.properties['lessonCount'], 2);
      expect(viewedEvent.properties['recommendedLessonId'], 'lesson-2');
    });

    testWidgets('shows resume copy for an in-progress lesson', (tester) async {
      await _pumpStudyPage(
        tester,
        chapters: [
          _chapter(
            chapterNo: 1,
            lessons: const [
              LessonSummaryModel(
                id: 'lesson-1',
                lessonNo: 1,
                chapterLessonNo: 1,
                title: 'Lesson 1',
                topic: 'Intro',
                estimatedMinutes: 10,
                status: 'IN_PROGRESS',
                scoreCorrect: 2,
                scoreTotal: 5,
              ),
              LessonSummaryModel(
                id: 'lesson-2',
                lessonNo: 2,
                chapterLessonNo: 2,
                title: 'Lesson 2',
                topic: 'Next',
                estimatedMinutes: 12,
                status: 'NOT_STARTED',
                scoreCorrect: 0,
                scoreTotal: 0,
              ),
            ],
          ),
        ],
      );

      expect(find.text('이어하기'), findsOneWidget);
      expect(find.text('이어할 레슨'), findsOneWidget);
      expect(find.text('1번 역 · 1번째 레슨'), findsOneWidget);
      expect(find.text('전체 보기'), findsNothing);
      expect(find.text('추천'), findsOneWidget);
      expect(find.text('Lesson 1'), findsWidgets);
      expect(find.text('추천 레슨'), findsNothing);
      final station = find.byKey(const ValueKey('station-toggle-chapter-1'));
      await tester.ensureVisible(station);
      await tester.tap(station);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('station-lesson-lesson-1')),
          findsOneWidget);
    });

    for (final (words, grammar, quizType, count) in [
      (2, 5, 'GRAMMAR', 5),
      (12, 2, 'VOCABULARY', 10),
      (2, 2, 'VOCABULARY', 2),
    ]) {
      testWidgets(
          'review category opens $quizType once for $words/$grammar due',
          (tester) async {
        final events = <LessonPilotEvent>[];
        final observer = _ReviewRouteObserver();
        await _pumpStudyPage(
          tester,
          telemetryEvents: events,
          navigatorObserver: observer,
          reviewSummary: ReviewSummaryModel(
            wordDue: words,
            grammarDue: grammar,
            totalDue: words + grammar,
            wordNew: 0,
            grammarNew: 0,
          ),
          chapters: const [],
        );
        observer.routes.clear();
        expect(find.text('오늘 복습할 표현'), findsOneWidget);
        expect(find.text('단어 $words개 · 문법 $grammar개'), findsOneWidget);
        final button = find.byKey(ValueKey('review-category-$quizType'));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        await tester.tapAt(tester.getCenter(find.text('오늘 복습할 표현')));
        expect(observer.routes, isEmpty);
        expect(
            events
                .where((e) => e.name == LessonPilotEventNames.reviewCtaClicked),
            isEmpty);
        await tester.tap(button);
        final event = events.singleWhere(
            (e) => e.name == LessonPilotEventNames.reviewCtaClicked);
        expect(event.properties['jlptLevel'], 'N5');
        expect(event.properties['totalDue'], words + grammar);
        expect(event.properties['wordDue'], words);
        expect(event.properties['grammarDue'], grammar);
        expect(event.properties['quizType'], quizType);
        final destination =
            observer.singleQuiz(tester.element(find.byType(StudyPage)));
        expect(destination.quizType, quizType);
        expect(destination.jlptLevel, 'N5');
        expect(destination.mode, 'review');
        expect(destination.count, count);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('one due category uses the single Figma review action',
        (tester) async {
      final observer = _ReviewRouteObserver();
      await _pumpStudyPage(tester,
          navigatorObserver: observer,
          chapters: const [],
          reviewSummary: const ReviewSummaryModel(
            wordDue: 0,
            grammarDue: 14,
            totalDue: 14,
            wordNew: 0,
            grammarNew: 0,
          ));
      observer.routes.clear();
      expect(find.text('단어 0개 · 문법 14개'), findsOneWidget);
      expect(find.byKey(const ValueKey('review-category-VOCABULARY')),
          findsNothing);
      await tester.tap(find.text('복습 시작'));
      final review =
          observer.singleQuiz(tester.element(find.byType(StudyPage)));
      expect(review.quizType, 'GRAMMAR');
      expect(review.count, 10);
      expect(review.mode, 'review');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    for (final (selectedLevel, quizLevel) in [
      ('ABSOLUTE_ZERO', 'N5'),
      ('N4', 'N4'),
    ]) {
      for (final (quizType, count) in [('VOCABULARY', 2), ('GRAMMAR', 5)]) {
        testWidgets('$selectedLevel $quizType routes to $quizLevel review',
            (tester) async {
          final events = <LessonPilotEvent>[];
          final observer = _ReviewRouteObserver();
          await _pumpStudyPage(tester,
              jlptLevel: selectedLevel,
              telemetryEvents: events,
              navigatorObserver: observer,
              chapters: const [],
              reviewSummary: const ReviewSummaryModel(
                  wordDue: 2,
                  grammarDue: 5,
                  totalDue: 7,
                  wordNew: 0,
                  grammarNew: 0));
          observer.routes.clear();
          await tester.tap(find.byKey(ValueKey('review-category-$quizType')));
          final quiz =
              observer.singleQuiz(tester.element(find.byType(StudyPage)));
          expect(quiz.quizType, quizType);
          expect(quiz.jlptLevel, quizLevel);
          expect(quiz.count, count);
          expect(quiz.mode, 'review');
          final event = events.singleWhere(
              (event) => event.name == LessonPilotEventNames.reviewCtaClicked);
          expect(event.properties['jlptLevel'], selectedLevel);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }

    testWidgets(
        'rollback keeps category scope explicit and summary non-clickable',
        (tester) async {
      final events = <LessonPilotEvent>[];
      final observer = _ReviewRouteObserver();
      await _pumpStudyPage(
        tester,
        mapEnabled: false,
        telemetryEvents: events,
        navigatorObserver: observer,
        reviewSummary: const ReviewSummaryModel(
            wordDue: 2, grammarDue: 5, totalDue: 7, wordNew: 0, grammarNew: 0),
        chapters: const [],
      );
      observer.routes.clear();
      expect(find.text('오늘의 복습'), findsOneWidget);
      expect(find.text('복습할 표현 7개'), findsOneWidget);
      expect(find.text('단어 최대 2개 복습'), findsOneWidget);
      expect(find.text('문법 최대 5개 복습'), findsOneWidget);
      await tester.tap(find.text('복습할 표현 7개'));
      expect(observer.routes, isEmpty);
      await tester.tap(find.text('문법 최대 5개 복습'));
      expect(
          events.where((e) => e.name == LessonPilotEventNames.reviewCtaClicked),
          hasLength(1));
      expect(
          observer.singleQuiz(tester.element(find.byType(StudyPage))).quizType,
          'GRAMMAR');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('shows level readiness copy when selected level has no lessons',
        (tester) async {
      final events = <LessonPilotEvent>[];

      await _pumpStudyPage(
        tester,
        jlptLevel: 'N4',
        telemetryEvents: events,
        chapters: const [],
      );

      expect(find.text('학습 노선'), findsOneWidget);
      expect(find.text('N4 레슨 준비 중'), findsOneWidget);
      expect(find.text('N5 레슨 보기'), findsOneWidget);
      expect(find.text('첫 레슨을 시작해보세요'), findsNothing);
      expect(find.text('추천 레슨'), findsNothing);

      final viewedEvent = events.singleWhere(
        (event) => event.name == LessonPilotEventNames.lessonListViewed,
      );
      expect(viewedEvent.properties['source'], 'study_home');
      expect(viewedEvent.properties['jlptLevel'], 'N4');
      expect(viewedEvent.properties['chapterCount'], 0);
      expect(viewedEvent.properties['lessonCount'], 0);
      expect(viewedEvent.properties['recommendedLessonId'], isNull);
    });
  });
}

Future<void> _pumpStudyPage(
  WidgetTester tester, {
  required List<ChapterModel> chapters,
  String jlptLevel = 'N5',
  bool? mapEnabled,
  NavigatorObserver? navigatorObserver,
  List<LessonPilotEvent>? telemetryEvents,
  ReviewSummaryModel reviewSummary = const ReviewSummaryModel(
    wordDue: 0,
    grammarDue: 0,
    totalDue: 0,
    wordNew: 0,
    grammarNew: 0,
  ),
}) async {
  await tester.binding.setSurfaceSize(const Size(375, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({'user_jlpt_level': jlptLevel});
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (mapEnabled != null)
          studyMapEnabledProvider.overrideWithValue(mapEnabled),
        currentAccountIdProvider.overrideWithValue('test-account'),
        currentAccountReaderProvider.overrideWithValue(() => 'test-account'),
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        dashboardProvider.overrideWith(
          (ref) => Future.value(_dashboard()),
        ),
        reviewSummaryProvider(jlptLevel).overrideWith(
          (ref) => Future.value(reviewSummary),
        ),
        chaptersProvider(jlptLevel).overrideWith(
          (ref) => Future.value(ChapterListModel(chapters: chapters)),
        ),
        if (telemetryEvents != null)
          lessonPilotTelemetrySinkProvider.overrideWith(
            (ref) => telemetryEvents.add,
          ),
      ],
      child: MaterialApp(
        navigatorObservers: [if (navigatorObserver != null) navigatorObserver],
        home: const StudyPage(),
      ),
    ),
  );

  await tester.pump();
  await tester.pump();
}

DashboardModel _dashboard() {
  return const DashboardModel(
    showKana: false,
    today: TodayStats(
      wordsStudied: 0,
      quizzesCompleted: 0,
      correctAnswers: 0,
      totalAnswers: 0,
      xpEarned: 0,
      goalProgress: 0,
      hasStudied: false,
    ),
    streak: StreakData(
      current: 0,
      longest: 0,
      studiedToday: false,
      needsActionToday: false,
    ),
    weeklyStats: [],
  );
}

ChapterModel _chapter({
  required int chapterNo,
  required List<LessonSummaryModel> lessons,
}) {
  return ChapterModel(
    id: 'chapter-$chapterNo',
    jlptLevel: 'N5',
    partNo: 1,
    chapterNo: chapterNo,
    title: 'Chapter $chapterNo',
    lessons: lessons,
    completedLessons:
        lessons.where((lesson) => lesson.status == 'COMPLETED').length,
    totalLessons: lessons.length,
  );
}

class _ReviewRouteObserver extends NavigatorObserver {
  final routes = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.add(route);
    super.didPush(route, previousRoute);
  }

  QuizPage singleQuiz(BuildContext context) {
    expect(routes, hasLength(1));
    final route = routes.single as PageRouteBuilder<void>;
    return route.pageBuilder(
      context,
      const AlwaysStoppedAnimation(1),
      const AlwaysStoppedAnimation(0),
    ) as QuizPage;
  }
}
