import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/quiz_settings_provider.dart';
import '../data/models/quiz_question_model.dart';
import '../providers/study_provider.dart';
import 'widgets/four_choice_quiz.dart';
import 'widgets/quiz_feedback_bar.dart';
import 'widgets/quiz_header.dart';
import 'widgets/study_list_status.dart';

class WrongWordPracticePage extends ConsumerStatefulWidget {
  const WrongWordPracticePage({
    super.key,
    required this.accountId,
    required this.vocabularyId,
  });

  final String accountId;
  final String vocabularyId;

  @override
  ConsumerState<WrongWordPracticePage> createState() =>
      _WrongWordPracticePageState();
}

class _WrongWordPracticePageState extends ConsumerState<WrongWordPracticePage> {
  Future<AsyncValue<QuizQuestionModel?>>? _question;
  bool _loading = true;
  bool _accountChanged = false;
  bool _closing = false;
  bool _confirmed = false;
  String? _selected;

  bool get _isCurrentAccount =>
      !_accountChanged &&
      ref.read(currentAccountIdProvider) == widget.accountId &&
      ref.read(currentAccountReaderProvider)() == widget.accountId;

  @override
  void initState() {
    super.initState();
    _accountChanged = !_isCurrentAccount;
    if (!_accountChanged) _question = _loadQuestion();
  }

  Future<AsyncValue<QuizQuestionModel?>> _loadQuestion() async {
    try {
      return await AsyncValue.guard(() async {
        if (!_isCurrentAccount) return null;
        final question = await ref
            .read(studyRepositoryProvider)
            .fetchWrongWordPractice(widget.vocabularyId);
        return mounted && _isCurrentAccount ? question : null;
      });
    } finally {
      _loading = false;
    }
  }

  void _retry() {
    if (_loading || !_isCurrentAccount) return;
    setState(() {
      _loading = true;
      _question = _loadQuestion();
    });
  }

  void _close() {
    if (!_closing && (ModalRoute.of(context)?.isCurrent ?? false)) {
      _closing = true;
      Navigator.of(context).pop();
    }
  }

  void _select(String optionId) {
    if (_confirmed || !_isCurrentAccount) return;
    setState(() => _selected = optionId);
  }

  void _confirm() {
    if (_confirmed || _selected == null || !_isCurrentAccount) return;
    setState(() => _confirmed = true);
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(currentAccountIdProvider);
    ref.listen(currentAccountIdProvider, (_, next) {
      if (next != widget.accountId && !_accountChanged) {
        setState(() => _accountChanged = true);
      }
    });
    final current = owner == widget.accountId && _isCurrentAccount;
    final showFurigana = current &&
        ref.watch(
          quizSettingsProvider.select((settings) => settings.showFurigana),
        );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            QuizHeader(title: '단어 복습', onBack: _close),
            Expanded(
              child: current
                  ? FutureBuilder<AsyncValue<QuizQuestionModel?>>(
                      future: _question,
                      builder: (context, snapshot) {
                        if (!_isCurrentAccount) return _buildAccountChanged();
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const StudyListStatus(
                            icon: CircularProgressIndicator(),
                            title: '복습 문제를 불러오는 중이에요.',
                          );
                        }
                        final result = snapshot.data;
                        if (result?.value case final question?) {
                          return _buildQuestion(
                              context, question, showFurigana);
                        }
                        return result?.hasError == true
                            ? _buildError(result?.error)
                            : _buildAccountChanged();
                      },
                    )
                  : _buildAccountChanged(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountChanged() => StudyListStatus(
        icon: const Icon(LucideIcons.alertCircle, size: 32),
        title: '계정이 바뀌어 복습을 종료했어요.',
        action: StudyListStatusAction(
          label: '오답노트로 돌아가기',
          onPressed: _close,
        ),
      );

  Widget _buildError(Object? error) {
    final status = switch (error) {
      final DioException value =>
        ApiException.fromDioException(value).statusCode,
      final ApiException value => value.statusCode,
      _ => null,
    };
    final unavailable = status == 404 || status == 409;
    return StudyListStatus(
      icon: const Icon(LucideIcons.cloudOff, size: 32),
      title: '복습 문제를 불러오지 못했어요.',
      subtitle: switch (status) {
        404 => '오답노트에서 이 단어를 다시 확인해 주세요.',
        409 => '이 단어를 연습할 보기가 충분하지 않아요.',
        _ => '잠시 후 다시 시도해 주세요.',
      },
      action: StudyListStatusAction(
        label: unavailable ? '오답노트로 돌아가기' : '다시 시도하기',
        onPressed: unavailable ? _close : _retry,
      ),
    );
  }

  Widget _buildQuestion(
    BuildContext context,
    QuizQuestionModel question,
    bool showFurigana,
  ) {
    final theme = Theme.of(context);
    final isCorrect = _selected == question.correctOptionId;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          sliver: SliverToBoxAdapter(
            child: Text(
              '이 연습은 학습 기록과 XP에 반영되지 않아요.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverToBoxAdapter(
            child: FourChoiceQuiz(
              question: question,
              questionNumber: null,
              showFurigana: showFurigana,
              selectedOptionId: _selected,
              answered: _confirmed,
              isCorrect: isCorrect,
              onSelect: _select,
            ),
          ),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 12),
              child: QuizFeedbackBar(
                question: question,
                answered: _confirmed,
                isCorrect: isCorrect,
                isLastQuestion: true,
                awaitingConfirmation: !_confirmed,
                completionLabel: '오답노트로 돌아가기',
                onNext: _close,
                onConfirm: _selected == null ? null : _confirm,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
