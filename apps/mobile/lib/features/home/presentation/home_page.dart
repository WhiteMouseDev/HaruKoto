import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/study_clock_provider.dart';
import '../../study/presentation/widgets/saved_quiz_section.dart';
import '../../../core/providers/user_preferences_provider.dart';
import '../../study/providers/quiz_progress_refresh_provider.dart';
import '../../study/providers/lesson_activity_sync_provider.dart';
import '../../study/presentation/widgets/lesson_activity_pending_banner.dart';
import '../../../shared/widgets/app_error_retry.dart';
import '../data/models/dashboard_model.dart';
import 'widgets/home_skeleton.dart';
import '../providers/home_provider.dart';
import '../providers/study_activity_refresh_provider.dart';
import 'widgets/daily_missions_card.dart';
import 'widgets/home_header.dart';
import 'widgets/kana_cta_card.dart';
import 'widgets/quick_start_card.dart';
import 'widgets/streak_daily_card.dart';
import 'widgets/shortcut_grid.dart';
import 'widgets/weekly_chart.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  ({String owner, DateTime date, DashboardModel data})? _activitySnapshot;
  String? _kanaOwner;
  KanaProgressData? _kanaProgress;

  Future<void> _refresh() async {
    ref.read(quizProgressRefreshProvider).refresh();
    ref.read(studyActivityRefreshProvider).refresh();
    ref.invalidate(profileProvider);
    ref.invalidate(missionsProvider);
    unawaited(ref.read(lessonActivitySyncProvider.notifier).sync());
    await Future.wait<void>([
      ref
          .read(dashboardProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
      ref
          .read(profileProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
      ref
          .read(missionsProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace __) {}),
    ]);
  }

  void _retryDashboard() => ref.invalidate(dashboardProvider);

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(currentAccountIdProvider);
    final accountCurrent =
        owner != null && ref.watch(currentAccountReaderProvider)() == owner;
    final dashboardAsync = ref.watch(dashboardProvider);
    final profileAsync = ref.watch(profileProvider);
    final missionsAsync = ref.watch(missionsProvider);
    final preferences = ref.watch(userPreferencesProvider);
    final studyDate = ref.watch(studyDateProvider);

    // Show error if ANY provider has error and NO provider has data yet
    final hasAnyError = dashboardAsync.hasError ||
        profileAsync.hasError ||
        missionsAsync.hasError;
    final hasAnyValue = dashboardAsync.hasValue ||
        profileAsync.hasValue ||
        missionsAsync.hasValue;

    // Today's goal needs a fresh dashboard. Read-only activity can keep its
    // position and last result across a delay or temporary transport error.
    final dashboard =
        accountCurrent && !dashboardAsync.isLoading && !dashboardAsync.hasError
            ? dashboardAsync.value
            : null;
    final dashboardLoading = dashboardAsync.isLoading;
    final dashboardFailed =
        dashboardAsync.hasError && !dashboardAsync.isLoading;
    final temporaryFailure = isTemporaryReadFailure(dashboardAsync.error);
    final snapshot = _activitySnapshot;
    if (owner != null && dashboard != null) {
      _activitySnapshot = (owner: owner, date: studyDate, data: dashboard);
    } else if (!accountCurrent ||
        snapshot?.owner != owner ||
        snapshot?.date != studyDate ||
        (dashboardAsync.hasError && !temporaryFailure)) {
      _activitySnapshot = null;
    }
    final activity = dashboard ??
        (dashboardLoading || temporaryFailure ? _activitySnapshot?.data : null);

    if (activity == null &&
        hasAnyError &&
        !hasAnyValue &&
        (!dashboardAsync.isLoading || dashboardAsync.hasError) &&
        (!profileAsync.isLoading || profileAsync.hasError) &&
        (!missionsAsync.isLoading || missionsAsync.hasError)) {
      return Scaffold(
        body: SafeArea(
          child: Column(children: [
            const LessonActivityPendingBanner(),
            Expanded(child: AppErrorRetry(onRetry: _refresh)),
          ]),
        ),
      );
    }
    final profile =
        accountCurrent && !profileAsync.isReloading ? profileAsync.value : null;
    final missions = accountCurrent && !missionsAsync.isReloading
        ? missionsAsync.value
        : null;

    // The Kana total is not tied to the daily goal/date. Keep it while the
    // same account refreshes, but never take position or data from an old user.
    final kanaOwner = accountCurrent ? owner : null;
    if (_kanaOwner != kanaOwner ||
        (dashboardAsync.hasError && !temporaryFailure)) {
      _kanaOwner = kanaOwner;
      _kanaProgress = null;
    }
    if (dashboard != null) _kanaProgress = dashboard.kanaProgress;

    final topInset = MediaQuery.paddingOf(context).top;
    final minimumTopInset =
        Theme.of(context).platform == TargetPlatform.iOS && topInset >= 44
            ? 54.0
            : 0.0;

    return Scaffold(
      body: SafeArea(
        minimum: EdgeInsets.only(top: minimumTopInset),
        child: RefreshIndicator(
          color: Theme.of(context).colorScheme.primary,
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 72),
            children: [
              const HomeTitleBar(),
              const LessonActivityPendingBanner(),
              const SizedBox(height: AppSizes.sm),
              if (activity != null)
                StreakDailyCard(
                  streak: activity.streak,
                  today: activity.today,
                  weeklyStats: activity.weeklyStats,
                  dailyGoal: preferences.dailyGoalConfirmed
                      ? preferences.dailyGoal
                      : 0,
                )
              else
                HomeStreakSkeleton(
                  onRetry: dashboardFailed ? _retryDashboard : null,
                ),
              const SizedBox(height: AppSizes.lg),
              if (profile == null && profileAsync.isLoading)
                const HomeGreetingSkeleton()
              else
                HomeHeader(nickname: profile?.nickname ?? '학습자'),
              const SizedBox(height: 11),
              if (accountCurrent && preferences.showKana) ...[
                KanaCtaCard(
                  kanaProgress: _kanaProgress,
                  isLoading: dashboardLoading && _kanaProgress == null,
                ),
                const SizedBox(height: AppSizes.md),
              ],
              QuickStartCard(
                today: dashboard?.today,
                isLoading: dashboardLoading,
                dailyGoal: preferences.dailyGoal,
                dailyGoalKnown:
                    accountCurrent && preferences.dailyGoalConfirmed,
                jlptLevel: preferences.jlptLevel,
                showSavedQuiz: false,
              ),
              const SizedBox(height: AppSizes.xl),
              DailyMissionsCard(
                missions: missions ?? const [],
                isLoading: missions == null && missionsAsync.isLoading,
                onRetry: missionsAsync.hasError
                    ? () => ref.invalidate(missionsProvider)
                    : null,
              ),
              const SizedBox(height: 40),
              WeeklyChart(
                key: ValueKey(owner),
                weeklyStats: activity?.weeklyStats ?? const [],
                questionStats: activity?.weeklyQuestionStats,
                studyDate: studyDate,
                isLoading: dashboardLoading && activity == null,
                hasError: dashboardFailed,
                onRetry: activity != null && dashboardFailed
                    ? _retryDashboard
                    : null,
              ),
              const SizedBox(height: 33),
              const ShortcutGrid(),
              const SavedQuizSection(
                compact: true,
                padding: EdgeInsets.fromLTRB(20, 32, 20, 0),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
