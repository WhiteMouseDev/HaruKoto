import 'package:flutter/material.dart';

import '../../../../core/constants/sizes.dart';
import '../../data/models/quiz_question_model.dart';
import 'four_choice_quiz.dart';
import 'quiz_feedback_bar.dart';
import 'quiz_header.dart';
import 'quiz_progress_bar.dart';

class QuizStandardModeContent extends StatefulWidget {
  const QuizStandardModeContent({
    super.key,
    required this.title,
    required this.currentQuestion,
    required this.totalQuestions,
    required this.question,
    required this.progress,
    required this.streak,
    required this.selectedOptionId,
    required this.answered,
    required this.isCorrect,
    required this.isLastQuestion,
    required this.showFurigana,
    required this.onBack,
    required this.onAnswer,
    required this.onNext,
    this.sessionId,
    this.requiresConfirmation = false,
  });

  final String title;
  final int currentQuestion;
  final int totalQuestions;
  final QuizQuestionModel question;
  final double progress;
  final int streak;
  final String? selectedOptionId;
  final bool answered;
  final bool isCorrect;
  final bool isLastQuestion;
  final bool showFurigana;
  final VoidCallback onBack;
  final ValueChanged<String> onAnswer;
  final VoidCallback onNext;
  final String? sessionId;
  final bool requiresConfirmation;

  @override
  State<QuizStandardModeContent> createState() =>
      _QuizStandardModeContentState();
}

class _QuizStandardModeContentState extends State<QuizStandardModeContent> {
  String? _draftOptionId;

  @override
  void didUpdateWidget(QuizStandardModeContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId ||
        oldWidget.currentQuestion != widget.currentQuestion ||
        oldWidget.question.questionId != widget.question.questionId ||
        !widget.requiresConfirmation ||
        widget.answered) {
      _draftOptionId = null;
    }
  }

  void _selectOption(String optionId) {
    if (widget.answered) return;
    if (widget.requiresConfirmation) {
      setState(() => _draftOptionId = optionId);
    } else {
      widget.onAnswer(optionId);
    }
  }

  void _confirmOption() {
    final draftOptionId = _draftOptionId;
    if (draftOptionId != null && !widget.answered) {
      widget.onAnswer(draftOptionId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final awaitingConfirmation =
        widget.requiresConfirmation && !widget.answered;
    final promptInset =
        (MediaQuery.sizeOf(context).height - 650).clamp(20.0, 90.0);
    return Scaffold(
      body: SafeArea(
        minimum: const EdgeInsets.only(bottom: AppSizes.sm),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: AppSizes.sm),
              child: QuizHeader(title: widget.title, onBack: widget.onBack),
            ),
            Padding(
              padding: AppSizes.pageHorizontalEdge,
              child: QuizProgressBar(
                progress: widget.progress,
                currentQuestion: widget.currentQuestion,
                totalQuestions: widget.totalQuestions,
                streak: widget.streak,
                showStreak: widget.answered,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey('quiz-options-${widget.question.questionId}'),
                padding: EdgeInsets.fromLTRB(20, promptInset, 20, 16),
                child: FourChoiceQuiz(
                  question: widget.question,
                  questionNumber: widget.currentQuestion,
                  selectedOptionId: awaitingConfirmation
                      ? _draftOptionId
                      : widget.selectedOptionId,
                  answered: widget.answered,
                  isCorrect: widget.isCorrect,
                  showFurigana: widget.showFurigana,
                  onSelect: _selectOption,
                ),
              ),
            ),
            QuizFeedbackBar(
              question: widget.question,
              answered: widget.answered,
              isCorrect: widget.isCorrect,
              isLastQuestion: widget.isLastQuestion,
              onNext: widget.onNext,
              awaitingConfirmation: awaitingConfirmation,
              onConfirm: awaitingConfirmation && _draftOptionId != null
                  ? _confirmOption
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
