import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/current_account_provider.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/providers/study_clock_provider.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_sheet_handle.dart';
import '../../../../shared/widgets/app_skeleton.dart';
import '../../../../shared/widgets/haru_button_styles.dart';
import '../../../home/data/models/category_goals_model.dart';
import '../../../home/providers/home_provider.dart';
import '../../../my/providers/settings_sync_provider.dart';
import '../../data/models/smart_preview_model.dart';
import '../../providers/study_provider.dart';
import '../quiz_launch.dart';
import 'today_study_distribution_breakdown.dart';
import 'today_study_goal_picker.dart';
import 'today_study_progress_summary.dart';
import 'today_study_start_button.dart';

const _titleGoalOverlap = 5.0;

/// Bottom sheet for "오늘의 학습" — shows smart quiz preview,
/// distribution breakdown, goal setting, and start button.
class TodayStudySheet extends ConsumerStatefulWidget {
  final String jlptLevel;
  final String category;

  const TodayStudySheet({
    super.key,
    required this.jlptLevel,
    this.category = 'VOCABULARY',
  });

  @override
  ConsumerState<TodayStudySheet> createState() => _TodayStudySheetState();
}

class _TodayStudySheetState extends ConsumerState<TodayStudySheet> {
  bool _isGoalLoading = false;
  late final String? _owner;
  ({String category, String level, DateTime date})? _previewScope;
  SmartPreviewModel? _lastPreview;

  @override
  void initState() {
    super.initState();
    _owner = ref.read(currentAccountIdProvider);
  }

  bool get _accountCurrent =>
      _owner != null &&
      ref.read(currentAccountIdProvider) == _owner &&
      ref.read(currentAccountReaderProvider)() == _owner;

  Future<void> _showGoalPicker({
    required int currentGoal,
    required DailyGoalCategory category,
    required bool hasCategoryGoal,
  }) async {
    if (_isGoalLoading || !_accountCurrent) return;
    final goal = await showTodayStudyGoalPicker(
      context: context,
      currentGoal: currentGoal,
      title: hasCategoryGoal ? '${category.label} 하루 목표 설정' : '하루 목표 설정',
    );
    if (!mounted || goal == null || goal == currentGoal || !_accountCurrent) {
      return;
    }

    setState(() => _isGoalLoading = true);
    try {
      final settings = ref.read(settingsSyncServiceProvider);
      if (hasCategoryGoal) {
        await settings.updateCategoryDailyGoal(category, goal);
      } else {
        await settings.updateDailyGoal(goal);
      }
      if (mounted && _accountCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('하루 목표가 $goal개로 변경되었습니다'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted && _accountCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('목표 변경에 실패했습니다'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isGoalLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category == 'GRAMMAR'
        ? DailyGoalCategory.grammar
        : DailyGoalCategory.vocabulary;
    final previewProvider = smartPreviewProvider(
        (category: widget.category, jlptLevel: widget.jlptLevel));
    final livePreview = ref.watch(previewProvider);
    final dashboard = ref.watch(dashboardProvider);
    final studyDate = ref.watch(studyDateProvider);
    ref.watch(currentAccountIdProvider);
    final accountCurrent = _accountCurrent;
    final scope =
        (category: widget.category, level: widget.jlptLevel, date: studyDate);
    if (_previewScope != scope || !accountCurrent) {
      _previewScope = scope;
      _lastPreview = null;
    }

    final isFresh = accountCurrent &&
        !livePreview.isLoading &&
        !livePreview.hasError &&
        livePreview.hasValue;
    if (isFresh) _lastPreview = livePreview.requireValue;
    final data = _lastPreview;
    final loading = accountCurrent && livePreview.isLoading;
    final error = accountCurrent && !loading && !isFresh;
    final categoryGoals = dashboard.value?.today.categoryGoals;
    final hasCategoryGoal = categoryGoals?.date == studyDateKey(studyDate);
    final canEdit = isFresh &&
        !dashboard.isLoading &&
        !dashboard.hasError &&
        (hasCategoryGoal ||
            (dashboard.hasValue &&
                categoryGoals == null &&
                category == DailyGoalCategory.vocabulary));
    final currentGoal =
        hasCategoryGoal || category == DailyGoalCategory.vocabulary
            ? data?.dailyGoal
            : null;
    final totalCount = data?.sessionDistribution.total ?? 0;

    void start() {
      if (!mounted ||
          _isGoalLoading ||
          !_accountCurrent ||
          ref.read(studyDateProvider) != studyDate) {
        return;
      }
      final current = ref.read(previewProvider);
      if (current.isLoading ||
          current.hasError ||
          !identical(current.value, data)) {
        return;
      }
      Navigator.pop(context);
      openQuizPageForSession(
        context,
        quizType: widget.category,
        jlptLevel: widget.jlptLevel,
        count: totalCount,
        mode: 'smart',
      );
    }

    return _TodayStudySheetLayout(
      title: '오늘의 ${category.label}',
      content: [
        _TodayStudyGoal(
          jlptLevel: widget.jlptLevel,
          currentGoal: currentGoal,
          isLoading: loading && data == null,
          onGoalTap: canEdit && !_isGoalLoading && currentGoal != null
              ? () => _showGoalPicker(
                    currentGoal: currentGoal,
                    category: category,
                    hasCategoryGoal: hasCategoryGoal,
                  )
              : null,
        ),
        TodayStudyDistributionBreakdown(
          distribution: data?.sessionDistribution,
          category: widget.category,
          statusMessage: !accountCurrent
              ? '계정이 변경되어 다시 열어주세요'
              : error && data == null
                  ? '학습 정보를 불러오지 못했어요'
                  : null,
        ),
        const SizedBox(height: AppSizes.sm),
        TodayStudyProgressSummary(
          progress: data?.overallProgress,
          isLoading: loading && data == null,
          jlptLevel: widget.jlptLevel,
          category: widget.category,
        ),
      ],
      footer: TodayStudyStartButton(
        totalCount: totalCount,
        category: widget.category,
        label: !accountCurrent
            ? '닫기'
            : loading
                ? '학습 준비 중'
                : error
                    ? '다시 시도'
                    : null,
        onStart: !accountCurrent
            ? () => Navigator.pop(context)
            : error
                ? () => ref.invalidate(previewProvider)
                : isFresh && totalCount > 0 && !_isGoalLoading
                    ? start
                    : null,
      ),
    );
  }
}

class _TodayStudySheetLayout extends StatelessWidget {
  const _TodayStudySheetLayout({
    required this.title,
    required this.content,
    required this.footer,
  });

  final String title;
  final List<Widget> content;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(
              AppSizes.pageHorizontal,
              AppSizes.pageHorizontal,
              AppSizes.pageHorizontal,
              0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppSheetHandle.todayStudy(),
                const SizedBox(height: AppSizes.md - _titleGoalOverlap),
                // The 48-point goal button can start in the title's bottom
                // line spacing without shifting the visible title or badge.
                Transform.translate(
                  offset: const Offset(0, _titleGoalOverlap),
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: HaruTypography.krTitle2.copyWith(
                        color: theme.brightness == Brightness.light
                            ? AppColors.redesignForeground
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
                ...content,
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSizes.pageHorizontal,
            AppSizes.md,
            AppSizes.pageHorizontal,
            // The branch navigator inherits the tab bar height as bottom padding.
            AppSizes.lg + MediaQuery.paddingOf(context).bottom,
          ),
          child: footer,
        ),
      ],
    );
  }
}

class _TodayStudyGoal extends StatelessWidget {
  const _TodayStudyGoal({
    required this.jlptLevel,
    required this.currentGoal,
    required this.isLoading,
    required this.onGoalTap,
  });

  final String jlptLevel;
  final int? currentGoal;
  final bool isLoading;
  final VoidCallback? onGoalTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final labelStyle = HaruTypography.krBody3.copyWith(
      color: isLight
          ? const Color(0xFF505050)
          : theme.colorScheme.onSurfaceVariant,
    );
    const padding = EdgeInsets.only(top: 6 + _titleGoalOverlap, bottom: 16);
    final goal = currentGoal;
    final content = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSizes.xs,
      runSpacing: AppSizes.xs,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: isLight
                ? AppColors.redesignVocabulary
                : theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(AppSizes.radiusFull),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.sm, vertical: 2),
            child: Text(
              jlptLevel,
              style: labelStyle.copyWith(
                color: isLight ? Colors.white : AppColors.sakuraOn,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.4,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ),
        if (isLoading)
          Semantics(
            label: '하루 목표를 불러오는 중',
            child: const AppSkeletonBlock(width: 76, height: 12),
          )
        else if (goal != null)
          Text('하루 목표 $goal개', textAlign: TextAlign.center, style: labelStyle),
        if (onGoalTap != null)
          Image.asset(
            'assets/icons/figma-home-edit.png',
            width: AppSizes.iconSm,
            color: isLight ? null : labelStyle.color,
            excludeFromSemantics: true,
          ),
      ],
    );
    if (onGoalTap != null) {
      return Center(
        child: TextButton(
          onPressed: onGoalTap,
          style: TextButton.styleFrom(
            foregroundColor: labelStyle.color,
            splashFactory: NoSplash.splashFactory,
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
            minimumSize: const Size(
              AppSizes.buttonHeight,
              AppSizes.buttonHeight,
            ),
            padding: padding.add(AppSizes.pageHorizontalEdge),
          ).copyWith(
            overlayColor: HaruButtonStyles.pressOverlay(
              theme.colorScheme.onSurface,
            ),
          ),
          child: content,
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.buttonHeight),
      padding: padding.add(AppSizes.pageHorizontalEdge),
      alignment: Alignment.center,
      child: content,
    );
  }
}
