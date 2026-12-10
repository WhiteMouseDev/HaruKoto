import 'dart:async';

import 'package:dio/dio.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/study_clock_provider.dart';
import 'models/by_category_model.dart';
import 'models/heatmap_data_model.dart';
import 'models/level_progress_model.dart';
import 'models/stats_history_model.dart';
import 'models/study_overview_model.dart';
import 'models/time_chart_model.dart';
import 'models/volume_chart_model.dart';

class StatsRepository {
  // Allow corrections from another device or delayed server writes to surface.
  static const _historyCacheLifetime = Duration(minutes: 5);

  final Dio _dio;
  final DateTime Function() _now;
  final bool Function()? _isHistorySessionCurrent;
  final _historyRequests = CancelToken();
  final _pastMonths = <({int year, int month}),
      ({DateTime fetchedAt, List<StatsHistoryRecord> records})>{};
  final _pastMonthsInFlight =
      <({int year, int month}), Future<List<StatsHistoryRecord>>>{};

  StatsRepository(this._dio,
      {DateTime Function()? now, bool Function()? isHistorySessionCurrent})
      : _now = now ?? DateTime.now,
        _isHistorySessionCurrent = isHistorySessionCurrent;

  Future<List<StatsHistoryRecord>> fetchHistory(int year) async {
    final now = studyDateInKorea(_now());
    final currentYear = now.year;
    final maxMonth = year == currentYear ? now.month : 12;

    final futures =
        List.generate(maxMonth, (i) => fetchMonthHistory(year, i + 1));

    final results = await Future.wait(futures);
    return results.expand((list) => list).toList();
  }

  Future<List<StatsHistoryRecord>> fetchMonthHistory(
      int year, int month) async {
    _checkHistorySession();
    final now = _now().toUtc();
    final studyDate = studyDateInKorea(now);
    final period = (year: year, month: month);

    // Active-month reloads must observe writes even when a GET is in flight.
    if (year > studyDate.year ||
        (year == studyDate.year && month >= studyDate.month)) {
      return _loadMonthHistory(period);
    }

    _pastMonths.removeWhere((_, cached) =>
        now.isBefore(cached.fetchedAt) ||
        now.difference(cached.fetchedAt) >= _historyCacheLifetime);
    final cached = _pastMonths[period];
    if (cached != null) return cached.records;

    return _pastMonthsInFlight.putIfAbsent(period, () {
      late final Future<List<StatsHistoryRecord>> request;
      request = _loadMonthHistory(period).then((records) {
        final snapshot = List<StatsHistoryRecord>.unmodifiable(records);
        if (identical(_pastMonthsInFlight[period], request)) {
          _pastMonths[period] = (fetchedAt: _now().toUtc(), records: snapshot);
        }
        return snapshot;
      }).whenComplete(() {
        if (identical(_pastMonthsInFlight[period], request)) {
          _pastMonthsInFlight.remove(period);
        }
      });
      return request;
    });
  }

  void invalidateHistoryMonth(int year, int month) {
    final period = (year: year, month: month);
    _pastMonths.remove(period);
    _pastMonthsInFlight.remove(period);
  }

  void disposeHistory() {
    _pastMonths.clear();
    _pastMonthsInFlight.clear();
    _historyRequests.cancel('Study history session ended');
  }

  void _checkHistorySession() {
    if (_historyRequests.isCancelled ||
        _isHistorySessionCurrent?.call() == false) {
      throw const ApiException(message: '계정이 변경되어 학습 기록을 다시 확인해 주세요.');
    }
  }

  Future<List<StatsHistoryRecord>> _loadMonthHistory(
      ({int year, int month}) period) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/stats/history',
      queryParameters: {'year': period.year, 'month': period.month},
      cancelToken: _historyRequests,
    );
    _checkHistorySession();
    final records = response.data?['records'] as List<dynamic>? ?? [];
    return records
        .map((e) => StatsHistoryRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<HeatmapResponse> fetchHeatmap(int year, {int? month}) async {
    try {
      final params = <String, dynamic>{'year': year};
      if (month != null) params['month'] = month;
      final response = await _dio.get<Map<String, dynamic>>(
        '/stats/heatmap',
        queryParameters: params,
      );
      return HeatmapResponse.fromJson(response.data ?? {});
    } catch (e) {
      unawaited(Sentry.captureException(e, stackTrace: StackTrace.current));
      return const HeatmapResponse(data: []);
    }
  }

  Future<JlptProgressResponse> fetchJlptProgress() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/stats/jlpt-progress',
        queryParameters: {'include_all_levels': true},
      );
      return JlptProgressResponse.fromJson(response.data ?? {});
    } catch (error, stackTrace) {
      unawaited(Sentry.captureException(error, stackTrace: stackTrace));
      rethrow;
    }
  }

  Future<StudyOverview> fetchStudyOverview() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/stats/study-overview');
    return StudyOverview.fromJson(response.data ?? {});
  }

  Future<TimeChartResponse> fetchTimeChart(int days) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/stats/time-chart',
        queryParameters: {'days': days},
      );
      return TimeChartResponse.fromJson(response.data ?? {});
    } catch (e) {
      unawaited(Sentry.captureException(e, stackTrace: StackTrace.current));
      return const TimeChartResponse(data: []);
    }
  }

  Future<VolumeChartResponse> fetchVolumeChart(int days) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/stats/volume-chart',
        queryParameters: {'days': days},
      );
      return VolumeChartResponse.fromJson(response.data ?? {});
    } catch (e) {
      unawaited(Sentry.captureException(e, stackTrace: StackTrace.current));
      return const VolumeChartResponse(data: []);
    }
  }

  Future<ByCategoryResponse> fetchByCategory() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/stats/by-category',
      );
      return ByCategoryResponse.fromJson(response.data ?? {});
    } catch (e) {
      unawaited(Sentry.captureException(e, stackTrace: StackTrace.current));
      return const ByCategoryResponse(
        vocabulary: CategoryStats(total: 0, daily: []),
        grammar: CategoryStats(total: 0, daily: []),
        sentences: CategoryStats(total: 0, daily: []),
      );
    }
  }
}
