import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/constants/colors.dart';
import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../shared/widgets/app_card.dart';
import '../data/models/conversation_journey_episode.dart';
import '../data/models/feedback_model.dart';
import '../providers/voice_call_analysis_request_factory.dart';
import 'call_analysis_launch.dart';
import 'conversation_feedback_launch.dart';
import 'widgets/scenario_call_result.dart';

/// A saved call can end here with feedback as an explicit next action.
class VoiceCallSummaryPage extends StatefulWidget {
  const VoiceCallSummaryPage({
    super.key,
    required this.request,
    this.onRequestFeedback,
    this.journeyEpisode,
    this.isScenarioPractice = false,
    this.initialFeedback,
    this.feedbackUnavailable = false,
    this.ownerAccountId,
  });

  final VoiceCallAnalysisRequest request;
  final VoidCallback? onRequestFeedback;
  final ConversationJourneyEpisode? journeyEpisode;
  final bool isScenarioPractice;
  final FeedbackSummary? initialFeedback;
  final bool feedbackUnavailable;
  final String? ownerAccountId;

  @override
  State<VoiceCallSummaryPage> createState() => _VoiceCallSummaryPageState();
}

class _VoiceCallSummaryPageState extends State<VoiceCallSummaryPage> {
  FeedbackSummary? _generatedFeedback;
  bool _openingFeedback = false;

  bool get _isScenarioPractice =>
      widget.isScenarioPractice || widget.request.scenarioId != null;

  Future<void> _openFeedback() async {
    final owner = widget.ownerAccountId;
    if (_openingFeedback || owner == null) return;
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(currentAccountIdProvider) != owner ||
        container.read(currentAccountReaderProvider)() != owner) {
      return;
    }
    final openCustomFeedback = widget.onRequestFeedback;
    if (openCustomFeedback != null) {
      openCustomFeedback();
      return;
    }
    final request = widget.request;
    if (!_isScenarioPractice) {
      openCallAnalysisPage(context, request.requestAnalysis());
      return;
    }

    final navigator = Navigator.of(context);
    final feedback = _generatedFeedback ?? widget.initialFeedback;
    final conversationId = request.conversationId;
    if (conversationId == null) return;
    _openingFeedback = true;
    try {
      if (feedback != null) {
        await navigator.push(conversationFeedbackRoute(
          context,
          conversationId: conversationId,
          initialFeedback: feedback,
          ownerAccountId: widget.ownerAccountId,
          isScenarioPractice: true,
        ));
      } else {
        await navigator.push(callAnalysisRoute(
          request.requestAnalysis(),
          isScenarioPractice: _isScenarioPractice,
          onFeedbackReady: (feedback) {
            if (mounted) setState(() => _generatedFeedback = feedback);
          },
        ));
      }
    } finally {
      _openingFeedback = false;
    }
  }

  Widget _buildScenarioSummary({
    required BuildContext context,
    required bool hasUserSpeech,
    required String detail,
  }) {
    final episode = widget.journeyEpisode;
    final failed = widget.feedbackUnavailable && _generatedFeedback == null;
    final title =
        widget.request.wasConnected ? '오늘의 연습을 마쳤어요' : '통화를 시작하지 못했어요';
    final finishLabel = episode == null ? '마치기' : '연습 마치기';
    void finish() => Navigator.of(context).pop();

    return Scaffold(
      backgroundColor: scenarioCallResultBackground(context),
      appBar: scenarioCallResultAppBar(context, title: '연습 마무리'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: scenarioCallResultPadding,
          children: [
            ScenarioCallResultStatus(
              title: title,
              detail: detail,
              icon: widget.request.wasConnected
                  ? LucideIcons.check
                  : LucideIcons.phoneOff,
              announce: false,
            ),
            if (episode != null) ...[
              const SizedBox(height: AppSizes.gap),
              _JourneyGoalChecklist(episode: episode),
            ],
            if (failed) ...[
              const SizedBox(height: AppSizes.gap),
              const ScenarioCallResultStatus(
                title: '피드백을 만들지 못했어요',
                detail: '같은 대화의 피드백을 다시 만들 수 있어요.',
                icon: LucideIcons.alertCircle,
                announce: false,
              ),
            ],
            const SizedBox(height: AppSizes.md),
            if (failed && hasUserSpeech) ...[
              FilledButton(
                style: scenarioCallResultPrimaryStyle(context),
                onPressed: () => unawaited(_openFeedback()),
                child: const Text('피드백 다시 만들기'),
              ),
              const SizedBox(height: AppSizes.sm),
              OutlinedButton(
                style: scenarioCallResultSecondaryStyle(context),
                onPressed: finish,
                child: Text(finishLabel),
              ),
            ] else ...[
              if (hasUserSpeech) ...[
                OutlinedButton.icon(
                  style: scenarioCallResultSecondaryStyle(context),
                  onPressed: () => unawaited(_openFeedback()),
                  icon:
                      const Icon(LucideIcons.lightbulb, size: AppSizes.iconSm),
                  label: const Text('원할 때 피드백 보기'),
                ),
                const SizedBox(height: AppSizes.sm),
              ],
              FilledButton(
                style: scenarioCallResultPrimaryStyle(context),
                onPressed: finish,
                child: Text(finishLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final hasUserSpeech = request.transcript.any(
      (turn) =>
          turn['role'] == 'user' && (turn['text']?.trim().isNotEmpty ?? false),
    );
    final minutes = request.durationSeconds ~/ 60;
    final seconds = request.durationSeconds % 60;
    final detail = request.wasConnected
        ? '$minutes분 $seconds초 · 대화 기록 저장 완료'
        : '연결 기록을 저장했어요';
    if (_isScenarioPractice) {
      return _buildScenarioSummary(
        context: context,
        hasUserSpeech: hasUserSpeech,
        detail: detail,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('통화 마무리')),
      body: ListView(
        padding: const EdgeInsets.all(AppSizes.lg),
        children: [
          const Icon(LucideIcons.checkCircle2, size: 48),
          const SizedBox(height: AppSizes.lg),
          Text(
            !request.wasConnected
                ? '통화를 시작하지 못했어요'
                : '${request.characterName ?? '친구'}와의 통화를 마쳤어요',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSizes.sm),
          Text(detail, textAlign: TextAlign.center),
          const SizedBox(height: AppSizes.xl),
          const Text('그대로 마쳐도 좋아요. 원하면 대화를 돌아보고 기억할 표현을 찾아볼 수 있어요.'),
          const SizedBox(height: AppSizes.lg),
          if (hasUserSpeech)
            OutlinedButton.icon(
              onPressed: () => unawaited(_openFeedback()),
              icon: const Icon(LucideIcons.lightbulb),
              label: const Text('원할 때 피드백 보기'),
            ),
          const SizedBox(height: AppSizes.sm),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('마치기'),
          ),
        ],
      ),
    );
  }
}

class _JourneyGoalChecklist extends StatefulWidget {
  const _JourneyGoalChecklist({required this.episode});

  final ConversationJourneyEpisode episode;

  @override
  State<_JourneyGoalChecklist> createState() => _JourneyGoalChecklistState();
}

class _JourneyGoalChecklistState extends State<_JourneyGoalChecklist> {
  final _checkedGoals = <String>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppCard.compactSurface(
      darkSurface: AppColors.darkCard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('도쿄 첫날 · ${widget.episode.title}',
              style: HaruTypography.krPillTab.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )),
          const SizedBox(height: AppSizes.sm),
          const Text('내가 말해본 목표', style: HaruTypography.krTitle3),
          Text('이번 대화에서 말해본 항목을 자유롭게 체크해 보세요.',
              style: HaruTypography.krBody3.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )),
          for (final goal in widget.episode.goals)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: AppColors.primaryButton,
              checkColor: Colors.white,
              title: Text(goal, style: HaruTypography.krBody3),
              value: _checkedGoals.contains(goal),
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _checkedGoals.add(goal);
                } else {
                  _checkedGoals.remove(goal);
                }
              }),
            ),
        ],
      ),
    );
  }
}
