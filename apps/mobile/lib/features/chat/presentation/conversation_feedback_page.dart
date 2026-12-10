import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_error_retry.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../data/models/chat_message_model.dart';
import '../data/models/feedback_model.dart';
import '../providers/conversation_feedback_provider.dart';
import '../providers/chat_provider.dart';
import 'widgets/chat_read_refresh_status.dart';
import 'widgets/conversation_status_mark.dart';
import 'widgets/expression_practice_card.dart';
import 'widgets/feedback_score_card.dart';
import 'widgets/feedback_transcript.dart';
import 'widgets/scenario_call_result.dart';

const Size _feedbackNoDataActionSize = Size(220, 56);

class ConversationFeedbackPage extends ConsumerStatefulWidget {
  const ConversationFeedbackPage({
    super.key,
    required this.conversationId,
    this.initialFeedback,
    this.initialFeedbackError,
    this.onRetryVoiceCall,
    this.vocabulary,
    this.isScenarioPractice = false,
    this.ownerAccountId,
  });

  final String conversationId;
  final FeedbackSummary? initialFeedback;
  final String? initialFeedbackError;
  final VoidCallback? onRetryVoiceCall;
  final List<VocabularyItem>? vocabulary;
  final bool isScenarioPractice;
  final String? ownerAccountId;

  @override
  ConsumerState<ConversationFeedbackPage> createState() =>
      _ConversationFeedbackPageState();
}

class _ConversationFeedbackPageState
    extends ConsumerState<ConversationFeedbackPage> {
  String? _ownerAccountId;
  bool _scopeLost = false;

  @override
  void initState() {
    super.initState();
    // Supplied snapshots must be stamped before their route builder runs.
    _ownerAccountId = widget.ownerAccountId ??
        (widget.initialFeedback == null && widget.initialFeedbackError == null
            ? ref.read(currentAccountReaderProvider)()
            : null);
  }

  bool _isCurrentOwner() =>
      mounted &&
      !_scopeLost &&
      _ownerAccountId != null &&
      ref.read(currentAccountIdProvider) == _ownerAccountId &&
      ref.read(currentAccountReaderProvider)() == _ownerAccountId;

  @override
  Widget build(BuildContext context) {
    final conversationId = widget.conversationId;
    final initialFeedback = widget.initialFeedback;
    final initialFeedbackError = widget.initialFeedbackError;
    final onRetryVoiceCall = widget.onRetryVoiceCall;
    final vocabulary = widget.vocabulary;
    final isScenarioPractice = widget.isScenarioPractice;
    ref.watch(currentAccountIdProvider);
    if (!_isCurrentOwner()) {
      _scopeLost = true;
      return Scaffold(
        appBar: AppBar(title: const Text('회화 리포트')),
        body: const Center(child: Text('계정이 바뀌었어요. 리포트를 다시 열어 주세요.')),
      );
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final hasInitialAnalysisResult =
        initialFeedback != null || initialFeedbackError != null;
    final readKey =
        (ownerAccountId: _ownerAccountId!, conversationId: conversationId);
    final read = hasInitialAnalysisResult
        ? null
        : ref.watch(conversationFeedbackProvider(readKey));
    final snapshot = read == null
        ? null
        : visibleAccountChatSnapshot(
            read, _ownerAccountId, ref.read(currentAccountReaderProvider)());
    final feedbackAsync = hasInitialAnalysisResult
        ? AsyncValue.data(initialFeedback)
        : snapshot != null
            ? AsyncValue.data(snapshot.value)
            : read!.isLoading || !read.hasError
                ? const AsyncLoading<FeedbackSummary?>()
                : AsyncError<FeedbackSummary?>(read.error!, read.stackTrace!);
    void retry() {
      if (_isCurrentOwner()) {
        ref.invalidate(conversationFeedbackProvider(readKey));
      }
    }

    return Scaffold(
      backgroundColor:
          isScenarioPractice ? scenarioCallResultBackground(context) : null,
      appBar: isScenarioPractice
          ? scenarioCallResultAppBar(context, title: '회화 리포트')
          : AppBar(
              centerTitle: false,
              titleSpacing: 0,
              leading: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: '뒤로 가기',
                icon: const Icon(LucideIcons.arrowLeft),
              ),
              title: Text(
                '회화 리포트',
                style: HaruTypography.krTitle2.copyWith(
                  color:
                      light ? AppColors.redesignForeground : colors.onSurface,
                ),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(
                  height: 1,
                  color:
                      light ? AppColors.redesignOutline : colors.outlineVariant,
                ),
              ),
            ),
      body: feedbackAsync.when(
        loading: () => const AppSkeleton(
          itemCount: 3,
          itemHeights: [160, 120, 96],
        ),
        error: (error, stackTrace) => AppErrorRetry(
          onRetry: () {
            retry();
          },
        ),
        data: (feedback) {
          if (feedback == null) {
            return _FeedbackNoData(
              errorCode: initialFeedbackError,
              onRetryVoiceCall: onRetryVoiceCall == null
                  ? null
                  : () {
                      if (_isCurrentOwner()) onRetryVoiceCall();
                    },
              isScenarioPractice: isScenarioPractice,
              refreshStatus: hasInitialAnalysisResult
                  ? null
                  : ChatReadRefreshStatus(
                      failed: read!.hasError && !read.isLoading,
                      label: '최신 리포트 확인 실패 · 다시 시도',
                      onRetry: retry,
                    ),
            );
          }
          final content = _FeedbackContent(
            feedback: feedback,
            vocabulary: vocabulary,
            isScenarioPractice: isScenarioPractice,
            refreshStatus: hasInitialAnalysisResult
                ? null
                : ChatReadRefreshStatus(
                    failed: read!.hasError && !read.isLoading,
                    label: '최신 리포트 확인 실패 · 다시 시도',
                    onRetry: retry,
                  ),
          );
          if (!isScenarioPractice) return content;

          return Theme(
            data: theme.copyWith(
              cardTheme: theme.cardTheme.copyWith(
                color: light ? AppColors.lightCard : AppColors.darkCard,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: light ? AppColors.redesignOutline : colors.outline,
                  ),
                ),
              ),
            ),
            child: content,
          );
        },
      ),
    );
  }
}

class _FeedbackNoData extends StatelessWidget {
  const _FeedbackNoData({
    this.errorCode,
    this.onRetryVoiceCall,
    required this.isScenarioPractice,
    this.refreshStatus,
  });

  final String? errorCode;
  final VoidCallback? onRetryVoiceCall;
  final bool isScenarioPractice;
  final Widget? refreshStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final String title;
    final String detail;
    switch (errorCode) {
      case 'no_transcript':
        title = '분석할 발화를 확인하지 못했어요';
        detail =
            '음성 인식으로 남은 내용이 충분하지 않아 피드백을 만들지 못했어요.\n실제 말한 내용과 기록이 다를 수 있어요.';
        break;
      case 'analysis_skipped':
        title = '대화 기록을 저장했어요';
        detail = '이번 대화는 피드백 없이 기록만 남겼어요.\n다음 연습도 편하게 이어가 보세요.';
        break;
      case 'generation_failed':
        title = '지금은 피드백을 준비하지 못했어요';
        detail = '저장된 대화 기록에서 피드백을 다시 요청할 수 있어요.';
        break;
      default:
        title = '피드백 데이터를 불러올 수 없어요';
        detail = '';
    }

    if (isScenarioPractice) {
      return SafeArea(
        top: false,
        child: ListView(
          padding: scenarioCallResultPadding,
          children: [
            if (refreshStatus != null) refreshStatus!,
            ScenarioCallResultStatus(
              title: title,
              detail: detail,
              icon: switch (errorCode) {
                'no_transcript' => LucideIcons.micOff,
                'analysis_skipped' => LucideIcons.check,
                _ => LucideIcons.alertCircle,
              },
              announce: false,
            ),
            const SizedBox(height: AppSizes.md),
            if (onRetryVoiceCall != null) ...[
              FilledButton(
                style: scenarioCallResultPrimaryStyle(context),
                onPressed: onRetryVoiceCall,
                child: const Text('다시 통화하기'),
              ),
              const SizedBox(height: AppSizes.sm),
            ],
            OutlinedButton(
              style: scenarioCallResultSecondaryStyle(context),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('돌아가기'),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSizes.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (refreshStatus != null) refreshStatus!,
            const ConversationStatusMark(
              icon: LucideIcons.micOff,
              size: 64,
            ),
            const SizedBox(height: AppSizes.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: AppSizes.xs),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
            const SizedBox(height: AppSizes.md),
            if (onRetryVoiceCall != null) ...[
              FilledButton(
                onPressed: onRetryVoiceCall,
                style: _feedbackNoDataActionStyle(),
                child: const Text('다시 통화하기'),
              ),
              const SizedBox(height: AppSizes.xs),
            ],
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: _feedbackNoDataActionStyle(
                foregroundColor: AppColors.primary,
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.22),
                ),
              ),
              child: const Text('대화 목록으로'),
            ),
          ],
        ),
      ),
    );
  }
}

ButtonStyle _feedbackNoDataActionStyle({
  Color? foregroundColor,
  BorderSide? side,
}) {
  return ButtonStyle(
    foregroundColor: foregroundColor == null
        ? null
        : WidgetStatePropertyAll(foregroundColor),
    side: side == null ? null : WidgetStatePropertyAll(side),
    minimumSize: const WidgetStatePropertyAll(_feedbackNoDataActionSize),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
      ),
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  );
}

class _FeedbackContent extends StatelessWidget {
  const _FeedbackContent({
    required this.feedback,
    this.vocabulary,
    required this.isScenarioPractice,
    this.refreshStatus,
  });

  final FeedbackSummary feedback;
  final List<VocabularyItem>? vocabulary;
  final bool isScenarioPractice;
  final Widget? refreshStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;
    final light = brightness == Brightness.light;
    final foreground =
        light ? AppColors.redesignForeground : colorScheme.onSurface;
    final muted = light
        ? AppColors.redesignMutedForeground
        : colorScheme.onSurfaceVariant;
    final expressions = feedback.recommendedExpressions
        .where((expression) => expression.ja.trim().isNotEmpty)
        .toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSizes.pageHorizontal,
        AppSizes.lg,
        AppSizes.pageHorizontal,
        AppSizes.lg + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (refreshStatus != null) refreshStatus!,
        Semantics(
          header: true,
          child: Text(
            '오늘의 대화를 돌아봐요',
            style: HaruTypography.krTitle2.copyWith(color: foreground),
          ),
        ),
        const SizedBox(height: AppSizes.sm),
        Text(
          '음성을 옮긴 텍스트에 기반한 AI 제안이에요.',
          style: HaruTypography.krBody3.copyWith(color: muted),
        ),
        if (expressions.isNotEmpty) ...[
          const SizedBox(height: AppSizes.md),
          ExpressionPracticeCard(
            key: ValueKey((expressions.first.ja, expressions.first.ko)),
            expression: expressions.first.ja,
            meaning: expressions.first.ko,
          ),
        ],
        if (feedback.strengths.isNotEmpty) ...[
          const SizedBox(height: AppSizes.md),
          _FeedbackHighlight(
            icon: LucideIcons.checkCircle2,
            iconColor: light
                ? AppColors.quizCorrectText
                : AppColors.quizCorrectTextDark,
            title: '잘한 점',
            detail: feedback.strengths.first,
          ),
        ],
        if (feedback.improvements.isNotEmpty) ...[
          const SizedBox(height: AppSizes.gap),
          _FeedbackHighlight(
            icon: LucideIcons.lightbulb,
            iconColor: light ? AppColors.sakuraOn : AppColors.primaryContainer,
            title: '다음에 해볼 것',
            detail: feedback.improvements.first,
          ),
        ],
        const SizedBox(height: AppSizes.md),
        _FeedbackDetails(
          feedback: feedback,
          additionalExpressions: expressions.skip(1).toList(),
        ),
        if (vocabulary != null && vocabulary!.isNotEmpty) ...[
          const SizedBox(height: AppSizes.md),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.cardRadius),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.edit,
                          size: 16,
                          color: colorScheme.onSurface.withValues(alpha: 0.6)),
                      const SizedBox(width: AppSizes.sm),
                      Text(
                        '새로 배운 표현',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSizes.sm),
                  ...vocabulary!.map(
                    (item) => Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSizes.gap,
                        runSpacing: AppSizes.xs,
                        children: [
                          Text(
                            '${item.word} (${item.reading})',
                            style: HaruTypography.jpBody3.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (item.meaningKo.isNotEmpty)
                            Text(
                              item.meaningKo,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurface
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSizes.md),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(LucideIcons.shuffle, size: 16),
          label: const Text('마치기'),
          style: isScenarioPractice
              ? scenarioCallResultSecondaryStyle(context)
              : OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.buttonRadius),
                  ),
                ),
        ),
      ],
    );
  }
}

class _FeedbackHighlight extends StatelessWidget {
  const _FeedbackHighlight({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: AppSizes.iconSm, color: iconColor),
              const SizedBox(width: AppSizes.sm),
              Expanded(
                child: Text(
                  title,
                  style: HaruTypography.krRegularButton.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.xs),
          Text(
            detail,
            style: HaruTypography.krBody3.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackDetails extends StatelessWidget {
  const _FeedbackDetails({
    required this.feedback,
    required this.additionalExpressions,
  });

  final FeedbackSummary feedback;
  final List<RecommendedExpression> additionalExpressions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasTranscript = feedback.translatedTranscript.isNotEmpty;
    final hasCorrections = feedback.corrections.isNotEmpty;
    final sections = [
      '점수',
      if (hasCorrections) '교정' else if (hasTranscript) '대화 내용',
      if (additionalExpressions.isNotEmpty) '추가 표현',
    ];
    return AppCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.only(bottom: AppSizes.sm),
        title: Text(
          sections.length == 1 ? '상세 점수 보기' : sections.join(' · '),
          style: HaruTypography.krRegularButton.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        children: [
          FeedbackScoreCard(
            overallScore: feedback.overallScore,
            fluency: feedback.fluency,
            accuracy: feedback.accuracy,
            vocabularyDiversity: feedback.vocabularyDiversity,
            naturalness: feedback.naturalness,
          ),
          if (hasTranscript)
            FeedbackTranscriptWidget(
              translatedTranscript: feedback.translatedTranscript,
              corrections: feedback.corrections,
            )
          else
            ...feedback.corrections.map(
              (correction) => ListTile(
                title:
                    Text(correction.corrected, style: HaruTypography.jpBody3),
                subtitle: Text(correction.explanation),
              ),
            ),
          ...additionalExpressions.map(
            (expression) => ListTile(
              title: Text(expression.ja, style: HaruTypography.jpBody3),
              subtitle: Text(expression.ko),
            ),
          ),
        ],
      ),
    );
  }
}
