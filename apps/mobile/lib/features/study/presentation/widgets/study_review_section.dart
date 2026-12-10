import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/auth/current_account_provider.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/providers/study_clock_provider.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/app_skeleton.dart';
import '../../../../shared/widgets/haru_button_styles.dart';
import '../../data/models/review_summary_model.dart';
import '../../providers/lesson_pilot_telemetry_provider.dart';
import '../../providers/study_provider.dart';
import '../quiz_launch.dart';
import '../study_map_colors.dart';
import 'lesson_read_status.dart';

/// Review reads fail independently of the curriculum. A category action always
/// names the batch it opens; the combined due count is never a mixed quiz.
class StudyReviewSection extends ConsumerStatefulWidget {
  const StudyReviewSection({
    super.key,
    required this.jlptLevel,
    required this.isLevelCurrent,
    required this.mapEnabled,
    this.redesigned = false,
    this.gapAfter = 0,
    this.routeBuilder = buildQuizPageRoute,
  });

  final String jlptLevel;
  final bool Function() isLevelCurrent;
  final bool mapEnabled;
  final bool redesigned;
  final double gapAfter;
  final QuizRouteBuilder routeBuilder;

  @override
  ConsumerState<StudyReviewSection> createState() => _StudyReviewSectionState();
}

class _StudyReviewSectionState extends ConsumerState<StudyReviewSection> {
  static const _secondaryText = Color(0xFF505050);

  bool _opening = false;
  ({
    String owner,
    String level,
    DateTime date,
    ReviewSummaryModel data
  })? _summarySnapshot;

  bool _isCurrent(String? owner) =>
      mounted &&
      owner != null &&
      ref.read(currentAccountIdProvider) == owner &&
      ref.read(currentAccountReaderProvider)() == owner;

  bool _scopeCurrent(String? owner, String level, DateTime date) =>
      _isCurrent(owner) &&
      widget.jlptLevel == level &&
      widget.isLevelCurrent() &&
      ref.read(studyDateProvider) == date &&
      studyDateInKorea(ref.read(studyClockProvider)()) == date;

  void _retry(String? owner, String level, DateTime date) {
    if (!_scopeCurrent(owner, level, date) ||
        ref.read(reviewSummaryProvider(level)).isLoading) {
      return;
    }
    ref.invalidate(reviewSummaryProvider(level));
  }

  Future<void> _openReview({
    required String? owner,
    required String level,
    required DateTime date,
    required ReviewSummaryModel summary,
    required String quizType,
    required int due,
  }) async {
    if (_opening || due <= 0 || !_scopeCurrent(owner, level, date)) {
      return;
    }
    final current = ref.read(reviewSummaryProvider(level));
    if (current.isLoading || current.hasError || current.value != summary) {
      return;
    }
    setState(() => _opening = true);
    try {
      ref.read(lessonPilotTelemetryProvider).trackReviewCtaClicked(
            jlptLevel: level,
            totalDue: summary.totalDue,
            wordDue: summary.wordDue,
            grammarDue: summary.grammarDue,
            quizType: quizType,
          );
      await openQuizPage(
        context,
        request: QuizLaunchRequest(
          quizType: quizType,
          // Match the review summary's N5 content mapping; retain the selected
          // level for cache and return guards.
          jlptLevel: level == 'ABSOLUTE_ZERO' ? 'N5' : level,
          count: math.min(due, 10),
          mode: 'review',
        ),
        routeBuilder: widget.routeBuilder,
      );
    } finally {
      if (mounted) {
        setState(() => _opening = false);
        if (_scopeCurrent(owner, level, date)) {
          ref.invalidate(reviewSummaryProvider(level));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.jlptLevel;
    final owner = ref.watch(currentAccountIdProvider);
    final date = ref.watch(studyDateProvider);
    final review = ref.watch(reviewSummaryProvider(level));
    final accountCurrent = _isCurrent(owner);
    final fresh = accountCurrent && !review.isLoading && !review.hasError
        ? review.asData?.value
        : null;
    if (owner != null && fresh != null) {
      _summarySnapshot = (owner: owner, level: level, date: date, data: fresh);
    } else if (!accountCurrent ||
        _summarySnapshot?.owner != owner ||
        _summarySnapshot?.level != level ||
        _summarySnapshot?.date != date ||
        (review.hasError && !isTemporaryReadFailure(review.error))) {
      _summarySnapshot = null;
    }
    final summary = _summarySnapshot?.data;
    if (summary == null && (!accountCurrent || review.isLoading)) {
      if (widget.redesigned) {
        return Semantics(
          label: '복습 현황 불러오는 중',
          child: ExcludeSemantics(
            child: _panel(
                context,
                const [
                  AppSkeletonBlock(width: 128, height: 20),
                  SizedBox(height: 8),
                  AppSkeletonBlock(width: 205, height: 13),
                  SizedBox(height: 17),
                  SizedBox(
                    width: double.infinity,
                    child: AppSkeletonBlock(height: 42, radius: 24),
                  ),
                ],
                loading: true),
          ),
        );
      }
      return _panel(context, const [
        Text('복습 현황을 불러오고 있어요.'),
        SizedBox(height: 12),
        LinearProgressIndicator(semanticsLabel: '복습 현황 불러오는 중'),
      ]);
    }
    if (summary == null) {
      final error = review.error;
      final message = error is DioException
          ? ApiException.fromDioException(error).userMessage
          : error is ApiException
              ? error.userMessage
              : const ApiException(message: '잠시 후 다시 시도해 주세요.').userMessage;
      return _panel(context, [
        const Text('복습 현황을 확인하지 못했어요.'),
        const SizedBox(height: 6),
        Text(message, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        const Text('레슨 학습은 계속할 수 있어요.'),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('review-summary-retry'),
          onPressed: () => _retry(owner, level, date),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            foregroundColor: _accent(context),
          ),
          icon: const Icon(LucideIcons.refreshCw, size: 18),
          label: const Text('다시 확인', semanticsLabel: '복습 현황 다시 확인'),
        ),
      ]);
    }
    final retry = review.hasError && !review.isLoading
        ? () => _retry(owner, level, date)
        : null;
    if (summary.wordDue <= 0 && summary.grammarDue <= 0) {
      return _panel(
          context,
          [
            Text('지금 복습할 표현이 없어요',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text('새 레슨을 배우거나 다음 복습 시간에 다시 만나요.'),
          ],
          onRetryRefresh: retry);
    }
    final breakdown = '단어 ${summary.wordDue}개 · 문법 ${summary.grammarDue}개';
    final hasBoth = summary.wordDue > 0 && summary.grammarDue > 0;
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final actions = [
      if (summary.wordDue > 0)
        _categoryButton(context,
            owner: owner,
            date: date,
            summary: summary,
            label: '단어',
            quizType: 'VOCABULARY',
            due: summary.wordDue,
            verifiable: fresh != null),
      if (summary.grammarDue > 0)
        _categoryButton(context,
            owner: owner,
            date: date,
            summary: summary,
            label: '문법',
            quizType: 'GRAMMAR',
            due: summary.grammarDue,
            verifiable: fresh != null),
    ];
    return _panel(
        context,
        [
          if (widget.redesigned) ...[
            Semantics(
              header: true,
              child: Text('오늘 복습할 표현',
                  style: HaruTypography.krTitle3.copyWith(
                    color: light
                        ? AppColors.redesignForeground
                        : theme.colorScheme.onSurface,
                  )),
            ),
            const SizedBox(height: 4),
            Transform.translate(
              offset: const Offset(0, 1),
              child: Text(
                hasBoth ? '복습할 유형을 골라보세요.' : '학습한 내용을 복습하고, 실력을 키워봐요!',
                style: HaruTypography.krBody3.copyWith(
                  color: light
                      ? _secondaryText
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(
              height: AppSizes.md - HaruButtonStyles.compactHitInset,
            ),
          ] else ...[
            Text('복습할 표현 ${summary.totalDue}개',
                style: theme.textTheme.headlineSmall?.copyWith(
                    fontSize: 24, fontWeight: FontWeight.w800, height: 1.3)),
            const SizedBox(height: 6),
            Text(breakdown),
            const SizedBox(height: 6),
            const Text('단어와 문법을 골라 한 번에 최대 10개씩 복습해요.'),
            const SizedBox(height: 16),
          ],
          if (widget.redesigned && hasBoth)
            LayoutBuilder(builder: (context, constraints) {
              if (constraints.maxWidth >= 286 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 16) {
                return Row(children: [
                  Expanded(child: actions.first),
                  const SizedBox(width: 8),
                  Expanded(child: actions.last),
                ]);
              }
              return Column(children: [
                actions.first,
                const SizedBox(height: 8),
                actions.last,
              ]);
            })
          else ...[
            actions.first,
            if (hasBoth) ...[const SizedBox(height: 10), actions.last],
          ],
        ],
        breakdown: widget.redesigned ? breakdown : null,
        onRetryRefresh: retry);
  }

  Color _accent(BuildContext context) => widget.mapEnabled
      ? StudyMapColors.accent(Theme.of(context).brightness)
      : AppColors.primaryStrong;

  Widget _categoryButton(BuildContext context,
      {required String? owner,
      required DateTime date,
      required ReviewSummaryModel summary,
      required String label,
      required String quizType,
      required int due,
      required bool verifiable}) {
    final batch = math.min(due, 10);
    final level = widget.jlptLevel;
    final brightness = Theme.of(context).brightness;
    final buttonLabel = widget.redesigned
        ? summary.wordDue > 0 && summary.grammarDue > 0
            ? '$label 복습'
            : '복습 시작'
        : '$label 최대 $batch개 복습';
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: ValueKey('review-category-$quizType'),
        onPressed: _opening || !verifiable
            ? null
            : () => unawaited(_openReview(
                owner: owner,
                level: level,
                date: date,
                summary: summary,
                quizType: quizType,
                due: due)),
        style: widget.redesigned
            ? HaruButtonStyles.primary(context)
            : FilledButton.styleFrom(
                backgroundColor: widget.mapEnabled
                    ? StudyMapColors.button(brightness)
                    : AppColors.sakuraContainer,
                foregroundColor: _accent(context),
                minimumSize: const Size.fromHeight(48),
                tapTargetSize: MaterialTapTargetSize.padded,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
        child: Text(buttonLabel,
            semanticsLabel: '$label 복습, 남은 $due개 중 최대 $batch개',
            textAlign: TextAlign.center),
      ),
    );
  }

  Widget _panel(BuildContext context, List<Widget> children,
      {String? breakdown, bool loading = false, VoidCallback? onRetryRefresh}) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final header = widget.redesigned
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Image.asset('assets/icons/figma-study-review.png',
                  width: 40, height: 40, excludeFromSemantics: true),
              if (loading)
                const AppSkeletonBlock(width: 128, height: 27, radius: 20),
              if (breakdown != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: light ? Colors.white : theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppSizes.radiusFull),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Transform.translate(
                      offset: const Offset(0, 1),
                      child: Text(
                        breakdown,
                        style: HaruTypography.krBody3.copyWith(
                          letterSpacing: -0.24,
                          color: light
                              ? _secondaryText
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          )
        : Row(children: [
            Icon(LucideIcons.rotateCcw, size: 20, color: _accent(context)),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                header: true,
                child: Text('오늘의 복습', style: theme.textTheme.titleSmall),
              ),
            ),
          ]);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: double.infinity, child: header),
        const SizedBox(height: 12),
        ...children,
      ],
    );
    final panel = widget.redesigned
        ? AppCard.compactSurface(
            darkSurface: theme.colorScheme.surfaceContainerLow,
            padding: EdgeInsets.fromLTRB(
              AppSizes.md,
              AppSizes.md,
              AppSizes.md,
              breakdown == null
                  ? AppSizes.md
                  : AppSizes.md - HaruButtonStyles.compactHitInset,
            ),
            child: content,
          )
        : Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: light
                  ? AppColors.cardWarm
                  : theme.colorScheme.surfaceContainerLow,
              border: Border.all(
                color:
                    light ? AppColors.lightBorder : theme.colorScheme.outline,
              ),
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: content,
          );
    final wrapped = Semantics(
      container: true,
      liveRegion: true,
      child: widget.redesigned
          ? ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 191),
              child: panel,
            )
          : panel,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        wrapped,
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.gapAfter),
          child: onRetryRefresh == null
              ? const SizedBox.shrink()
              : StudyRefreshRetry(
                  key: const ValueKey('study-review-refresh-retry'),
                  label: '복습 갱신 실패 · 다시 확인',
                  onRetry: onRetryRefresh,
                ),
        ),
      ],
    );
  }
}
