import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/widgets/app_error_retry.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../domain/kana_card_progress.dart';
import '../providers/kana_card_progress_provider.dart';
import '../data/models/kana_character_model.dart';
import '../data/models/kana_stage_model.dart';
import '../providers/kana_provider.dart';
import '../providers/kana_completion_service.dart';
import 'widgets/stage_intro.dart';
import 'widgets/stage_practice.dart';
import 'widgets/stage_quiz.dart';
import 'widgets/stage_review.dart';
import 'widgets/stage_complete.dart';
import 'widgets/kana_save_status.dart';

enum _Phase { intro, practice, quiz, review, complete }

class KanaStagePage extends ConsumerStatefulWidget {
  final String type;
  final int stageNumber;

  const KanaStagePage({
    super.key,
    required this.type,
    required this.stageNumber,
  });

  @override
  ConsumerState<KanaStagePage> createState() => _KanaStagePageState();
}

class _KanaStagePageState extends ConsumerState<KanaStagePage> {
  _Phase _phase = _Phase.intro;
  late final String? _owner;
  ({
    String type,
    int number,
    KanaStageModel stage,
    List<KanaCharacterModel> characters,
  })? _verifiedStage;
  bool _startingQuiz = false;
  String? _startError;
  bool _savingAnswer = false;
  String? _answerError;
  bool _completing = false;
  String? _completionError;
  bool _completionMayBeReplay = false;
  String? _quizStageId;
  CompleteQuizResponse? _quizCompletion;
  Timer? _advanceTimer;
  KanaCardContent? _activeCardContent;
  int _reviewIndex = 0;

  List<QuizQuestion> _quizQuestions = [];
  String? _quizSessionId;
  int _quizCurrentIndex = 0;
  String? _quizSelectedOption;
  bool _quizShowFeedback = false;
  final List<_QuizAnswer> _quizAnswers = [];

  int _quizCorrect = 0;
  int _quizTotal = 0;
  int _xpEarned = 0;
  List<KanaCharacterModel> _reviewCharacters = [];

  String get kanaType => widget.type == 'katakana' ? 'KATAKANA' : 'HIRAGANA';

  @override
  void initState() {
    super.initState();
    _owner = ref.read(currentAccountReaderProvider)();
  }

  bool get _isCurrent =>
      mounted &&
      _owner != null &&
      ref.read(currentAccountReaderProvider)() == _owner &&
      ref.read(currentAccountIdProvider) == _owner;

  @override
  void dispose() {
    _advanceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(currentAccountIdProvider);
    if (!_isCurrent) {
      _verifiedStage = null;
      _activeCardContent = null;
      return _stageStatus(const Center(
        child: Text('학습 계정이 변경되었어요. 학습 화면에서 다시 시작해 주세요.',
            textAlign: TextAlign.center),
      ));
    }
    final stagesAsync = ref.watch(kanaStagesProvider(kanaType));
    final charsAsync = ref.watch(kanaCharactersProvider(kanaType));
    final theme = Theme.of(context);

    final loading = stagesAsync.isLoading || charsAsync.isLoading;
    final failed = stagesAsync.hasError || charsAsync.hasError;
    final hardFailure = [stagesAsync.error, charsAsync.error]
        .whereType<Object>()
        .any((error) => !isTemporaryReadFailure(error));
    if (_verifiedStage?.type != kanaType ||
        _verifiedStage?.number != widget.stageNumber ||
        hardFailure) {
      _verifiedStage = null;
    }

    if (!loading && !failed) {
      final stage = stagesAsync.requireValue
          .where((item) => item.stageNumber == widget.stageNumber)
          .firstOrNull;
      if (stage == null) {
        _verifiedStage = null;
        _activeCardContent = null;
        return _stageStatus(const Center(child: Text('존재하지 않는 단계입니다.')));
      }
      final stageChars = charsAsync.requireValue
          .where((character) => stage.characters.contains(character.character))
          .toList();
      if (stageChars.isEmpty) {
        _verifiedStage = null;
        _activeCardContent = null;
        return _stageStatus(const Center(child: Text('이 단계에 표시할 문자가 없어요.')));
      }
      _verifiedStage = (
        type: kanaType,
        number: widget.stageNumber,
        stage: stage,
        characters: stageChars,
      );
    }

    final data = _verifiedStage;
    if (data == null) {
      _activeCardContent = null;
      return _stageStatus(failed && !loading
          ? AppErrorRetry(
              message: '학습 자료를 불러오지 못했어요.',
              onRetry: _retryStageReads,
            )
          : Semantics(
              label: '학습 자료를 불러오는 중',
              child: const Padding(
                padding: EdgeInsets.all(AppSizes.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppSkeletonBlock(width: 180, height: 28),
                    ),
                    SizedBox(height: AppSizes.md),
                    Expanded(child: AppSkeletonBlock()),
                  ],
                ),
              ),
            ));
    }
    final stage = data.stage;
    final stageChars = data.characters;
    final content = KanaCardContent.fromStage(_owner!, stage, stageChars);
    _activeCardContent = content;
    final cards = ref.watch(kanaCardProgressProvider(content));
    final pendingLabel = switch (_phase) {
      _Phase.intro || _Phase.practice when cards.busy => '문자 학습을 저장하고 있어요',
      _Phase.quiz when _savingAnswer => '답안을 저장하고 있어요',
      _Phase.quiz when _completing => '학습 결과를 저장하고 있어요',
      _ => null,
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.md),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(LucideIcons.arrowLeft, size: 20),
                    onPressed: () => context.pop(),
                    visualDensity: VisualDensity.compact,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Stage ${widget.stageNumber}: ${stage.title}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          stage.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: pendingLabel != null
                        ? Center(
                            heightFactor: 1,
                            child: KanaSaveIndicator(label: pendingLabel),
                          )
                        : failed && !loading
                            ? IconButton(
                                tooltip: '학습 자료 갱신 실패. 다시 불러오기',
                                visualDensity: VisualDensity.compact,
                                onPressed: _retryStageReads,
                                icon:
                                    const Icon(LucideIcons.rotateCw, size: 18),
                              )
                            : null,
                  ),
                ],
              ),
              const SizedBox(height: AppSizes.md),
              Expanded(
                child: _buildPhaseContent(
                    context, stage, stageChars, theme, content, cards),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stageStatus(Widget body) => Scaffold(
        appBar: AppBar(title: Text('Stage ${widget.stageNumber}')),
        body: SafeArea(child: body),
      );

  void _retryStageReads() {
    if (!_isCurrent) return;
    final stages = kanaStagesProvider(kanaType);
    final characters = kanaCharactersProvider(kanaType);
    if (ref.read(stages).hasError) ref.invalidate(stages);
    if (ref.read(characters).hasError) ref.invalidate(characters);
  }

  Widget _buildPhaseContent(
    BuildContext context,
    KanaStageModel stage,
    List<KanaCharacterModel> stageChars,
    ThemeData theme,
    KanaCardContent content,
    KanaCardProgressState cards,
  ) {
    switch (_phase) {
      case _Phase.intro:
      case _Phase.practice:
        return _buildCards(content, cards, stageChars);
      case _Phase.quiz:
        return SingleChildScrollView(
            child: Column(children: [
          if (_quizSessionId == null)
            KanaSaveStatus(
              key: const ValueKey('kana-start-status'),
              label: _startingQuiz ? '퀴즈를 준비하고 있어요' : '퀴즈를 시작하지 못했어요',
              error: _startError,
              onRetry: _startingQuiz ? null : _startQuiz,
              retryLabel: '퀴즈 시작 다시 시도',
            )
          else ...[
            StageQuiz(
              question: _quizQuestions[_quizCurrentIndex],
              currentIndex: _quizCurrentIndex,
              totalCount: _quizQuestions.length,
              selectedOption: _quizSelectedOption,
              showFeedback: _quizShowFeedback,
              locked: _quizSelectedOption != null ||
                  _completing ||
                  _completionError != null,
              onSelect: (optionId) => _handleQuizSelect(optionId),
            ),
            if (_answerError != null)
              KanaSaveStatus(
                key: const ValueKey('kana-answer-status'),
                label: '답안을 저장하지 못했어요',
                error: _answerError,
                onRetry: _saveAnswer,
                retryLabel: '답안 저장 다시 시도',
              ),
            if (_completionError != null)
              KanaSaveStatus(
                key: const ValueKey('kana-completion-status'),
                label: '학습 결과를 저장하지 못했어요',
                error: _completionError,
                onRetry: _handleQuizComplete,
                retryLabel:
                    _quizCompletion == null ? '결과 저장 다시 시도' : '단계 저장 다시 시도',
              ),
          ],
        ]));
      case _Phase.review:
        if (_reviewCharacters.isEmpty) {
          return const SizedBox.shrink();
        }
        return StageReview(
          character: _reviewCharacters[_reviewIndex],
          currentIndex: _reviewIndex,
          totalCount: _reviewCharacters.length,
          onAdvance: _advanceReview,
        );
      case _Phase.complete:
        return StageComplete(
          stageTitle: stage.title,
          quizCorrect: _quizCorrect,
          quizTotal: _quizTotal,
          xpEarned: _xpEarned,
          rewardConfirmed:
              !_completionMayBeReplay || (_quizCompletion?.xpEarned ?? 0) > 0,
          kanaType: widget.type,
        );
    }
  }

  Widget _buildCards(KanaCardContent content, KanaCardProgressState cards,
      List<KanaCharacterModel> characters) {
    final controller = ref.read(kanaCardProgressProvider(content).notifier);
    final cursor = cards.journal?.cursor;
    final status = KanaSaveStatus(
      key: const ValueKey('kana-card-save-status'),
      label: cards.loading ? '저장된 문자 학습을 확인하고 있어요' : '문자 학습 저장을 확인해 주세요',
      error: cards.error,
      onRetry: cards.loading || cards.blocked ? null : controller.retry,
      retryLabel: '문자 저장 다시 확인',
    );
    if (cursor == null) {
      return cards.loading || cards.error != null
          ? SingleChildScrollView(child: status)
          : const SizedBox.shrink();
    }
    final card = switch (cursor.phase) {
      KanaCardPhase.quiz => SingleChildScrollView(
            child: Column(children: [
          const SizedBox(height: 24),
          Text(cards.restored ? '저장된 문자 학습 위치를 복원했어요' : '문자 학습을 마쳤어요'),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: cards.canAct ? _startQuiz : null,
              child: const Text('퀴즈 시작')),
          const SizedBox(height: 8),
          TextButton(
              onPressed: cards.canAct ? controller.restartCards : null,
              child: const Text('문자부터 다시 학습')),
        ])),
      KanaCardPhase.intro => StageIntro(
          character: characters[cursor.index],
          currentIndex: cursor.index,
          totalCount: characters.length,
          locked: !cards.canAct,
          onNext: () => unawaited(_advanceCard(content, cursor, known: true)),
        ),
      KanaCardPhase.practice => StagePractice(
          character: characters[cursor.index],
          currentIndex: cursor.index,
          totalCount: characters.length,
          locked: !cards.canAct,
          onKnow: () => unawaited(_advanceCard(content, cursor, known: true)),
          onDontKnow: () =>
              unawaited(_advanceCard(content, cursor, known: false)),
        ),
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        card,
        if (cards.error != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: Card(
              margin: EdgeInsets.zero,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.md),
                  child: status,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _advanceCard(KanaCardContent content, KanaCardCursor cursor,
      {required bool known}) async {
    if (!_isCurrent || _activeCardContent != content) return;
    final current = ref.read(kanaCardProgressProvider(content));
    if (!current.canAct || current.journal?.cursor != cursor) return;
    final controller = ref.read(kanaCardProgressProvider(content).notifier);
    if (known) {
      await controller.saveAndAdvance(expectedCursor: cursor);
    } else {
      await controller.skipPractice(expectedCursor: cursor);
    }
    if (!_isCurrent || _activeCardContent != content) return;
    final saved = ref.read(kanaCardProgressProvider(content));
    if (saved.canAct && saved.journal?.cursor.phase == KanaCardPhase.quiz) {
      await _startQuiz();
    }
  }

  Future<void> _startQuiz() async {
    if (!_isCurrent || _startingQuiz || _quizSessionId != null) return;
    final content = _activeCardContent;
    if (content == null) return;
    final cards = ref.read(kanaCardProgressProvider(content));
    if (!cards.canAct || cards.journal?.cursor.phase != KanaCardPhase.quiz) {
      return;
    }
    _quizStageId ??= content.stageId;
    _quizStageId ??= ref
        .read(kanaStagesProvider(kanaType))
        .value
        ?.where((stage) => stage.stageNumber == widget.stageNumber)
        .firstOrNull
        ?.id;
    setState(() {
      _phase = _Phase.quiz;
      _startingQuiz = true;
      _startError = null;
    });
    try {
      final res = await ref.read(kanaRepositoryProvider).startQuiz(
            kanaType: kanaType,
            stageNumber: widget.stageNumber,
            quizMode: 'recognition',
            count: 5,
          );
      if (!_isCurrent) return;
      if (res.sessionId == null || res.questions.isEmpty) {
        throw const ApiException(message: '출제할 문제가 없어요. 잠시 후 다시 시도해 주세요.');
      }
      setState(() {
        _quizSessionId = res.sessionId;
        _quizQuestions = List.of(res.questions);
        _quizCurrentIndex = 0;
        _quizSelectedOption = null;
        _quizShowFeedback = false;
        _quizAnswers.clear();
        _startingQuiz = false;
      });
    } catch (error) {
      if (!_isCurrent) return;
      setState(() {
        _startingQuiz = false;
        _startError = kanaSaveErrorMessage(error);
      });
    }
  }

  Future<void> _handleQuizSelect(String optionId) async {
    if (!_isCurrent ||
        _quizShowFeedback ||
        _quizSelectedOption != null ||
        _completing) {
      return;
    }
    setState(() => _quizSelectedOption = optionId);
    await _saveAnswer();
  }

  Future<void> _saveAnswer() async {
    if (!_isCurrent ||
        _savingAnswer ||
        _quizShowFeedback ||
        _quizSessionId == null ||
        _quizSelectedOption == null) {
      return;
    }
    final current = _quizQuestions[_quizCurrentIndex];
    final optionId = _quizSelectedOption!;
    setState(() {
      _savingAnswer = true;
      _answerError = null;
    });
    try {
      final result =
          await ref.read(kanaCompletionServiceProvider).answerQuestion(
                sessionId: _quizSessionId!,
                questionId: current.questionId,
                selectedOptionId: optionId,
              );
      if (!_isCurrent) return;
      if (!current.options
              .any((option) => option.id == result.correctOptionId) ||
          result.isCorrect != (optionId == result.correctOptionId)) {
        throw const FormatException('Invalid kana answer acknowledgement');
      }
      setState(() {
        _quizQuestions[_quizCurrentIndex] = QuizQuestion(
          questionId: current.questionId,
          questionText: current.questionText,
          questionSubText: current.questionSubText,
          options: current.options,
          correctOptionId: result.correctOptionId,
        );
        _quizAnswers.add(_QuizAnswer(
          questionId: current.questionId,
          selectedOptionId: optionId,
          isCorrect: result.isCorrect,
        ));
        _savingAnswer = false;
        _quizShowFeedback = true;
      });
      _advanceTimer = Timer(const Duration(seconds: 1), () {
        if (!_isCurrent) return;
        if (_quizCurrentIndex + 1 >= _quizQuestions.length) {
          unawaited(_handleQuizComplete());
        } else {
          setState(() {
            _quizCurrentIndex++;
            _quizSelectedOption = null;
            _quizShowFeedback = false;
          });
        }
      });
    } catch (error) {
      if (!_isCurrent) return;
      setState(() {
        _savingAnswer = false;
        _answerError = kanaSaveErrorMessage(error);
      });
    }
  }

  Future<void> _handleQuizComplete() async {
    if (!_isCurrent ||
        _phase != _Phase.quiz ||
        _completing ||
        _quizSessionId == null) {
      return;
    }
    setState(() {
      _completing = true;
      _completionError = null;
    });
    try {
      // Keep the successful receipt while retrying stage persistence: completing
      // the quiz again returns a replay with zero newly earned XP.
      final service = ref.read(kanaCompletionServiceProvider);
      if (_quizCompletion == null) {
        final result = await service.completeQuiz(sessionId: _quizSessionId!);
        if (!_isCurrent) return;
        _quizCompletion = result;
      }
      final stageId = _quizStageId;
      if (stageId == null) {
        throw const ApiException(message: '단계 정보를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.');
      }
      await service.completeStage(
          stageId: stageId, quizScore: _quizCompletion!.accuracy);
      if (!_isCurrent) return;
      final correct = _quizAnswers.where((answer) => answer.isCorrect).length;
      final wrongIds = _quizAnswers
          .where((answer) => !answer.isCorrect)
          .map((answer) => answer.questionId)
          .toSet();
      final wrongCharacters =
          (ref.read(kanaCharactersProvider(kanaType)).value ??
                  <KanaCharacterModel>[])
              .where((character) => wrongIds.contains(character.id))
              .toList();
      setState(() {
        _quizCorrect = correct;
        _quizTotal = _quizAnswers.length;
        _xpEarned = _quizCompletion!.xpEarned;
        _completing = false;
        if (wrongCharacters.isNotEmpty) {
          _reviewCharacters = wrongCharacters;
          _reviewIndex = 0;
          _phase = _Phase.review;
        } else {
          _phase = _Phase.complete;
        }
      });
    } catch (error) {
      if (!_isCurrent) return;
      setState(() {
        _completing = false;
        _completionMayBeReplay =
            _quizCompletion == null || _completionMayBeReplay;
        _completionError = kanaSaveErrorMessage(error);
      });
    }
  }

  void _advanceReview() {
    if (!_isCurrent) return;
    if (_reviewIndex < _reviewCharacters.length - 1) {
      setState(() => _reviewIndex++);
    } else {
      setState(() => _phase = _Phase.complete);
    }
  }
}

class _QuizAnswer {
  final String questionId;
  final String selectedOptionId;
  final bool isCorrect;

  _QuizAnswer({
    required this.questionId,
    required this.selectedOptionId,
    required this.isCorrect,
  });
}
