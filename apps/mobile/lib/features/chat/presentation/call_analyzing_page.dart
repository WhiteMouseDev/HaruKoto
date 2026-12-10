import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/character_assets.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../data/models/conversation_journey_episode.dart';
import '../data/models/feedback_model.dart';
import '../providers/call_analysis_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/voice_call_session_provider.dart';
import 'conversation_feedback_launch.dart';
import 'voice_call_summary_page.dart';
import 'widgets/scenario_call_result.dart';

typedef CallAnalysisFeedbackLauncher = Future<void> Function(
  BuildContext context,
  CallAnalysisState analysis,
);

class CallAnalyzingPage extends ConsumerStatefulWidget {
  const CallAnalyzingPage({
    super.key,
    required this.request,
    this.feedbackLauncher,
    this.isScenarioPractice = false,
    this.onFeedbackReady,
  });

  final VoiceCallAnalysisRequest request;
  final CallAnalysisFeedbackLauncher? feedbackLauncher;
  final bool isScenarioPractice;
  final ValueChanged<FeedbackSummary>? onFeedbackReady;

  @override
  ConsumerState<CallAnalyzingPage> createState() => _CallAnalyzingPageState();
}

class _CallAnalyzingPageState extends ConsumerState<CallAnalyzingPage> {
  bool _navigated = false;
  CallAnalysisController? _analysisController;
  String? _ownerAccountId;

  bool _isCurrentOwner() =>
      _ownerAccountId != null &&
      ref.read(currentAccountIdProvider) == _ownerAccountId &&
      ref.read(currentAccountReaderProvider)() == _ownerAccountId;

  bool get _isScenarioPractice =>
      widget.isScenarioPractice || widget.request.scenarioId != null;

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
    _ownerAccountId = ref.read(currentAccountReaderProvider)();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isCurrentOwner()) return;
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
    if (!mounted || !_isCurrentOwner() || analysis.conversationId == null) {
      return;
    }
    final feedback = analysis.feedbackSummary;
    if (feedback != null) widget.onFeedbackReady?.call(feedback);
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
        builder: (_) => VoiceCallSummaryPage(
          request: saved,
          journeyEpisode: episode,
          isScenarioPractice: _isScenarioPractice,
          initialFeedback: feedback,
          ownerAccountId: _ownerAccountId,
          feedbackUnavailable: analysis.feedbackError == 'generation_failed',
        ),
      )));
      return;
    }
    openConversationFeedbackPage(
      context,
      conversationId: analysis.conversationId!,
      initialFeedback: analysis.feedbackSummary,
      initialFeedbackError: analysis.feedbackError,
      isScenarioPractice: _isScenarioPractice,
      replace: true,
      ownerAccountId: _ownerAccountId,
    );
  }

  void _leaveAnalysis() {
    ref.invalidate(chatHistoryProvider);
    Navigator.of(context).pop();
  }

  Widget _buildScenarioResult(CallAnalysisState analysis, bool waiting) {
    final failed = analysis.status == CallAnalysisStatus.error;
    final canAct = failed && !_showsSavedJourneySummary(analysis);
    final isSaved = analysis.recordSaved;
    final (icon, detail) = switch (analysis.status) {
      CallAnalysisStatus.idle || CallAnalysisStatus.analyzing when isSaved => (
          LucideIcons.lightbulb,
          '저장한 대화를 바탕으로 피드백을 준비해요.',
        ),
      CallAnalysisStatus.idle || CallAnalysisStatus.analyzing => (
          LucideIcons.save,
          '기록을 저장하면 연습 결과를 볼 수 있어요.',
        ),
      CallAnalysisStatus.error when isSaved => (
          LucideIcons.alertCircle,
          '대화 기록은 저장했어요. 같은 대화의 피드백을 다시 만들 수 있어요.',
        ),
      CallAnalysisStatus.error => (
          LucideIcons.alertCircle,
          '연결을 확인하고 같은 기록을 다시 저장해 주세요.',
        ),
      CallAnalysisStatus.completed => (LucideIcons.check, ''),
    };
    return Scaffold(
      backgroundColor: scenarioCallResultBackground(context),
      appBar: scenarioCallResultAppBar(
        context,
        title: '연습 마무리',
        showBack: canAct,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: scenarioCallResultPadding,
          children: [
            ScenarioCallResultStatus(
              title: analysis.feedbackError == 'generation_failed'
                  ? '피드백을 만들지 못했어요'
                  : analysis.statusMessage,
              detail: detail,
              icon: icon,
              waiting: waiting,
            ),
            if (canAct) ...[
              const SizedBox(height: AppSizes.md),
              if (analysis.conversationId?.isNotEmpty == true) ...[
                FilledButton(
                  style: scenarioCallResultPrimaryStyle(context),
                  onPressed: () {
                    if (!_isCurrentOwner() ||
                        ref.read(callAnalysisProvider).status !=
                            CallAnalysisStatus.error) {
                      return;
                    }
                    unawaited(ref.read(callAnalysisProvider.notifier).retry());
                  },
                  child: Text(isSaved ? '피드백 다시 만들기' : '기록 다시 저장하기'),
                ),
                const SizedBox(height: AppSizes.sm),
              ],
              OutlinedButton(
                style: scenarioCallResultSecondaryStyle(context),
                onPressed: _leaveAnalysis,
                child: const Text('돌아가기'),
              ),
            ],
          ],
        ),
      ),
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
    ref.watch(currentAccountIdProvider);
    if (!_isCurrentOwner()) {
      return Scaffold(
        appBar: AppBar(title: const Text('연습 마무리')),
        body: const Center(child: Text('계정이 바뀌었어요. 기록을 다시 열어 주세요.')),
      );
    }
    final theme = Theme.of(context);
    final currentAnalysis = ref.watch(callAnalysisProvider);
    final analysis = _analysisController == null
        ? _isScenarioPractice && widget.request.recordSaved
            ? const CallAnalysisState(
                statusMessage: '피드백을 만들고 있어요',
                recordSaved: true,
              )
            : const CallAnalysisState()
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

    if (_isScenarioPractice) {
      return PopScope(
        canPop: !waiting,
        child: _buildScenarioResult(analysis, waiting),
      );
    }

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
                        onPressed: () {
                          if (_isCurrentOwner()) {
                            unawaited(ref
                                .read(callAnalysisProvider.notifier)
                                .retry());
                          }
                        },
                        child: Text(
                          analysis.recordSaved ? '피드백 다시 만들기' : '기록 다시 저장하기',
                        ),
                      ),
                    ],
                    TextButton(
                      onPressed: _leaveAnalysis,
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
