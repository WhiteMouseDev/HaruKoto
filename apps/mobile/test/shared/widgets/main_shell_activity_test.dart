import 'dart:async';

import 'package:harukoto_mobile/core/auth/current_account_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:harukoto_mobile/core/network/connectivity_service.dart';
import 'package:harukoto_mobile/core/providers/study_clock_provider.dart';
import 'package:harukoto_mobile/features/home/data/models/dashboard_model.dart';
import 'package:harukoto_mobile/features/home/presentation/widgets/streak_daily_card.dart';
import 'package:harukoto_mobile/features/home/providers/home_provider.dart';
import 'package:harukoto_mobile/features/home/providers/study_activity_refresh_provider.dart';
import 'package:harukoto_mobile/features/stats/providers/stats_provider.dart';
import 'package:harukoto_mobile/shared/widgets/bottom_nav.dart';
import 'package:harukoto_mobile/shared/widgets/main_shell.dart';

void main() {
  testWidgets('offline notice keeps the page and fixed controls in place',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final connectivity = StreamController<bool>();
    final container = ProviderContainer(overrides: [
      connectivityProvider.overrideWith((ref) => connectivity.stream),
    ]);
    final router = GoRouter(initialLocation: '/home', routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    const Align(
                      alignment: Alignment.topLeft,
                      child: Text('Home content'),
                    ),
                    Positioned(
                      bottom: MediaQuery.paddingOf(context).bottom + 16,
                      left: 16,
                      right: 16,
                      child: FilledButton(
                        onPressed: () {},
                        child: const Text('Fixed footer action'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ]),
        ],
      ),
    ]);
    try {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
        ),
      ));
      await tester.pump();
      final original = tester.getTopLeft(find.text('Home content'));
      final navigationTop = tester.getTopLeft(find.byType(BottomNav)).dy;
      final action = find.widgetWithText(FilledButton, 'Fixed footer action');
      final actionBounds = tester.getRect(action);
      final banner = find.text('인터넷 연결이 없습니다');
      connectivity.add(false);
      await tester.pumpAndSettle();
      expect(banner, findsOneWidget);
      expect(tester.getBottomLeft(banner).dy, lessThan(actionBounds.top));
      expect(tester.getRect(action), actionBounds);
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(find.text('Home content')), original);
      expect(tester.getTopLeft(find.byType(BottomNav)).dy, navigationTop);
      expect(find.byType(BottomNav).hitTestable(), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(banner, findsNothing);

      connectivity.add(true);
      await tester.pumpAndSettle();
      connectivity.add(false);
      await tester.pumpAndSettle();
      expect(banner, findsOneWidget);
      connectivity.add(true);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
      expect(tester.getRect(action), actionBounds);
      expect(tester.getTopLeft(find.text('Home content')), original);
    } finally {
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      container.dispose();
      unawaited(connectivity.close());
    }
  });

  testWidgets('home visits stay passive and short Korean rollover refreshes',
      (tester) async {
    var now = DateTime.utc(2026, 9, 27, 14, 59, 50);
    final refresh = _RefreshSpy();
    final container = ProviderContainer(overrides: [
      currentAccountIdProvider.overrideWithValue('test-account'),
      currentAccountReaderProvider.overrideWithValue(() => 'test-account'),
      studyClockProvider.overrideWithValue(() => now),
      studyActivityRefreshProvider.overrideWithValue(refresh),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
      dashboardProvider
          .overrideWith((ref) async => DashboardModel.fromJson({})),
      statsMonthHistoryProvider.overrideWith((ref, period) async => []),
    ]);
    final router = GoRouter(initialLocation: '/home', routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/home',
                builder: (_, __) => Scaffold(
                        body: StreakDailyCard(
                      streak: StreakData.fromJson({}),
                      today: TodayStats.fromJson({}),
                      weeklyStats: const [],
                      dailyGoal: 10,
                    )))
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/study', builder: (_, __) => const Text('Study content'))
          ]),
        ],
      ),
    ]);
    try {
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router)));
      await tester.pumpAndSettle();
      final dock = find.byType(BottomNav);
      final homeLabel = find.descendant(of: dock, matching: find.text('홈'));
      final studyLabel = find.descendant(of: dock, matching: find.text('학습'));
      expect(tester.widget<Text>(homeLabel).style?.fontWeight, FontWeight.w600);
      final studyStyle = tester.widget<Text>(studyLabel).style!;
      expect(studyStyle.fontSize, 11);
      expect(studyStyle.fontWeight, FontWeight.w500);
      expect(studyStyle.letterSpacing, -0.275);
      expect(studyStyle.height, 1.4);
      tester.widget<BottomNav>(dock).onTap(1);
      await tester.pumpAndSettle();
      expect(refresh.calls, 0);
      expect(
          tester.widget<Text>(studyLabel).style?.fontWeight, FontWeight.w600);
      tester.widget<BottomNav>(dock).onTap(0);
      await tester.pumpAndSettle();
      tester.widget<BottomNav>(dock).onTap(0);
      await tester.pumpAndSettle();
      expect(refresh.calls, 0);
      expect(container.read(studyDateProvider), DateTime.utc(2026, 9, 27));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = DateTime.utc(2026, 9, 27, 15);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(refresh.calls, 1);
      expect(container.read(studyDateProvider), DateTime.utc(2026, 9, 28));

      now = DateTime.utc(2026, 9, 28, 14, 59, 50);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = DateTime.utc(2026, 9, 28, 15);
      // The day timer may fire while the app is backgrounded.
      container.read(studyDateProvider.notifier).refresh();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(refresh.calls, 2);
      expect(container.read(studyDateProvider), DateTime.utc(2026, 9, 29));

      await tester.tap(find.byKey(const ValueKey('streak-calendar-action')));
      await tester.pumpAndSettle();
      expect(find.text('연속 학습 0일'), findsOneWidget);
      expect(find.byType(BottomNav).hitTestable(), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      container.dispose();
    }
  });
}

class _RefreshSpy extends Fake implements StudyActivityRefresh {
  int calls = 0;
  @override
  void refresh() => calls++;
}
