import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/lesson_models.dart';
import '../../../../core/services/tts_service.dart';
import '../../domain/lesson_flow_policy.dart';
import '../../domain/lesson_reorder_feedback.dart';
import '../../providers/lesson_session_provider.dart';
import 'lesson_learning_steps.dart';
import 'lesson_intro_steps.dart';
import 'lesson_practice_steps.dart';
import 'lesson_result_step.dart';

class LessonStepContent extends ConsumerWidget {
  const LessonStepContent({
    super.key,
    required this.lessonId,
    required this.detail,
    required this.session,
    required this.onExit,
    this.ttsService,
    this.jlptLevel,
    this.stationNo,
  });

  final String lessonId;
  final LessonDetailModel detail;
  final LessonSessionState session;
  final VoidCallback onExit;
  final TtsService? ttsService;
  final String? jlptLevel;
  final int? stationNo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionNotifier =
        ref.read(lessonSessionProvider(lessonId).notifier).actions;

    switch (session.step) {
      case LessonStep.contextPreview:
        return LessonContextPreviewStep(
          key: const ValueKey('step-0'),
          detail: detail,
          jlptLevel: jlptLevel,
          stationNo: stationNo,
          onNext: sessionNotifier.goToVocabLearning,
        );
      case LessonStep.vocabLearning:
        return LessonVocabLearningStep(
          key: const ValueKey('step-vocab'),
          vocabItems: detail.vocabItems,
          onBackToPrev: sessionNotifier.goBack,
          initialIndex: session.vocabIndex,
          onIndexChanged: sessionNotifier.setVocabIndex,
          onNext: detail.grammarItems.isNotEmpty
              ? sessionNotifier.goToGrammarLearning
              : sessionNotifier.goToGuidedReading,
        );
      case LessonStep.grammarLearning:
        return LessonGrammarLearningStep(
          key: const ValueKey('step-grammar'),
          grammarItems: detail.grammarItems,
          initialIndex: session.grammarIndex,
          onIndexChanged: sessionNotifier.setGrammarIndex,
          onBackToPrev: sessionNotifier.goBack,
          onNext: sessionNotifier.goToGuidedReading,
        );
      case LessonStep.guidedReading:
        void moveFromReading(VoidCallback move) {
          if (!context.mounted || !sessionNotifier.isCurrent) return;
          final current = ref.read(lessonSessionProvider(lessonId));
          if (current.step != LessonStep.guidedReading || current.starting) {
            return;
          }
          (ttsService ?? TtsService()).stop(lessonId: detail.id);
          move();
        }

        return LessonGuidedReadingStep(
          key: const ValueKey('step-1'),
          ttsService: ttsService,
          detail: detail,
          onPrevious: session.starting
              ? null
              : () => moveFromReading(sessionNotifier.goBack),
          onNext: session.starting
              ? null
              : () => moveFromReading(
                  () => unawaited(sessionNotifier.startPractice(detail))),
        );
      case LessonStep.recognition:
        final recognitionQuestions = lessonRecognitionQuestions(detail);
        if (recognitionQuestions.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            sessionNotifier.skipRecognition();
          });
          return const SizedBox.shrink(key: ValueKey('step-2-skip'));
        }

        final index = session.recognitionIndex;
        final question = recognitionQuestions[index];
        final confirmedAnswer = session.answers[question.order];

        return LessonRecognitionCheckStep(
          key: ValueKey('step-2-$index'),
          question: question,
          currentIndex: index,
          questionCount: recognitionQuestions.length,
          optionOrder: session.layout.recognitionOptions[question.order],
          selectedOptionId: confirmedAnswer?['selectedAnswer'] as String? ??
              session.recognitionSelection,
          confirmed: confirmedAnswer != null,
          usesServerFeedback: detail.recognitionFeedbackVersion != null,
          feedbackPending:
              session.recognitionFeedbackInFlight.contains(question.order),
          feedbackUnavailable:
              session.recognitionFeedbackUnavailable.contains(question.order),
          feedback: session.recognitionFeedback[question.order],
          onSelectionChanged: (value) =>
              sessionNotifier.selectRecognition(question.order, value),
          onConfirm: () => sessionNotifier.confirmRecognition(question.order),
          onRetryFeedback: () =>
              sessionNotifier.requestRecognitionFeedback(question.order),
          onNext: () => sessionNotifier.nextRecognition(question.order),
          onPrevious: () => sessionNotifier.previousRecognition(question.order),
        );
      case LessonStep.matching:
        return LessonMatchingGameStep(
          key: const ValueKey('step-3'),
          vocabItems: detail.vocabItems,
          pairOrder: session.layout.matchingVocabIds,
          rightOrder: session.layout.matchingRightIndices,
          initialMatched: session.matchingMatched,
          initialLeft: session.matchingLeft,
          initialRight: session.matchingRight,
          autoAdvance: !session.restored,
          onPrevious: sessionNotifier.goBack,
          onProgress: (matched, left, right) => sessionNotifier.updateMatching(
              matched: matched, left: left, right: right),
          onAnswer: (leftId, rightId, matched, left, right) =>
              sessionNotifier.answerMatching(
                  leftVocabularyId: leftId,
                  rightVocabularyId: rightId,
                  matched: matched,
                  left: left,
                  right: right),
          onComplete: () =>
              unawaited(sessionNotifier.completeMatching(detail: detail)),
        );
      case LessonStep.sentenceReorder:
        final reorderQuestions = lessonReorderQuestions(detail);
        if (reorderQuestions.isEmpty) {
          return Center(
              child: FilledButton(
            onPressed: () =>
                unawaited(sessionNotifier.submitAnswers(lessonId: detail.id)),
            child: const Text('답안 제출하기'),
          ));
        }

        final order = reorderQuestions[session.reorderIndex].order;
        final submitted = (session.answers[order]?['submittedOrder'] as List?)
            ?.cast<String>();
        final hasMatchingDraft =
            submitted == null || listEquals(submitted, session.reorderSelected);
        final LessonReorderFeedback? feedback = session.reorderFeedback[order];
        final feedbackPending = session.reorderFeedbackInFlight.contains(order);
        final feedbackUnavailable =
            session.reorderFeedbackUnavailable.contains(order);
        return LessonSentenceReorderStep(
          key: ValueKey('step-4-${session.reorderIndex}'),
          questions: reorderQuestions,
          currentIndex: session.reorderIndex,
          vocabItems: detail.vocabItems,
          shuffledBank: session.layout.reorderBanks[order],
          initialSelected: submitted ?? session.reorderSelected,
          initialSelectedSlots:
              hasMatchingDraft ? session.reorderSelectedSlots : const [],
          confirmed: submitted != null,
          feedback: feedback,
          feedbackPending: feedbackPending,
          onRetryFeedback:
              detail.reorderFeedbackVersion != null && !feedbackUnavailable
                  ? () => sessionNotifier.requestReorderFeedback(order)
                  : null,
          onNext: () => sessionNotifier.nextReorder(order),
          initialAvailable: hasMatchingDraft ? session.reorderAvailable : null,
          onDraftChanged: (selected, available, selectedSlots) =>
              sessionNotifier.updateReorder(
            expectedOrder: order,
            selected: selected,
            available: available,
            selectedSlots: selectedSlots,
          ),
          onPrevious: sessionNotifier.goBack,
          onAnswer: (answer) => sessionNotifier.confirmReorder(
            order,
            answer['submittedOrder'] as List<String>,
          ),
        );
      case LessonStep.result:
        return LessonResultStep(
          key: const ValueKey('step-5'),
          result: session.result!,
          detail: detail,
          onRetry: () => unawaited(sessionNotifier.reset()),
          onDone: () {
            if (sessionNotifier.isCurrent) onExit();
          },
        );
    }
  }
}
