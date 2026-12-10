import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/providers/study_clock_provider.dart';
import '../../../core/providers/user_preferences_provider.dart';
import '../../../core/theme/text_theme.dart';
import '../../../shared/widgets/app_segmented_tabs.dart';
import '../../home/providers/home_provider.dart';
import '../providers/stats_provider.dart';
import 'widgets/period_tab.dart';
import 'widgets/study_tab.dart';
import 'widgets/jlpt_tab.dart';

class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  int _selectedTab = 0;
  int? _selectedHeatmapYear;
  String? _owner;
  final _visitedTabs = <int>{};

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(currentAccountIdProvider);
    final accountCurrent =
        owner != null && ref.watch(currentAccountReaderProvider)() == owner;
    final scopeOwner = accountCurrent ? owner : null;
    if (_owner != scopeOwner) {
      _owner = scopeOwner;
      _selectedTab = 0;
      _selectedHeatmapYear = null;
      _visitedTabs.clear();
    }
    const tabLabels = ['기간별', '학습별', 'JLPT진도'];
    final activeTab = accountCurrent ? _selectedTab : 0;
    if (accountCurrent) {
      _visitedTabs.add(activeTab);
      // Keep previous queries available while this stats route is open. The
      // visible tab still owns its UI state, including JLPT's initial grade.
      if (activeTab != 0 && _visitedTabs.contains(0)) {
        final year = _selectedHeatmapYear ?? ref.watch(studyDateProvider).year;
        ref.listen(dashboardProvider, (_, __) {});
        ref.listen(statsHistoryProvider(year), (_, __) {});
      }
      if (activeTab != 1 && _visitedTabs.contains(1)) {
        ref.listen(studyOverviewProvider, (_, __) {});
      }
      if (activeTab != 2 && _visitedTabs.contains(2)) {
        ref.listen(jlptProgressProvider, (_, __) {});
      }
    }
    final content = switch (activeTab) {
      0 => _buildPeriod(accountCurrent ? owner : null),
      1 => _scroll(StudyTab(key: ValueKey(owner))),
      _ => _scroll(JlptTab(
          key: ValueKey(owner),
          currentLevel: ref.watch(userPreferencesProvider).jlptLevel,
        )),
    };

    final tabs = AppSegmentedTabs(
      labels: tabLabels,
      compact: true,
      selectedIndex: activeTab,
      onChanged: (index) => setState(() => _selectedTab = index),
    );

    return Scaffold(
      appBar: _buildStatsAppBar(context),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSizes.pageHorizontal, 6, AppSizes.pageHorizontal, 20),
            child: accountCurrent
                ? tabs
                : Semantics(
                    label: '학습 통계 메뉴를 준비하는 중',
                    enabled: false,
                    excludeSemantics: true,
                    child: ExcludeFocus(
                      child: IgnorePointer(
                        child: Opacity(opacity: 0.55, child: tabs),
                      ),
                    ),
                  ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              left: false,
              right: false,
              child: content,
            ),
          ),
        ],
      ),
    );
  }

  Widget _scroll(Widget child) => ListView(
        key: ValueKey(_selectedTab),
        padding: const EdgeInsets.fromLTRB(
            AppSizes.pageHorizontal, 0, AppSizes.pageHorizontal, AppSizes.xl),
        children: [child],
      );

  Widget _buildPeriod(String? owner) {
    final currentYear = ref.watch(studyDateProvider).year;
    final year =
        owner == null ? currentYear : _selectedHeatmapYear ?? currentYear;
    final dashboard = owner == null ? null : ref.watch(dashboardProvider);
    final history =
        owner == null ? null : ref.watch(statsHistoryProvider(year));
    final dashboardFailed = dashboard != null &&
        dashboard.hasError &&
        (!dashboard.isLoading || dashboard.retrying);
    final dashboardLoading = !dashboardFailed && (dashboard?.isLoading ?? true);
    final historyLoading = history?.isLoading ?? true;
    final snapshot =
        dashboardLoading || dashboardFailed ? null : dashboard?.value;
    return _scroll(PeriodTab(
      key: ValueKey(owner),
      today: snapshot?.today,
      questionStats: snapshot?.weeklyQuestionStats,
      isDashboardLoading: dashboardLoading,
      onRetryDashboard:
          dashboardFailed ? () => ref.invalidate(dashboardProvider) : null,
      historyRecords: history != null && !history.isLoading && !history.hasError
          ? history.requireValue
          : [],
      isHistoryLoading: historyLoading,
      hasHistoryError: history?.hasError ?? false,
      onRetryHistory: () => ref.invalidate(statsHistoryProvider(year)),
      heatmapYear: year,
      onHeatmapYearChange: owner == null
          ? null
          : (year) => setState(
                () => _selectedHeatmapYear = year == currentYear ? null : year,
              ),
    ));
  }

  AppBar _buildStatsAppBar(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.brightness == Brightness.light
        ? AppColors.redesignForeground
        : theme.colorScheme.onSurface;
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return AppBar(
      leadingWidth: 48,
      titleSpacing: AppSizes.xs,
      leading: canPop
          ? IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.maybePop(context),
              icon: Transform.translate(
                offset: const Offset(5, 6),
                child: Icon(LucideIcons.arrowLeft, size: 20, color: foreground),
              ),
            )
          : null,
      title: Transform.translate(
        offset: const Offset(0, 6),
        child: Text(
          '학습 통계',
          style: TextStyle(
            fontFamily: redesignFontFamily,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            height: 1.4,
            letterSpacing: -0.5,
            color: foreground,
          ),
        ),
      ),
    );
  }
}
