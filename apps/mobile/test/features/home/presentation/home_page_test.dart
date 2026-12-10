import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:harukoto_mobile/core/network/api_exception.dart';
import 'package:harukoto_mobile/core/providers/shared_preferences_provider.dart';
import 'package:harukoto_mobile/core/providers/study_clock_provider.dart';
import 'package:harukoto_mobile/features/home/data/models/dashboard_model.dart';
import 'package:harukoto_mobile/features/home/data/models/mission_model.dart';
import 'package:harukoto_mobile/features/home/data/models/user_profile_model.dart';
import 'package:harukoto_mobile/features/home/presentation/home_page.dart';
import 'package:harukoto_mobile/features/home/presentation/widgets/home_header.dart';
import 'package:harukoto_mobile/features/home/presentation/widgets/home_skeleton.dart';
import 'package:harukoto_mobile/features/home/presentation/widgets/quick_start_card.dart';
import 'package:harukoto_mobile/features/home/presentation/widgets/streak_daily_card.dart';
import 'package:harukoto_mobile/features/home/presentation/widgets/weekly_chart.dart';
import 'package:harukoto_mobile/features/home/providers/home_provider.dart';
import 'package:harukoto_mobile/features/notifications/data/models/notification_model.dart';
import 'package:harukoto_mobile/features/notifications/providers/notification_provider.dart';
import 'package:harukoto_mobile/shared/widgets/app_segmented_tabs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('HomePage', () {
    testWidgets('logo-free header opens notifications from its Figma bell',
        (tester) async {
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: HomeTitleBar()),
        ),
        GoRoute(
          path: '/notifications',
          builder: (context, state) => const Scaffold(body: Text('알림 목록')),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          notificationsProvider.overrideWith(
            (ref) async => const NotificationsResponse(
              notifications: [],
              unreadCount: 12,
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();

      final title = find.text('홈');
      final bell = find.byType(IconButton);
      final asset = find.byType(Image);
      expect(title, findsOneWidget);
      expect(tester.getCenter(title).dx, lessThan(tester.getCenter(bell).dx));
      expect(asset, findsOneWidget);
      expect((tester.widget<Image>(asset).image as AssetImage).assetName,
          'assets/icons/figma-home-bell.png');
      expect(find.text('9+'), findsOneWidget);
      expect(tester.getSemantics(bell).getSemanticsData().tooltip,
          '알림, 읽지 않은 알림 12개');

      await tester.tap(bell);
      await tester.pumpAndSettle();
      expect(find.text('알림 목록'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'retains activity during same-day refresh but discards it at midnight',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(
          {'user_daily_goal_v2:test-account': 10});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 9, 27, 14);
      final nextDashboard = Completer<DashboardModel>();
      var requests = 0;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentAccountIdProvider.overrideWithValue('test-account'),
          currentAccountReaderProvider.overrideWithValue(() => 'test-account'),
          sharedPreferencesProvider.overrideWithValue(prefs),
          studyClockProvider.overrideWithValue(() => now),
          dashboardProvider.overrideWith((ref) {
            ref.watch(studyDateProvider);
            requests++;
            return requests == 1
                ? Future.value(DashboardModel.fromJson({
                    'streak': {
                      'current': 2,
                      'longest': 2,
                      'studiedToday': true
                    },
                    'weeklyStats': [
                      {'date': '2026-09-27', 'hasStudied': true},
                    ],
                    'today': {
                      'vocabularyGoal': {
                        'date': '2026-09-27',
                        'answeredCount': 3,
                      },
                    },
                  }))
                : nextDashboard.future;
          }),
          profileProvider.overrideWith((ref) async => const UserProfileModel(
              nickname: 'Test',
              dailyGoal: 10,
              showKana: false,
              jlptLevel: 'N5')),
          missionsProvider.overrideWith((ref) async => []),
        ],
        child: const MaterialApp(home: HomePage()),
      ));
      await tester.pumpAndSettle();
      final studiedToday = find.bySemanticsLabel(RegExp('오늘도 학습했어요'));
      final chart = find.byType(WeeklyChart);
      final chartTop = tester.getTopLeft(chart).dy;
      expect(studiedToday, findsOneWidget);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(HomePage)));
      container.invalidate(dashboardProvider);
      await tester.pump();
      expect(studiedToday, findsOneWidget);
      expect(find.byType(HomeStreakSkeleton), findsNothing);
      expect(tester.widget<WeeklyChart>(chart).weeklyStats.single.date,
          '2026-09-27');
      expect(tester.getTopLeft(chart).dy, chartTop);

      now = DateTime.utc(2026, 9, 27, 15);
      container.read(studyDateProvider.notifier).refresh();
      await tester.pump();
      expect(find.byType(StreakDailyCard), findsNothing);
      expect(studiedToday, findsNothing);
      expect(tester.widget<WeeklyChart>(chart).weeklyStats, isEmpty);
      nextDashboard.complete(DashboardModel.fromJson({
        'streak': {'current': 2, 'longest': 2, 'studiedToday': false}
      }));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('어제까지의 기록 · 오늘 학습하면 3일')),
        findsOneWidget,
      );
    });

    testWidgets(
        'holds weekly history and its position through an outage with an unknown goal',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      DashboardModel result(int streak) => DashboardModel.fromJson({
            'streak': {'current': streak, 'studiedToday': true},
            'weeklyStats': [
              {'date': '2026-09-27', 'hasStudied': true},
            ],
          });
      var response = Future.value(result(3));
      var profileReads = 0;
      var requests = 0;
      final container = ProviderContainer(overrides: [
        currentAccountIdProvider.overrideWithValue('test-account'),
        currentAccountReaderProvider.overrideWithValue(() => 'test-account'),
        sharedPreferencesProvider.overrideWithValue(prefs),
        studyClockProvider.overrideWithValue(() => DateTime.utc(2026, 9, 27)),
        dashboardProvider.overrideWith((ref) {
          requests++;
          return response;
        }),
        profileProvider.overrideWith((ref) async {
          profileReads++;
          return const UserProfileModel(
              nickname: 'Test',
              dailyGoal: 10,
              showKana: false,
              jlptLevel: 'N5');
        }),
        missionsProvider.overrideWith((ref) async => []),
      ]);
      try {
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HomePage()),
        ));
        await tester.pumpAndSettle();
        final chart = find.byType(WeeklyChart);
        final streak = find.byType(StreakDailyCard);
        final chartTop = tester.getTopLeft(chart).dy;
        final retry = find.text('최근 기록 표시 중 · 다시 확인');
        expect(
            find.byWidgetPredicate((widget) =>
                widget is Text && widget.semanticsLabel == '오늘 학습량 확인 필요'),
            findsOneWidget);

        final offline = Completer<DashboardModel>();
        response = offline.future;
        container.invalidate(dashboardProvider);
        await tester.pump();
        expect(tester.getTopLeft(chart).dy, chartTop);
        expect(tester.widget<StreakDailyCard>(streak).streak.current, 3);
        offline.completeError(
            const ApiException(message: 'offline', statusCode: 503));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(chart).dy, chartTop);
        expect(tester.widget<WeeklyChart>(chart).weeklyStats, hasLength(1));
        expect(tester.widget<StreakDailyCard>(streak).streak.current, 3);
        expect(retry, findsOneWidget);

        response = Future.value(result(4));
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
        expect(tester.widget<StreakDailyCard>(streak).streak.current, 4);
        expect(retry, findsNothing);
        expect(requests, 3);
        expect(profileReads, 1);

        final denied = Completer<DashboardModel>();
        response = denied.future;
        container.invalidate(dashboardProvider);
        await tester.pump();
        denied.completeError(
            const ApiException(message: 'denied', statusCode: 403));
        await tester.pumpAndSettle();
        expect(streak, findsNothing);
        expect(tester.widget<WeeklyChart>(chart).weeklyStats, isEmpty);
        expect(retry, findsNothing);
      } finally {
        await tester.pumpWidget(const SizedBox());
        container.dispose();
      }
    });

    testWidgets('keeps the redesigned home layout through partial loading',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      // Use completers that never complete to simulate loading
      final dashboardCompleter = Completer<DashboardModel>();
      final profileCompleter = Completer<UserProfileModel>();
      final missionsCompleter = Completer<List<MissionModel>>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAccountIdProvider.overrideWithValue('test-account'),
            currentAccountReaderProvider
                .overrideWithValue(() => 'test-account'),
            sharedPreferencesProvider.overrideWith((ref) => prefs),
            dashboardProvider.overrideWith(
              (ref) => dashboardCompleter.future,
            ),
            profileProvider.overrideWith(
              (ref) => profileCompleter.future,
            ),
            missionsProvider.overrideWith(
              (ref) => missionsCompleter.future,
            ),
          ],
          child: const MaterialApp(home: HomePage()),
        ),
      );

      expect(find.text('홈'), findsOneWidget);
      expect(find.byType(HomeStreakSkeleton), findsOneWidget);
      expect(find.byType(HomeGreetingSkeleton), findsOneWidget);
      expect(find.byKey(const ValueKey('quick-start-tab-vocabulary')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('quick-start-tab-grammar')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('quick-start-tab-sentence')),
          findsOneWidget);
      expect(find.text('0%'), findsNothing);
      expect(find.text('데이터를 불러올 수 없습니다'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('quick-start-tab-grammar')));
      await tester.pump();
      expect(
          tester
              .widget<AppSegmentedTabs>(find.byType(AppSegmentedTabs))
              .selectedIndex,
          1);

      profileCompleter.complete(const UserProfileModel(
        nickname: '테스트',
        dailyGoal: 20,
        showKana: false,
        jlptLevel: 'N5',
      ));
      await tester.pump();
      expect(find.text('테스트님, 오늘도 힘내볼까요?'), findsOneWidget);
      expect(find.byType(HomeGreetingSkeleton), findsNothing);
      expect(find.byType(HomeStreakSkeleton), findsOneWidget);
      expect(find.text('0%'), findsNothing);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is Text && widget.semanticsLabel == '오늘 학습량 확인 필요'),
          findsNothing);

      dashboardCompleter.complete(DashboardModel.fromJson({}));
      missionsCompleter.complete([]);
      await tester.pumpAndSettle();
      expect(find.byType(HomeStreakSkeleton), findsNothing);
      expect(
          tester
              .widget<AppSegmentedTabs>(find.byType(AppSegmentedTabs))
              .selectedIndex,
          1);
    });

    for (final hasMissions in [true, false]) {
      testWidgets('keeps Kana and the chart stable with missions: $hasMissions',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(375, 1500));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        SharedPreferences.setMockInitialValues({'user_show_kana': true});
        final prefs = await SharedPreferences.getInstance();
        final dashboard = Completer<DashboardModel>();
        final refresh = Completer<DashboardModel>();
        final missions = Completer<List<MissionModel>>();
        var dashboardRequests = 0;
        final container = ProviderContainer(overrides: [
          currentAccountIdProvider.overrideWithValue('test-account'),
          currentAccountReaderProvider.overrideWithValue(() => 'test-account'),
          sharedPreferencesProvider.overrideWithValue(prefs),
          dashboardProvider.overrideWith(
            (ref) =>
                dashboardRequests++ == 0 ? dashboard.future : refresh.future,
          ),
          profileProvider.overrideWith((ref) async => const UserProfileModel(
                nickname: '하루코토',
                dailyGoal: 10,
                showKana: true,
                jlptLevel: 'N5',
              )),
          missionsProvider.overrideWith((ref) => missions.future),
        ]);
        try {
          await tester.pumpWidget(UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: HomePage()),
          ));
          await tester.pumpAndSettle();
          final quickStart = find.byType(QuickStartCard);
          final chart = find.text('주간 학습');
          final initialTop = tester.getTopLeft(quickStart).dy;
          expect(find.text('가나 문자 학습'), findsOneWidget);

          final ready = DashboardModel.fromJson({
            'kanaProgress': {
              'hiragana': {'learned': 1, 'total': 46},
              'katakana': {'learned': 0, 'total': 46},
            },
          });
          dashboard.complete(ready);
          await tester.pumpAndSettle();
          expect(find.text('1/92 학습 완료'), findsOneWidget);
          expect(tester.getTopLeft(quickStart).dy, closeTo(initialTop, 1));

          final beforeMissions = tester.getTopLeft(chart).dy;
          missions.complete(hasMissions
              ? [
                  for (final type in ['correct', 'kana', 'quiz'])
                    MissionModel.fromJson({
                      'missionType': type,
                      'currentCount': 2,
                      'targetCount': 10,
                    }),
                ]
              : []);
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(chart).dy, closeTo(beforeMissions, 1));
          if (!hasMissions) {
            expect(find.text('오늘 진행할 미션이 없어요'), findsOneWidget);
          }

          container.invalidate(dashboardProvider);
          await tester.pump();
          expect(find.text('1/92 학습 완료'), findsOneWidget);
          expect(tester.getTopLeft(quickStart).dy, closeTo(initialTop, 1));
          refresh.complete(ready);
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(quickStart).dy, closeTo(initialTop, 1));
          expect(tester.getTopLeft(chart).dy, closeTo(beforeMissions, 1));
        } finally {
          await tester.pumpWidget(const SizedBox());
          container.dispose();
        }
      });
    }

    testWidgets('shows error state when providers fail with no data',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAccountIdProvider.overrideWithValue('test-account'),
            currentAccountReaderProvider
                .overrideWithValue(() => 'test-account'),
            sharedPreferencesProvider.overrideWith((ref) => prefs),
            dashboardProvider.overrideWith(
              (ref) => Future<DashboardModel>.error(Exception('API down')),
            ),
            profileProvider.overrideWith(
              (ref) => Future<UserProfileModel>.error(Exception('API down')),
            ),
            missionsProvider.overrideWith(
              (ref) => Future<List<MissionModel>>.error(Exception('API down')),
            ),
          ],
          child: const MaterialApp(home: HomePage()),
        ),
      );

      // Let async providers settle
      await tester.pumpAndSettle();

      // AppErrorRetry default message should be visible
      expect(find.text('데이터를 불러올 수 없습니다'), findsOneWidget);
      expect(find.text('다시 시도'), findsOneWidget);
    });

    testWidgets('shows data when providers resolve', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final dashboard = DashboardModel(
        showKana: false,
        today: TodayStats.fromJson({}),
        streak: StreakData.fromJson({}),
        weeklyStats: [],
      );
      const profile = UserProfileModel(
        nickname: 'TestUser',
        dailyGoal: 10,
        showKana: false,
        jlptLevel: 'N5',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAccountIdProvider.overrideWithValue('test-account'),
            currentAccountReaderProvider
                .overrideWithValue(() => 'test-account'),
            sharedPreferencesProvider.overrideWith((ref) => prefs),
            dashboardProvider.overrideWith(
              (ref) => Future.value(dashboard),
            ),
            profileProvider.overrideWith(
              (ref) => Future.value(profile),
            ),
            missionsProvider.overrideWith(
              (ref) => Future.value(<MissionModel>[]),
            ),
          ],
          child: const MaterialApp(home: HomePage()),
        ),
      );

      // Let the provider results reach the home screen.
      await tester.pump();
      await tester.pump();

      final title = find.text('홈');
      final streak = find.text('연속 학습');
      final greeting = find.text('TestUser님, 오늘도 힘내볼까요?');
      expect(greeting, findsOneWidget);
      expect(
          tester.getTopLeft(title).dy, lessThan(tester.getTopLeft(streak).dy));
      expect(tester.getTopLeft(streak).dy,
          lessThan(tester.getTopLeft(greeting).dy));
      // Should NOT show error
      expect(find.text('데이터를 불러올 수 없습니다'), findsNothing);
    });
  });
}
