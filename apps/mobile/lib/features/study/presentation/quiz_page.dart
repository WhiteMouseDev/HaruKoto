import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/colors.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/device_settings_provider.dart';
import '../../../core/settings/device_settings.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../shared/widgets/haru_button_styles.dart';
import '../providers/quiz_progress_refresh_provider.dart';
import '../providers/quiz_runtime_coordinators.dart';
import '../providers/quiz_session_provider.dart';
import 'quiz_launch.dart';
import 'quiz_result_page.dart';
import 'widgets/quiz_page_content.dart';
import 'widgets/quiz_saving_overlay.dart';

/// No-transition route for quiz pages (avoids distracting slide animation).
Route<T> quizRoute<T>(Widget child) => PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => child,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    );

class QuizPage extends ConsumerStatefulWidget {
  final String quizType;
  final String jlptLevel;
  final int count;
  final String? mode;
  final String? resumeSessionId;
  final String? stageId;
  final String? sourceSessionId;
  final bool useVocabularyGradingPreference;
  final ValueChanged<int>? onSelectPracticeTab;

  const QuizPage({
    super.key,
    this.quizType = 'VOCABULARY',
    this.jlptLevel = 'N5',
    this.count = 10,
    this.mode,
    this.resumeSessionId,
    this.stageId,
    this.sourceSessionId,
    this.useVocabularyGradingPreference = false,
    this.onSelectPracticeTab,
  });

  @override
  ConsumerState<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends ConsumerState<QuizPage>
    with WidgetsBindingObserver {
  bool _foreground = true;
  bool _requestingExit = false;
  bool _savingOnExit = false;
  ProviderContainer? _container;
  late final QuizTimerCoordinator _timerCoordinator;
  late final QuizFeedbackPlayer _feedbackPlayer;
  late final QuizInteractionCoordinator _interactionCoordinator;
  late final QuizSessionLifecycleCoordinator _lifecycleCoordinator;
  late final QuizCompletionCoordinator _completionCoordinator;
  late final QuizExitCoordinator _exitCoordinator;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _timerCoordinator = QuizTimerCoordinator();
    _feedbackPlayer = QuizFeedbackPlayer.defaultServices();
    _interactionCoordinator = QuizInteractionCoordinator(
      timerCoordinator: _timerCoordinator,
      feedbackPlayer: _feedbackPlayer,
    );
    _lifecycleCoordinator = QuizSessionLifecycleCoordinator(
      timerCoordinator: _timerCoordinator,
    );
    _completionCoordinator = QuizCompletionCoordinator(
      timerCoordinator: _timerCoordinator,
      feedbackPlayer: _feedbackPlayer,
    );
    _exitCoordinator = const QuizExitCoordinator();
    Future(_initializeQuiz);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final container = _container;
    _lifecycleCoordinator.dispose(
      invalidateSession: () => container?.invalidate(quizSessionProvider),
    );
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _timerCoordinator.stop();
    } else if (mounted) {
      _restartTimerIfNeeded(resetElapsed: false);
    }
  }

  Future<void> _initializeQuiz() async {
    await _lifecycleCoordinator.initialize(
      request: QuizSessionRequest(
        quizType: widget.quizType,
        jlptLevel: widget.jlptLevel,
        count: widget.count,
        mode: widget.mode,
        resumeSessionId: widget.resumeSessionId,
        stageId: widget.stageId,
        sourceSessionId: widget.sourceSessionId,
      ),
      initializeSession: ref.read(quizSessionProvider.notifier).initialize,
      isActive: () => mounted,
      onInitialized: _restartTimerIfNeeded,
    );
  }

  void _restartTimerIfNeeded({bool resetElapsed = true}) {
    if (!_foreground) return;
    final notifier = ref.read(quizSessionProvider.notifier);
    final session = ref.read(quizSessionProvider);
    _timerCoordinator.restartIfNeeded(
      session: session,
      resetTimer: notifier.resetTimer,
      incrementTimer: notifier.incrementTimer,
      resetElapsed: resetElapsed,
    );
  }

  void _handleAnswer(String optionId) {
    final notifier = ref.read(quizSessionProvider.notifier);
    final session = ref.read(quizSessionProvider);
    _interactionCoordinator.answer(
      optionId: optionId,
      session: session,
      fallbackQuizType: widget.quizType,
      answerCurrentQuestion: notifier.answerCurrentQuestion,
      readSession: () => ref.read(quizSessionProvider),
    );
  }

  void _handleNext() {
    final session = ref.read(quizSessionProvider);
    if (!session.answered || session.completing) return;
    final notifier = ref.read(quizSessionProvider.notifier);
    _interactionCoordinator.next(
      session: session,
      advanceToNextQuestion: notifier.advanceToNextQuestion,
      restartTimer: _restartTimerIfNeeded,
      completeQuiz: () {
        unawaited(_completeQuiz());
      },
    );
  }

  Future<void> _completeQuiz() async {
    await _completionCoordinator.complete(
      completeQuiz: ref.read(quizSessionProvider.notifier).completeQuiz,
      readSession: () => ref.read(quizSessionProvider),
      isActive: () => mounted,
      navigateToResult: _openQuizResult,
      onError: _showCompletionError,
      fallbackQuizType: widget.quizType,
      jlptLevel: widget.jlptLevel,
      stageId: widget.stageId,
    );
  }

  void _openQuizResult(QuizCompletionDestination destination) {
    final session = ref.read(quizSessionProvider);
    final retryRequest = session.isSpecialMode
        ? QuizLaunchRequest(
            quizType: widget.quizType,
            jlptLevel: destination.jlptLevel,
            count: widget.resumeSessionId == null
                ? widget.count
                : destination.result.totalQuestions,
            mode: session.resolvedMode,
            stageId: widget.stageId,
            onSelectPracticeTab: widget.onSelectPracticeTab,
          )
        : null;
    unawaited(Navigator.of(context, rootNavigator: true).pushReplacement(
      quizRoute(QuizResultPage(
        result: destination.result,
        quizType: destination.quizType,
        jlptLevel: destination.jlptLevel,
        sessionId: destination.sessionId,
        arrangeQuestions: session.resolvedMode == 'arrange'
            ? List.unmodifiable(session.questions)
            : const [],
        useVocabularyGradingPreference: _usesVocabularyGradingPreference(
          session,
        ),
        allowWrongAnswerActions: retryRequest == null,
        retryLauncher: retryRequest == null
            ? null
            : (context) =>
                openQuizPage(context, request: retryRequest, replace: true),
        returnToPreviousResult: widget.sourceSessionId != null,
      )),
    ));
  }

  void _showCompletionError(Object error) {
    debugPrint('Failed to complete quiz: $error');
  }

  Future<void> _requestPop({int? tabIndex}) async {
    if (_requestingExit || ref.read(quizSessionProvider).completing) return;
    final route = ModalRoute.of(context);
    var savedAnswers = false;
    _requestingExit = true;
    try {
      await _exitCoordinator.requestExit(
        confirmExit: () async {
          if (!await _confirmExit() || !mounted) return false;
          setState(() => _savingOnExit = true);
          try {
            savedAnswers = await ref
                .read(quizSessionProvider.notifier)
                .flushPendingAnswers();
            return true;
          } on ApiException catch (error) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(error.userMessage)),
              );
            }
            return false;
          } finally {
            if (mounted) setState(() => _savingOnExit = false);
          }
        },
        isActive: () =>
            mounted &&
            (route?.isCurrent ?? true) &&
            !ref.read(quizSessionProvider).completing,
        exit: () {
          if (savedAnswers) {
            ref.read(quizProgressRefreshProvider).afterSavingAnswers();
          }
          final selectPracticeTab = widget.onSelectPracticeTab;
          Navigator.of(context).pop();
          if (tabIndex != null) selectPracticeTab?.call(tabIndex);
        },
      );
    } finally {
      _requestingExit = false;
    }
  }

  Future<bool> _confirmExit() async {
    final shouldPop = await showDialog<bool>(
      context: context,
      builder: (_) => const _QuizExitDialog(),
    );
    return shouldPop ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(quizSessionProvider);
    final showPracticeTabs =
        widget.onSelectPracticeTab != null && session.resolvedMode == 'arrange';
    final content = QuizPageContent(
      bottomNavigationBar: showPracticeTabs
          ? BottomNav(
              currentIndex: 2,
              onTap: (index) {
                if (index != 2) unawaited(_requestPop(tabIndex: index));
              },
            )
          : null,
      session: session,
      quizType: widget.quizType,
      jlptLevel: widget.jlptLevel,
      confirmVocabularyAnswer: !_usesVocabularyGradingPreference(session) ||
          ref.watch(
                deviceSettingsProvider.select(
                  (settings) => settings.vocabularyQuizGradingMode,
                ),
              ) ==
              VocabularyQuizGradingMode.confirm,
      onBackRequested: () {
        unawaited(_requestPop());
      },
      onExit: () => Navigator.of(context).pop(),
      exitLabel: widget.sourceSessionId != null ? '결과로 돌아가기' : '돌아가기',
      // Starting a new quiz is not idempotent: a lost start response must not
      // automatically complete that session and create another on retry.
      onRetryLoad:
          widget.resumeSessionId == null && widget.sourceSessionId == null
              ? null
              : () => unawaited(_initializeQuiz()),
      onAnswer: _handleAnswer,
      onNext: _handleNext,
      onComplete: () {
        unawaited(_completeQuiz());
      },
      onSubmitSpecialAnswer: _submitSpecialAnswer,
    );

    if (session.loading || session.questions.isEmpty) {
      return content;
    }

    return _buildPopScope(
      child: Stack(
        children: [
          ExcludeSemantics(excluding: _savingOnExit, child: content),
          if (_savingOnExit)
            const Positioned.fill(
              child: QuizSavingOverlay(barrierColor: Colors.black26),
            ),
        ],
      ),
    );
  }

  bool _usesVocabularyGradingPreference(QuizSessionState session) =>
      widget.useVocabularyGradingPreference &&
      session.effectiveQuizType(widget.quizType) == 'VOCABULARY' &&
      (session.resolvedMode == null || session.resolvedMode == 'normal');

  void _submitSpecialAnswer(
    String qId,
    bool isCorrect,
    String questionType, {
    String? optionId,
  }) {
    _interactionCoordinator.submitSpecialAnswer(
      questionId: qId,
      isCorrect: isCorrect,
      questionType: questionType,
      optionId: optionId,
      submitSpecialAnswer:
          ref.read(quizSessionProvider.notifier).submitSpecialAnswer,
    );
  }

  Widget _buildPopScope({required Widget child}) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _requestPop();
        }
      },
      child: child,
    );
  }
}

class _QuizExitDialog extends StatelessWidget {
  const _QuizExitDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppColors.redesignForeground : colors.onSurface;
    return Dialog(
      constraints: const BoxConstraints(maxWidth: 335),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      backgroundColor: light ? Colors.white : colors.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                '퀴즈를 종료할까요?',
                textAlign: TextAlign.center,
                style: HaruTypography.krTitle2.copyWith(color: ink),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '저장된 답안부터 이어서 학습할 수 있어요.\n'
              '저장하지 못한 답안은 다시 풀어야 해요.',
              textAlign: TextAlign.center,
              style: HaruTypography.krBody3.copyWith(
                color:
                    light ? const Color(0xFF505050) : colors.onSurfaceVariant,
                fontSize: 14,
                letterSpacing: -0.35,
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final exit = OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    side: BorderSide(
                      color: light ? AppColors.redesignOutline : colors.outline,
                    ),
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
                    shape: const StadiumBorder(),
                    textStyle: HaruTypography.krRegularButton,
                  ),
                  child: const Text('종료', textAlign: TextAlign.center),
                );
                final cancel = FilledButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  style: HaruButtonStyles.primary(
                    context,
                    size: HaruButtonSize.regular,
                  ),
                  child: const Text('취소', textAlign: TextAlign.center),
                );
                final buttonFontSize = MediaQuery.textScalerOf(context)
                    .scale(HaruTypography.krRegularButton.fontSize!);
                const gap = 8.0;
                final halfWidth = (constraints.maxWidth - gap) / 2;
                // Leave room for two Hangul glyphs and the button's padding.
                if (halfWidth < buttonFontSize * 2 + 40) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [exit, const SizedBox(height: gap), cancel],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: exit),
                    const SizedBox(width: gap),
                    Expanded(child: cancel),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
