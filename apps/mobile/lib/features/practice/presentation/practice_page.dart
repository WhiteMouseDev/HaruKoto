import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/study_clock_provider.dart';
import '../../../core/providers/user_preferences_provider.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../core/theme/text_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../../shared/widgets/haru_button_styles.dart';
import '../../../shared/widgets/main_shell.dart';
import '../../home/data/models/dashboard_model.dart';
import '../../home/providers/home_provider.dart';
import '../../study/presentation/quiz_launch.dart';
import '../../study/presentation/widgets/free_quiz_selection.dart';
import '../../study/presentation/widgets/free_quiz_sheet.dart';
import '../../study/presentation/widgets/saved_quiz_section.dart';
import '../../study/providers/saved_quiz_provider.dart';

const _quizQuestionCount = 10;

enum _QuizCategory {
  vocabulary('단어', 'VOCABULARY', '단어 퀴즈를 풀면서 어휘력을 늘려봐요!', 63),
  grammar('문법', 'GRAMMAR', '문장에 쓰이는 문법을 익혀요.', 63),
  kanji('한자', 'KANJI', '한자의 뜻과 읽는 법을 확인해요.', 63),
  listening('리스닝', 'LISTENING', '일본어 음성을 듣고 알맞은 답을 골라요.', 74),
  sentenceArrange('문장배열', 'SENTENCE_ARRANGE', '단어를 배열해 문장을 완성해요.', 84);

  final String label;
  final String apiType;
  final String description;
  final double tabWidth;

  const _QuizCategory(
      this.label, this.apiType, this.description, this.tabWidth);

  bool get usesFreeQuizSheet => this == vocabulary || this == grammar;

  String? get defaultMode => this == sentenceArrange ? 'arrange' : null;
}

class PracticePage extends ConsumerStatefulWidget {
  const PracticePage({super.key, this.initialCategory});

  final String? initialCategory;

  @override
  ConsumerState<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends ConsumerState<PracticePage> {
  late _QuizCategory _selectedCategory;
  bool _openingQuiz = false;
  ({String owner, DateTime date, TodayStats today})? _todaySnapshot;

  @override
  void initState() {
    super.initState();
    _selectedCategory = _categoryFromString(widget.initialCategory);
  }

  @override
  void didUpdateWidget(covariant PracticePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != null &&
        widget.initialCategory != oldWidget.initialCategory) {
      _selectedCategory = _categoryFromString(widget.initialCategory);
    }
  }

  _QuizCategory _categoryFromString(String? category) =>
      _QuizCategory.values.firstWhere(
        (value) => value.apiType == category,
        orElse: () => _QuizCategory.vocabulary,
      );

  bool _isCurrent(String? owner) =>
      owner != null &&
      ref.read(currentAccountIdProvider) == owner &&
      ref.read(currentAccountReaderProvider)() == owner;

  void _retryToday(String? owner, DateTime date) {
    if (!mounted ||
        !_isCurrent(owner) ||
        ref.read(studyDateProvider) != date ||
        studyDateInKorea(ref.read(studyClockProvider)()) != date ||
        ref.read(dashboardProvider).isLoading) {
      return;
    }
    ref.invalidate(dashboardProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final owner = ref.watch(currentAccountIdProvider);
    final jlptLevel = ref.watch(userPreferencesProvider).jlptLevel;
    final date = ref.watch(studyDateProvider);
    final accountCurrent = owner != null && _isCurrent(owner);
    final dashboard = accountCurrent ? ref.watch(dashboardProvider) : null;
    if (accountCurrent) ref.watch(savedQuizListProvider);
    final temporaryError = isTemporaryReadFailure(dashboard?.error);
    if (!accountCurrent ||
        _todaySnapshot?.owner != owner ||
        _todaySnapshot?.date != date ||
        (dashboard?.hasError == true && !temporaryError)) {
      _todaySnapshot = null;
    }
    final today = dashboard == null || dashboard.isLoading || dashboard.hasError
        ? null
        : dashboard.asData?.value.today;
    if (owner != null && today != null) {
      _todaySnapshot = (owner: owner, date: date, today: today);
    }
    final loading = dashboard?.isLoading == true;
    final refreshFailed = !loading && temporaryError;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Semantics(
                header: true,
                child: Text(
                  '퀴즈',
                  style: HaruTypography.krTitle2.copyWith(
                    color: _practiceForeground(theme),
                  ),
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  if (!_isCurrent(owner)) return;
                  ref.invalidate(dashboardProvider);
                  await ref.read(savedQuizListProvider.notifier).refresh();
                },
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: _QuizCategoryTabs(
                          selectedCategory: _selectedCategory,
                          onChanged: (category) {
                            if (category != _selectedCategory) {
                              setState(() => _selectedCategory = category);
                            }
                          },
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                      sliver: SliverList.list(
                        children: [
                          _QuizHero(
                            category: _selectedCategory,
                            onStart: accountCurrent && !_openingQuiz
                                ? () => _startSelectedQuiz(owner, jlptLevel)
                                : null,
                          ),
                          const SizedBox(height: 40),
                          _TodayRecord(
                            today: loading || refreshFailed
                                ? _todaySnapshot?.today
                                : today,
                            loading: loading,
                            refreshFailed: refreshFailed,
                            onRetry: accountCurrent
                                ? () => _retryToday(owner, date)
                                : null,
                          ),
                          Semantics(
                            header: true,
                            child: Text(
                              '퀴즈 기록',
                              style: _practiceText(theme, 16, strong: true),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const _RecordTile(
                            icon: 'wordbook',
                            iconSize: 28,
                            label: '단어장',
                            destination: '/study/wordbook',
                          ),
                          const SizedBox(height: 8),
                          const _RecordTile(
                            icon: 'wrong',
                            label: '오답노트',
                            destination: '/study/wrong-answers',
                          ),
                          const SizedBox(height: 8),
                          const _RecordTile(
                            icon: 'studied',
                            label: '학습한 단어',
                            destination: '/study/learned-words',
                          ),
                          // The saved list can resolve empty, so let it change
                          // size after the fixed navigation tiles.
                          SavedQuizSection(
                            redesigned: true,
                            useVocabularyGradingPreference: true,
                            padding: const EdgeInsets.only(top: 20),
                            onSelectPracticeTab:
                                MainShell.tabSelectorOf(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startSelectedQuiz(String? owner, String jlptLevel) async {
    if (_openingQuiz || !_isCurrent(owner)) return;
    final category = _selectedCategory;
    final onSelectPracticeTab = MainShell.tabSelectorOf(context);
    setState(() => _openingQuiz = true);
    try {
      if (category.usesFreeQuizSheet) {
        final selection = await showModalBottomSheet<FreeQuizSelection>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          backgroundColor: Theme.of(context).brightness == Brightness.light
              ? Colors.white
              : null,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (_) => FreeQuizSheet(
            initialSelection: FreeQuizSelection(
              level: jlptLevel,
              type: category.apiType,
            ),
          ),
        );
        if (selection == null || !mounted || !_isCurrent(owner)) return;
        await openQuizPageForSession(
          context,
          quizType: selection.type,
          jlptLevel: selection.level,
          count: _quizQuestionCount,
          mode: selection.mode == 'normal' ? null : selection.mode,
          useVocabularyGradingPreference:
              selection.type == 'VOCABULARY' && selection.mode == 'normal',
          onSelectPracticeTab: onSelectPracticeTab,
        );
      } else {
        await openQuizPageForSession(
          context,
          quizType: category.apiType,
          jlptLevel: jlptLevel,
          count: _quizQuestionCount,
          mode: category.defaultMode,
          onSelectPracticeTab: onSelectPracticeTab,
        );
      }
    } finally {
      if (mounted) setState(() => _openingQuiz = false);
    }
  }
}

class _QuizCategoryTabs extends StatelessWidget {
  const _QuizCategoryTabs({
    required this.selectedCategory,
    required this.onChanged,
  });

  final _QuizCategory selectedCategory;
  final ValueChanged<_QuizCategory> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        spacing: 4,
        children: [
          for (final category in _QuizCategory.values)
            TextButton(
              key: ValueKey('practice-category-${category.apiType}'),
              style: HaruButtonStyles.pillTab(
                context,
                selected: category == selectedCategory,
                minimumWidth: category.tabWidth,
              ),
              onPressed: () => onChanged(category),
              child: Semantics(
                selected: category == selectedCategory,
                inMutuallyExclusiveGroup: true,
                child: Text(category.label),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuizHero extends StatelessWidget {
  const _QuizHero({required this.category, required this.onStart});

  static const _secondaryText = Color(0xFF505050);

  final _QuizCategory category;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final supportingText = HaruTypography.krBody3.copyWith(
      color: light ? _secondaryText : colors.onSurfaceVariant,
    );
    return AppCard.compactSurface(
      darkSurface: colors.surfaceContainerHigh,
      padding: const EdgeInsets.fromLTRB(
        AppSizes.md,
        AppSizes.md,
        AppSizes.md,
        AppSizes.md - HaruButtonStyles.compactHitInset,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: colors.surfaceContainerLowest,
                ),
                child: SizedBox.square(
                  dimension: 40,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Center(
                      child: Image.asset(
                        'assets/icons/figma-practice-hero.png',
                        width: 18,
                        height: 17,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: colors.surfaceContainerLowest,
                ),
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 59,
                    minHeight: 28,
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text('$_quizQuestionCount문제', style: supportingText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${category.label} 퀴즈 풀기',
            style: HaruTypography.krTitle3.copyWith(
              color: _practiceForeground(theme),
            ),
          ),
          const SizedBox(height: 4),
          Text(category.description, style: supportingText),
          const SizedBox(height: 12 - HaruButtonStyles.compactHitInset),
          FilledButton(
            key: const ValueKey('practice-start-quiz'),
            onPressed: onStart,
            style: HaruButtonStyles.primary(context),
            child: const Text('퀴즈 풀기', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _TodayRecord extends StatelessWidget {
  const _TodayRecord({
    required this.today,
    required this.loading,
    required this.refreshFailed,
    required this.onRetry,
  });

  final TodayStats? today;
  final bool loading;
  final bool refreshFailed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final total = today?.totalAnswers;
    final correct = today?.correctAnswers;
    final counts =
        total != null && correct != null && total >= correct && correct >= 0
            ? (total: total, correct: correct, wrong: total - correct)
            : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            '오늘의 기록',
            style: _practiceText(theme, 16, strong: true),
          ),
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color:
                  light ? AppColors.redesignOutline : theme.colorScheme.outline,
            ),
            borderRadius: BorderRadius.circular(12),
            color: theme.colorScheme.surfaceContainerLowest,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            child: counts != null || loading
                ? Semantics(
                    container: true,
                    liveRegion: counts == null,
                    label:
                        counts == null ? '오늘의 기록 불러오는 중' : '오늘 완료한 전체 유형의 퀴즈',
                    excludeSemantics: counts == null,
                    child: Row(
                      children: [
                        Expanded(
                          child: _RecordMetric(
                            label: '오늘 푼 퀴즈',
                            semanticsLabel: '푼 문제',
                            count: counts?.total,
                            emphasized: true,
                          ),
                        ),
                        Expanded(
                          child: _RecordMetric(
                              label: '정답', count: counts?.correct),
                        ),
                        Expanded(
                          child:
                              _RecordMetric(label: '오답', count: counts?.wrong),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      Text(
                        '오늘의 기록을 확인하지 못했어요',
                        style: _practiceText(theme, 13, muted: true),
                        textAlign: TextAlign.center,
                      ),
                      if (onRetry != null)
                        TextButton(
                          key: const ValueKey('practice-today-retry'),
                          onPressed: onRetry,
                          child: const Text('다시 확인'),
                        ),
                    ],
                  ),
          ),
        ),
        if (refreshFailed && counts != null && onRetry != null)
          Align(
            alignment: Alignment.centerRight,
            child: Semantics(
              liveRegion: true,
              child: TextButton.icon(
                key: const ValueKey('practice-today-retry'),
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                ),
                icon: const Icon(Icons.error_outline, size: 18),
                label:
                    const Text('다시 확인', semanticsLabel: '오늘의 기록 갱신 실패. 다시 확인'),
              ),
            ),
          )
        else
          const SizedBox(height: 40),
      ],
    );
  }
}

class _RecordMetric extends StatelessWidget {
  const _RecordMetric({
    required this.label,
    required this.count,
    this.semanticsLabel,
    this.emphasized = false,
  });

  final String label;
  final int? count;
  final String? semanticsLabel;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.brightness == Brightness.light
        ? AppColors.brandPink
        : AppColors.sakuraContainer;
    final countStyle = _practiceText(theme, 18, strong: true).copyWith(
      color: emphasized ? accent : null,
    );
    return Semantics(
      container: true,
      label: count == null ? null : '${semanticsLabel ?? label} $count개',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(
          children: [
            if (count == null)
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(18) * 1.4,
                child: const Center(
                  child: AppSkeletonBlock(width: 36, height: 12),
                ),
              )
            else
              Text.rich(
                TextSpan(
                  text: '$count',
                  children: [
                    TextSpan(
                      text: '개',
                      style: _practiceText(theme, 13, height: 1.5),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: countStyle,
              ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style:
                  _practiceText(theme, 12, height: 1.5, muted: true).copyWith(
                color: theme.brightness == Brightness.light
                    ? const Color(0xFF767676)
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    required this.icon,
    required this.label,
    required this.destination,
    this.iconSize = 32,
  });

  final String icon;
  final String label;
  final String destination;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return Material(
      color: theme.colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: light ? AppColors.redesignOutline : theme.colorScheme.outline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(destination),
        splashFactory: NoSplash.splashFactory,
        overlayColor: HaruButtonStyles.pressOverlay(
          _practiceForeground(theme),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 21.5, 10),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 34,
                  child: Center(
                    child: Image.asset(
                      'assets/icons/figma-practice-$icon.png',
                      width: iconSize,
                      height: iconSize,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    style: _practiceText(theme, 14, height: 1.5)
                        .copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(width: 8),
                Image.asset(
                  'assets/icons/figma-home-arrow.png',
                  width: 6.25,
                  height: 11,
                  color: light
                      ? const Color(0xFF81818D)
                      : theme.colorScheme.onSurfaceVariant,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

TextStyle _practiceText(
  ThemeData theme,
  double size, {
  bool strong = false,
  bool muted = false,
  double height = 1.4,
}) {
  final light = theme.brightness == Brightness.light;
  return TextStyle(
    fontFamily: redesignFontFamily,
    fontSize: size,
    fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
    height: height,
    letterSpacing: -size * 0.025,
    color: muted
        ? light
            ? AppColors.redesignMutedForeground
            : theme.colorScheme.onSurfaceVariant
        : _practiceForeground(theme),
  );
}

Color _practiceForeground(ThemeData theme) =>
    theme.brightness == Brightness.light
        ? AppColors.redesignForeground
        : theme.colorScheme.onSurface;
