import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/auth/current_session_scope_provider.dart';
import '../../../core/providers/dio_provider.dart';
import '../../../core/providers/study_clock_provider.dart';
import '../data/models/by_category_model.dart';
import '../data/models/heatmap_data_model.dart';
import '../data/models/level_progress_model.dart';
import '../data/models/stats_history_model.dart';
import '../data/models/study_overview_model.dart';
import '../data/models/time_chart_model.dart';
import '../data/models/volume_chart_model.dart';
import '../data/stats_repository.dart';

final statsRepositoryProvider = Provider((ref) {
  // Invalidate the repository directly on logout to clear its in-memory
  // cache even when all dependent screens and subscriptions are paused.
  final session = watchSessionScope(ref);
  final repository = StatsRepository(
    ref.watch(dioProvider),
    now: ref.watch(studyClockProvider),
    isHistorySessionCurrent: () =>
        session.key != null && session.readCurrent() == session.key,
  );
  ref.onDispose(repository.disposeHistory);
  return repository;
});

void invalidateStatsHistoryMonth(Ref ref, DateTime activityDate) {
  // Without a repository there are no past-month records to evict.
  if (ref.exists(statsRepositoryProvider)) {
    ref
        .read(statsRepositoryProvider)
        .invalidateHistoryMonth(activityDate.year, activityDate.month);
  }
}

final statsHistoryProvider =
    FutureProvider.autoDispose.family<List<StatsHistoryRecord>, int>(
  (ref, year) {
    ref.watch(currentAccountIdProvider);
    ref.watch(studyDateProvider);
    return ref.watch(statsRepositoryProvider).fetchHistory(year);
  },
  // The annual calendar already provides an explicit retry in place.
  retry: (_, __) => null,
);

final statsMonthHistoryProvider = FutureProvider.autoDispose
    .family<List<StatsHistoryRecord>, ({int year, int month})>(
  (ref, period) {
    ref.watch(currentAccountIdProvider);
    ref.watch(studyDateProvider);
    return ref
        .watch(statsRepositoryProvider)
        .fetchMonthHistory(period.year, period.month);
  },
);

final heatmapProvider = FutureProvider.autoDispose.family<HeatmapResponse, int>(
  (ref, year) {
    ref.watch(currentAccountIdProvider);
    return ref.watch(statsRepositoryProvider).fetchHeatmap(year);
  },
);

final jlptProgressProvider = FutureProvider.autoDispose<JlptProgressResponse>(
  (ref) {
    ref.watch(currentAccountIdProvider);
    return ref.watch(statsRepositoryProvider).fetchJlptProgress();
  },
);

final studyOverviewProvider = FutureProvider.autoDispose<StudyOverview>((ref) {
  ref.watch(currentAccountIdProvider);
  ref.watch(studyDateProvider);
  return ref.watch(statsRepositoryProvider).fetchStudyOverview();
});

final timeChartProvider =
    FutureProvider.autoDispose.family<TimeChartResponse, int>(
  (ref, days) {
    ref.watch(currentAccountIdProvider);
    return ref.watch(statsRepositoryProvider).fetchTimeChart(days);
  },
);

final volumeChartProvider =
    FutureProvider.autoDispose.family<VolumeChartResponse, int>(
  (ref, days) {
    ref.watch(currentAccountIdProvider);
    return ref.watch(statsRepositoryProvider).fetchVolumeChart(days);
  },
);

final byCategoryProvider = FutureProvider.autoDispose<ByCategoryResponse>(
  (ref) {
    ref.watch(currentAccountIdProvider);
    return ref.watch(statsRepositoryProvider).fetchByCategory();
  },
);
