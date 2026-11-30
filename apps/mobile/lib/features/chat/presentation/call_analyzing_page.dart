import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/constants/character_assets.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../data/models/conversation_journey_episode.dart';
import '../providers/call_analysis_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/voice_call_session_provider.dart';
import 'conversation_feedback_launch.dart';
import 'call_analysis_launch.dart';
import 'voice_call_summary_page.dart';

typedef CallAnalysisFeedbackLauncher = Future<void> Function(
  BuildContext context,
  CallAnalysisState analysis,
);

class CallAnalyzingPage extends ConsumerStatefulWidget {
  const CallAnalyzingPage({
    super.key,
    required this.request,
    this.feedbackLauncher,
  });

  final VoiceCallAnalysisRequest request;
  final CallAnalysisFeedbackLauncher? feedbackLauncher;

  @override
  ConsumerState<CallAnalyzingPage> createState() => _CallAnalyzingPageState();
}

class _CallAnalyzingPageState extends ConsumerState<CallAnalyzingPage> {
  bool _navigated = false;
  CallAnalysisController? _analysisController;

  ConversationJourneyEpisode? get _journeyEpisode {
    final request = widget.request;
    if (request.recordSaved ||
        !request.wasConnected ||
        !request.transcript.any((turn) =>
            turn['role'] == 'user' &&
            (turn['text']?.trim().isNotEmpty ?? false))) {
      return null;
    }
    return tokyoFirstDayEpisodes
        .where((episode) => episode.scenarioId == request.scenarioId)
        .firstOrNull;
  }

  bool _showsSavedJourneySummary(CallAnalysisState analysis) =>
      analysis.recordSaved &&
      analysis.feedbackError == 'generation_failed' &&
      _journeyEpisode != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _analysisController = ref.read(callAnalysisProvider.notifier);
      unawaited(_analysisController!.analyze(widget.request, owner: this));
    });
  }

  @override
  void dispose() {
    _analysisController?.cancel(this);
    super.dispose();
  }

  Future<void> _openFeedback(CallAnalysisState analysis) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted || analysis.conversationId == null) return;
    final launcher = widget.feedbackLauncher;
    if (launcher != null) {
      await launcher(context, analysis);
      return;
    }
    final episode =
        analysis.recordSaved && analysis.feedbackError != 'no_transcript'
            ? _journeyEpisode
            : null;
    if (episode != null || !widget.request.analysisEnabled) {
      final saved = widget.request.withConversationId(analysis.conversationId!);
      unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (summaryContext) => VoiceCallSummaryPage(
          request: saved,
          journeyEpisode: episode,
          onRequestFeedback: () {
            if (episode == null) {
              openCallAnalysisPage(summaryContext, saved.requestAnalysis());
              return;
            }
            if (analysis.feedbackSummary != null) {
              openConversationFeedbackPage(
                summaryContext,
                conversationId: analysis.conversationId!,
                initialFeedback: analysis.feedbackSummary,
              );
              return;
            }
            unawaited(Navigator.of(summaryContext)
                .push(callAnalysisRoute(saved.requestAnalysis())));
          },
        ),
      )));
      return;
    }
    openConversationFeedbackPage(
      context,
      conversationId: analysis.conversationId!,
      initialFeedback: analysis.feedbackSummary,
      initialFeedbackError: analysis.feedbackError,
      replace: true,
    );
  }

  Widget _buildAvatar() {
    final localPath = CharacterAssets.pathFor(widget.request.characterName);
    if (localPath != null) {
      return CircleAvatar(
        radius: 56,
        backgroundColor: AppColors.callSurface,
        backgroundImage: AssetImage(localPath),
      );
    }
    return const CircleAvatar(
      radius: 56,
      backgroundColor: AppColors.callSurface,
      child: Icon(
        LucideIcons.barChart,
        size: 40,
        color: AppColors.callAccentLight,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentAnalysis = ref.watch(callAnalysisProvider);
    final analysis = _analysisController == null
        ? const CallAnalysisState()
        : currentAnalysis;
    final waiting = analysis.status == CallAnalysisStatus.idle ||
        analysis.status == CallAnalysisStatus.analyzing;

    ref.listen(callAnalysisProvider, (previous, next) {
      if (!mounted || _analysisController == null) return;
      if ((next.isCompleted || _showsSavedJourneySummary(next)) &&
          !_navigated) {
        _navigated = true;
        unawaited(_openFeedback(next));
        return;
      }
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.callBackground,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSizes.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildAvatar(),
                  const SizedBox(height: AppSizes.lg),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      analysis.statusMessage,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.onGradientMuted,
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (analysis.status == CallAnalysisStatus.error &&
                      !_showsSavedJourneySummary(analysis)) ...[
                    const SizedBox(height: AppSizes.md),
                    Text(
                      analysis.recordSaved
                          ? '대화 기록은 그대로 유지됩니다.'
                          : '아직 종료 기록의 저장을 확인하지 못했어요. 연결을 확인하고 다시 저장해 주세요.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.onGradientMuted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (analysis.conversationId != null) ...[
                      const SizedBox(height: AppSizes.md),
                      FilledButton(
                        onPressed: () => unawaited(
                          ref.read(callAnalysisProvider.notifier).retry(),
                        ),
                        child: Text(
                          analysis.recordSaved ? '피드백 다시 만들기' : '기록 다시 저장하기',
                        ),
                      ),
                    ],
                    TextButton(
                      onPressed: () {
                        ref.invalidate(chatHistoryProvider);
                        Navigator.of(context).pop();
                      },
                      child: const Text('돌아가기'),
                    ),
                  ],
                  if (waiting) ...[
                    const SizedBox(height: AppSizes.lg),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: const LinearProgressIndicator(
                        backgroundColor: AppColors.callSurface,
                        color: AppColors.callAccentLight,
                        minHeight: 4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
