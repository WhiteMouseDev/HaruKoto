import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../shared/widgets/app_sheet_handle.dart';
import '../../../shared/widgets/haru_button_styles.dart';
import '../providers/voice_call_session_provider.dart';
import '../data/models/conversation_journey_episode.dart';
import '../data/models/scenario_model.dart';
import '../data/gemini_live_service.dart';
import '../../../core/network/api_exception.dart';
import 'widgets/voice_call_help_sheet.dart';
import 'call_analysis_launch.dart';
import 'conversation_feedback_launch.dart';
import 'widgets/call_waveform.dart';
import 'widgets/scenario_voice_call_view.dart';

class VoiceCallPage extends ConsumerStatefulWidget {
  final String? scenarioId;
  final ScenarioModel? scenario;
  final String? characterId;
  final String? characterName;
  final String? avatarUrl;

  const VoiceCallPage({
    super.key,
    this.scenarioId,
    this.scenario,
    this.characterId,
    this.characterName,
    this.avatarUrl,
  });

  @override
  ConsumerState<VoiceCallPage> createState() => _VoiceCallPageState();
}

class _VoiceCallPageState extends ConsumerState<VoiceCallPage>
    with WidgetsBindingObserver {
  ProviderContainer? _container;
  bool _allowPop = false;
  bool _confirmingEnd = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(voiceCallSessionProvider.notifier).setAppActive(
            WidgetsBinding.instance.lifecycleState == null ||
                WidgetsBinding.instance.lifecycleState ==
                    AppLifecycleState.resumed,
          );
      unawaited(ref.read(voiceCallSessionProvider.notifier).initialize(
            VoiceCallSessionRequest(
              scenarioId: widget.scenarioId,
              characterId: widget.characterId,
              characterName: widget.characterName,
            ),
          ));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    ref
        .read(voiceCallSessionProvider.notifier)
        .setAppActive(state == AppLifecycleState.resumed);
  }

  Future<void> _resumeMicrophone() async {
    final resumed =
        await ref.read(voiceCallSessionProvider.notifier).resumeMicrophone();
    if (!mounted || resumed) return;
    final session = ref.read(voiceCallSessionProvider);
    if (!session.isConnected ||
        !session.isAppActive ||
        !session.microphoneInterrupted ||
        session.resumingMicrophone) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('마이크를 다시 연결하지 못했어요. 잠시 후 다시 시도해 주세요.'),
    ));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container ??= ProviderScope.containerOf(context, listen: false);
  }

  Future<void> _endCall() async {
    final result = await ref.read(voiceCallSessionProvider.notifier).endCall();
    if (!mounted || result.ignored) return;

    final analysisRequest = result.analysisRequest;
    if (analysisRequest == null) {
      final feedbackError = result.feedbackError;
      if (feedbackError != null) {
        final navigator = Navigator.of(context);
        openConversationFeedbackPage(
          context,
          conversationId:
              'local-voice-call-${DateTime.now().millisecondsSinceEpoch}',
          initialFeedbackError: feedbackError,
          isScenarioPractice: widget.scenarioId != null,
          onRetryVoiceCall: () {
            navigator.pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => VoiceCallPage(
                  scenarioId: widget.scenarioId,
                  scenario: widget.scenario,
                  characterId: widget.characterId,
                  characterName: widget.characterName,
                  avatarUrl: widget.avatarUrl,
                ),
              ),
            );
          },
          replace: true,
        );
        return;
      }
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }

    openCallAnalysisPage(context, analysisRequest);
  }

  Future<void> _confirmScenarioEnd() async {
    final session = ref.read(voiceCallSessionProvider);
    if (_confirmingEnd ||
        session.status == VoiceCallStatus.ending ||
        session.status == VoiceCallStatus.ended) {
      return;
    }
    _confirmingEnd = true;
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    try {
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: false,
        backgroundColor:
            light ? AppColors.lightBackground : AppColors.darkBackground,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppSheetHandle.todayStudy(),
                const SizedBox(height: 14),
                const Text('연습을 종료할까요?', style: HaruTypography.krTitle3),
                const SizedBox(height: 6),
                Text(
                  session.hasConnected
                      ? '지금까지의 대화를 연습 기록에 저장해요.'
                      : '연결을 중단하고 이전 화면으로 돌아가요.',
                  style: HaruTypography.krBody3
                      .copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(sheetContext).pop(false),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          shape: const StadiumBorder(),
                          textStyle: HaruTypography.krRegularButton,
                        ),
                        child: const Text('계속 연습', textAlign: TextAlign.center),
                      ),
                    ),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(sheetContext).pop(true),
                        style: HaruButtonStyles.primary(sheetContext,
                                size: HaruButtonSize.regular)
                            .copyWith(
                          backgroundColor: WidgetStatePropertyAll(light
                              ? AppColors.primaryButton
                              : const Color(0xFFB93153)),
                          foregroundColor:
                              const WidgetStatePropertyAll(Colors.white),
                        ),
                        child: const Text('연습 종료', textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (mounted && confirmed == true) await _endCall();
    } finally {
      _confirmingEnd = false;
    }
  }

  Future<void> _showHelp() async {
    final session = ref.read(voiceCallSessionProvider);
    if (!session.isConnected) return;
    final controller = ref.read(voiceCallSessionProvider.notifier);
    final isPractice = widget.scenarioId != null;
    final light = Theme.of(context).brightness == Brightness.light;
    final wasMuted = session.isMuted;
    controller.setMuted(true);
    final action = await showModalBottomSheet<GeminiLiveHelpAction>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: isPractice ? false : null,
      backgroundColor: isPractice
          ? light
              ? AppColors.lightBackground
              : AppColors.darkBackground
          : null,
      shape: isPractice
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            )
          : null,
      builder: (_) => VoiceCallHelpSheet(
        caption: session.currentAiText,
        isPractice: isPractice,
        journeyEpisode: tokyoFirstDayEpisodeFor(widget.scenarioId),
      ),
    );
    if (!mounted) return;
    controller.setMuted(wasMuted);
    if (action == null) return;
    final sent =
        await controller.requestHelp(action, targetText: session.currentAiText);
    if (!mounted) return;
    if (!sent) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            const ApiException(message: '연결을 확인한 뒤 다시 요청해 주세요.').userMessage),
      ));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final container = _container;
    if (container != null) {
      container.invalidate(voiceCallSessionProvider);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(voiceCallSessionProvider);
    if (widget.scenarioId == null) return _buildFriendCall(context, session);
    final light = Theme.of(context).brightness == Brightness.light;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: _allowPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_confirmScenarioEnd());
        },
        child: ScenarioVoiceCallView(
          session: session,
          scenario: widget.scenario,
          episode: tokyoFirstDayEpisodeFor(widget.scenarioId),
          onToggleMute: () =>
              ref.read(voiceCallSessionProvider.notifier).toggleMute(),
          onHelp: _showHelp,
          onToggleCaption: () =>
              ref.read(voiceCallSessionProvider.notifier).toggleSubtitle(),
          onEnd: _confirmScenarioEnd,
          onResumeMicrophone: _resumeMicrophone,
          onRetry: () =>
              unawaited(ref.read(voiceCallSessionProvider.notifier).retry()),
          onSave: _endCall,
        ),
      ),
    );
  }

  Widget _buildFriendCall(
    BuildContext context,
    VoiceCallSessionState session,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final background = light ? AppColors.redesignSurface : colors.surface;
    final surface = light ? AppColors.lightCard : colors.surfaceContainerLow;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final muted =
        light ? AppColors.redesignMutedForeground : colors.onSurfaceVariant;
    final outline = light ? AppColors.redesignOutline : colors.outline;
    final control =
        light ? AppColors.redesignControl : colors.surfaceContainerHigh;
    final selected = light ? AppColors.sakuraTrack : AppColors.sakuraContainer;
    const selectedForeground = AppColors.sakuraOn;
    final role = widget.scenario?.aiRole;
    final roleName =
        role != null && role.isNotEmpty ? role : widget.characterName ?? '하루';
    final scenarioTitle = widget.scenario?.title;
    final hasCallControls = session.isConnected || session.hasConnected;
    final reconnecting =
        session.status == VoiceCallStatus.connecting && session.hasConnected;
    final ending = session.status == VoiceCallStatus.ending ||
        session.status == VoiceCallStatus.ended;
    final needsMicrophoneRecovery =
        session.isConnected && session.microphoneInterrupted;
    final canRequestHelp = session.isConnected && session.isAppActive;
    final canChangeMute = canRequestHelp && !needsMicrophoneRecovery;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: _allowPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_endCall());
        },
        child: Scaffold(
          backgroundColor: background,
          body: SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: '뒤로',
                      onPressed: _endCall,
                      icon: Icon(LucideIcons.arrowLeft, color: foreground),
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          roleName,
                          style: HaruTypography.krTitle2
                              .copyWith(color: foreground),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(width: kMinInteractiveDimension),
                  ],
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.pageHorizontal,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(
                                top: AppSizes.xs,
                                bottom: AppSizes.md,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (scenarioTitle != null &&
                                      scenarioTitle.isNotEmpty) ...[
                                    Text(
                                      scenarioTitle,
                                      style: HaruTypography.krBody3
                                          .copyWith(color: muted),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: AppSizes.gap),
                                  ],
                                  if (hasCallControls) ...[
                                    Center(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: control,
                                          borderRadius: BorderRadius.circular(
                                              AppSizes.radiusFull),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: AppSizes.gap,
                                              vertical: AppSizes.xs),
                                          child: Text(
                                            session.isConnected
                                                ? '통화 중 · ${session.formattedDuration}'
                                                : '경과 시간 · ${session.formattedDuration}',
                                            textAlign: TextAlign.center,
                                            style: HaruTypography.krPillTab
                                                .copyWith(
                                              color: muted,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures()
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: AppSizes.md),
                                  ],
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      reconnecting
                                          ? '다시 연결하고 있어요'
                                          : session.statusLabel,
                                      style: HaruTypography.krTitle3
                                          .copyWith(color: foreground),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  const SizedBox(height: AppSizes.md),
                                  if (needsMicrophoneRecovery)
                                    _microphoneRecovery(muted)
                                  else
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: surface,
                                        border: Border.all(color: outline),
                                        borderRadius: BorderRadius.circular(
                                            AppSizes.radiusMd),
                                      ),
                                      child: Center(
                                        child: CallWaveformWidget(
                                          mode: session.isMicrophoneInputActive
                                              ? 'listening'
                                              : 'idle',
                                          avatarUrl: widget.avatarUrl,
                                          characterName: widget.characterName,
                                        ),
                                      ),
                                    ),
                                  if (session.errorMessage != null) ...[
                                    const SizedBox(height: AppSizes.md),
                                    _connectionError(session, muted),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (needsMicrophoneRecovery)
                            Padding(
                              padding:
                                  const EdgeInsets.only(bottom: AppSizes.gap),
                              child: Center(
                                child: FilledButton(
                                  onPressed: session.isAppActive &&
                                          !session.resumingMicrophone
                                      ? _resumeMicrophone
                                      : null,
                                  child: Text(session.resumingMicrophone
                                      ? '마이크 연결 중...'
                                      : '마이크 다시 연결'),
                                ),
                              ),
                            ),
                          if (hasCallControls)
                            ConstrainedBox(
                              key: const ValueKey('friend-call-caption'),
                              constraints: BoxConstraints(
                                maxHeight: min(180, constraints.maxHeight / 2),
                              ),
                              child: _caption(
                                session,
                                foreground,
                                muted,
                                surface,
                                outline,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                DecoratedBox(
                  key: const ValueKey('friend-call-footer'),
                  decoration: BoxDecoration(
                    color: surface,
                    border: Border(top: BorderSide(color: outline)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.gap,
                      AppSizes.gap,
                      AppSizes.gap,
                      AppSizes.sm,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (hasCallControls) ...[
                          Expanded(
                            child: _ControlButton(
                              icon: session.isMuted ||
                                      session.microphoneInterrupted
                                  ? LucideIcons.micOff
                                  : LucideIcons.mic,
                              label: session.isMuted ? '음소거 해제' : '음소거',
                              onTap: () => ref
                                  .read(voiceCallSessionProvider.notifier)
                                  .toggleMute(),
                              enabled: canChangeMute,
                              color: session.isMuted ? selected : control,
                              iconColor: session.isMuted
                                  ? selectedForeground
                                  : foreground,
                              labelColor: session.isMuted && light
                                  ? selectedForeground
                                  : muted,
                              toggled: session.isMuted,
                            ),
                          ),
                          Expanded(
                            child: _ControlButton(
                              icon: LucideIcons.lightbulb,
                              label: '도움',
                              onTap: _showHelp,
                              enabled: canRequestHelp,
                              color: control,
                              iconColor: foreground,
                              labelColor: muted,
                            ),
                          ),
                        ],
                        Expanded(
                          child: _ControlButton(
                            icon: Icons.call_end_rounded,
                            label: widget.scenario != null ? '연습 종료' : '통화 종료',
                            onTap: _endCall,
                            enabled: !ending,
                            color: AppColors.primaryButton,
                            iconColor: Colors.white,
                            labelColor: muted,
                          ),
                        ),
                        if (hasCallControls)
                          Expanded(
                            child: _ControlButton(
                              icon: LucideIcons.messageSquare,
                              label: session.showSubtitle ? '자막 켜짐' : '자막 꺼짐',
                              onTap: () => ref
                                  .read(voiceCallSessionProvider.notifier)
                                  .toggleSubtitle(),
                              enabled: !ending,
                              color: session.showSubtitle ? selected : control,
                              iconColor: session.showSubtitle
                                  ? selectedForeground
                                  : foreground,
                              labelColor: session.showSubtitle && light
                                  ? selectedForeground
                                  : muted,
                              toggled: session.showSubtitle,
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
      ),
    );
  }

  Widget _microphoneRecovery(Color muted) {
    return Column(
      children: [
        Icon(LucideIcons.micOff, color: muted, size: AppSizes.iconXl),
        const SizedBox(height: AppSizes.gap),
        Text(
          '마이크 입력이 멈췄어요.\n준비되면 다시 연결해 주세요.',
          textAlign: TextAlign.center,
          style: HaruTypography.krBody3.copyWith(color: muted),
        ),
      ],
    );
  }

  Widget _connectionError(VoiceCallSessionState session, Color muted) {
    return Column(
      children: [
        Text(
          session.errorMessage!,
          style: HaruTypography.krBody3.copyWith(color: muted),
          textAlign: TextAlign.center,
        ),
        if (session.hasConnected) ...[
          const SizedBox(height: AppSizes.gap),
          FilledButton(onPressed: _endCall, child: const Text('지금까지의 대화 저장')),
        ],
        if (session.canRetry && !session.hasConnected) ...[
          const SizedBox(height: AppSizes.gap),
          FilledButton(
            onPressed: () =>
                unawaited(ref.read(voiceCallSessionProvider.notifier).retry()),
            child: const Text('다시 연결'),
          ),
        ],
      ],
    );
  }

  Widget _caption(
    VoiceCallSessionState session,
    Color foreground,
    Color muted,
    Color surface,
    Color outline,
  ) {
    if (!session.showSubtitle) {
      return SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.symmetric(vertical: AppSizes.md),
        child: Text(
          '자막을 끈 상태예요.\n필요하면 아래에서 켤 수 있어요.',
          textAlign: TextAlign.center,
          style: HaruTypography.krBody3.copyWith(color: muted),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          border: Border.all(color: outline),
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        ),
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(AppSizes.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('상대의 말',
                  style: HaruTypography.krPillTab.copyWith(color: muted)),
              const SizedBox(height: AppSizes.sm),
              if (session.currentAiText.isNotEmpty)
                Text(
                  session.currentAiText,
                  style: HaruTypography.jpBody3.copyWith(
                    color: foreground,
                    fontSize: 16,
                    letterSpacing: -0.4,
                  ),
                )
              else
                Text('아직 표시할 자막이 없어요.',
                    style: HaruTypography.krBody3.copyWith(color: muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
    required this.iconColor,
    required this.labelColor,
    this.enabled = true,
    this.toggled,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final Color iconColor;
  final Color labelColor;
  final bool enabled;
  final bool? toggled;

  void _activate() {
    unawaited(HapticService().light());
    onTap();
  }

  @override
  Widget build(BuildContext context) {
    final disabledColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38);
    return Semantics(
      container: true,
      button: true,
      label: label,
      enabled: enabled,
      toggled: toggled,
      onTap: enabled ? _activate : null,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            onTap: enabled ? _activate : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSizes.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Ink(
                    width: AppSizes.buttonHeight,
                    height: AppSizes.buttonHeight,
                    decoration: BoxDecoration(
                      color: enabled ? color : color.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      color: enabled ? iconColor : disabledColor,
                      size: AppSizes.iconLg,
                    ),
                  ),
                  const SizedBox(height: AppSizes.sm),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: HaruTypography.krBody3.copyWith(
                      color: enabled ? labelColor : disabledColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
