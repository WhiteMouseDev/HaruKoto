import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:harukoto_mobile/core/network/connectivity_service.dart';
import 'package:harukoto_mobile/core/providers/study_clock_provider.dart';
import 'package:harukoto_mobile/features/study/providers/quiz_progress_refresh_provider.dart';
import 'package:harukoto_mobile/shared/widgets/bottom_nav.dart';
import 'package:harukoto_mobile/shared/widgets/main_shell.dart';

void main() {
  testWidgets('refreshes saved quizzes after one minute in the background',
      (tester) async {
    var now = DateTime.utc(2026, 9, 27, 5);
    final refresh = _RefreshSpy();
    final container = ProviderContainer(overrides: [
      quizProgressRefreshProvider.overrideWithValue(refresh),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
      studyClockProvider.overrideWithValue(() => now),
    ]);
    final router = GoRouter(initialLocation: '/home', routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/home',
              builder: (_, __) => const Text('Home'),
              routes: [
                GoRoute(
                  path: 'details',
                  builder: (_, __) => const Text('Home details'),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/study', builder: (_, __) => const Text('Study')),
          ]),
        ],
      ),
    ]);
    try {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();
      router.go('/home/details');
      await tester.pumpAndSettle();
      tester.widget<BottomNav>(find.byType(BottomNav)).onTap(1);
      await tester.pumpAndSettle();
      tester.widget<BottomNav>(find.byType(BottomNav)).onTap(0);
      await tester.pumpAndSettle();
      expect(find.text('Home details'), findsOneWidget);
      tester.widget<BottomNav>(find.byType(BottomNav)).onTap(0);
      await tester.pumpAndSettle();
      expect(find.text('Home details'), findsNothing);
      expect(refresh.calls, 0);

      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      now = now.add(const Duration(minutes: 2));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(refresh.calls, 0);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 59));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(refresh.calls, 0);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      now = now.add(const Duration(seconds: 30));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 30));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(refresh.calls, 1);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(refresh.calls, 1);
    } finally {
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      container.dispose();
    }
  });
}

class _RefreshSpy extends Fake implements QuizProgressRefresh {
  int calls = 0;

  @override
  void refresh() => calls++;
}
