import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/theme/haru_typography.dart';
import '../../../../shared/widgets/haru_button_styles.dart';
import '../../data/models/conversation_journey_episode.dart';
import '../../data/models/scenario_model.dart';
import '../../providers/voice_call_session_state.dart';
import 'conversation_journey_scene.dart';

const _cardRadius = BorderRadius.all(Radius.circular(12));

class ScenarioVoiceCallView extends StatelessWidget {
  const ScenarioVoiceCallView({
    super.key,
    required this.session,
    required this.scenario,
    required this.episode,
    required this.onToggleMute,
    required this.onHelp,
    required this.onToggleCaption,
    required this.onEnd,
    required this.onResumeMicrophone,
    required this.onRetry,
    required this.onSave,
  });

  final VoiceCallSessionState session;
  final ScenarioModel? scenario;
  final ConversationJourneyEpisode? episode;
  final VoidCallback onToggleMute;
  final VoidCallback onHelp;
  final VoidCallback onToggleCaption;
  final VoidCallback onEnd;
  final VoidCallback onResumeMicrophone;
  final VoidCallback onRetry;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final palette = _CallPalette(Theme.of(context).brightness);
    final turn = _turnCopy(session);
    final controlsReady = session.isConnected &&
        session.isAppActive &&
        session.microphoneStarted &&
        !session.microphoneInterrupted &&
        !session.firstGreetingPlaying;
    final ending = session.status == VoiceCallStatus.ending ||
        session.status == VoiceCallStatus.ended;
    final action = _recoveryAction();
    final suppliedTitle = episode?.title ?? scenario?.title.trim() ?? '';
    final title = suppliedTitle.isEmpty ? '회화 연습' : suppliedTitle;
    final turnCard = _TurnCard(palette: palette, copy: turn, action: action);
    final overview = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Scene(
            palette: palette,
            title: title,
            scenario: scenario,
            episode: episode),
        const SizedBox(height: 16),
        turnCard,
      ],
    );
    final caption = _CaptionCard(
      palette: palette,
      session: session,
      role: scenario?.aiRole,
    );

    return Scaffold(
      backgroundColor: palette.paper,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _CallHeader(
                palette: palette,
                session: session,
                onBack: ending ? null : onEnd),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSizes.pageHorizontal),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    const top = EdgeInsets.only(top: 16);
                    const bottom = SizedBox(height: 20);
                    const gap = SizedBox(height: 12);
                    final largeText =
                        MediaQuery.textScalerOf(context).scale(16) >= 24;
                    final compact =
                        constraints.maxHeight < (largeText ? 640 : 450);
                    if (compact) {
                      // Keep the live turn in view when the scene art and an
                      // enlarged caption would crowd it out of the viewport.
                      return SingleChildScrollView(
                        padding: top,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            turnCard,
                            gap,
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 180),
                              child: caption,
                            ),
                            gap,
                            Text(title,
                                style: HaruTypography.krBody3
                                    .copyWith(color: palette.muted)),
                            bottom,
                          ],
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          child: SingleChildScrollView(
                              padding: top, child: overview),
                        ),
                        gap,
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: min(180, constraints.maxHeight * 0.58),
                          ),
                          child: caption,
                        ),
                        bottom,
                      ],
                    );
                  },
                ),
              ),
            ),
            _CallFooter(
              palette: palette,
              children: [
                _CallControl(
                  palette: palette,
                  icon: Icon(session.isMuted || session.microphoneInterrupted
                      ? LucideIcons.micOff
                      : LucideIcons.mic),
                  label: session.isMuted ? '음소거 해제' : '음소거',
                  selected: session.isMuted,
                  onTap: controlsReady ? onToggleMute : null,
                ),
                _CallControl(
                  palette: palette,
                  icon: const Icon(LucideIcons.lightbulb),
                  label: '도움말',
                  onTap: controlsReady ? onHelp : null,
                ),
                _CallControl(
                  palette: palette,
                  icon: const _CaptionIcon(),
                  label: '자막',
                  selected: session.showSubtitle,
                  onTap: ending ? null : onToggleCaption,
                ),
                _CallControl(
                  palette: palette,
                  icon: const Icon(LucideIcons.phoneOff),
                  label: '연습 종료',
                  destructive: true,
                  onTap: ending ? null : onEnd,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  ({String label, VoidCallback? onTap})? _recoveryAction() {
    if (session.isConnected && session.microphoneInterrupted) {
      return (
        label: session.resumingMicrophone ? '마이크 연결 중…' : '마이크 다시 연결',
        onTap: session.isAppActive && !session.resumingMicrophone
            ? onResumeMicrophone
            : null,
      );
    }
    if (session.status != VoiceCallStatus.error) return null;
    if (session.hasConnected) return (label: '지금까지의 대화 저장', onTap: onSave);
    return session.canRetry ? (label: '다시 연결', onTap: onRetry) : null;
  }
}

class _CallPalette {
  const _CallPalette(this.brightness);

  final Brightness brightness;
  bool get _light => brightness == Brightness.light;

  Color get paper =>
      _light ? AppColors.lightBackground : AppColors.darkBackground;
  Color get surface => _light ? AppColors.redesignSurface : AppColors.darkCard;
  Color get control =>
      _light ? AppColors.redesignControl : const Color(0xFF30304E);
  Color get ink =>
      _light ? AppColors.redesignForeground : const Color(0xFFF8F6FC);
  Color get muted => _light ? const Color(0xFF64646E) : const Color(0xFFBCB9CF);
  Color get outline =>
      _light ? AppColors.redesignOutline : const Color(0xFF3C3B54);
  Color get blush => _light ? const Color(0xFFFFF0F3) : const Color(0xFF4D2B3D);
  Color get selected =>
      _light ? AppColors.sakuraTrack : const Color(0xFF593147);
  Color get roseInk => _light ? AppColors.sakuraOn : const Color(0xFFFFBFCD);
  Color get end => _light ? AppColors.primaryButton : const Color(0xFFB93153);
  Color get shadow =>
      _light ? const Color(0x102A2A37) : const Color(0x45000000);
}

class _CallHeader extends StatelessWidget {
  const _CallHeader(
      {required this.palette, required this.session, required this.onBack});

  final _CallPalette palette;
  final VoiceCallSessionState session;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: palette.outline))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: '뒤로 가기',
                    onPressed: onBack,
                    iconSize: 16,
                    color: palette.ink,
                    icon: const Icon(LucideIcons.arrowLeft),
                  ),
                ),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    '실전회화',
                    textAlign: TextAlign.center,
                    style: HaruTypography.krTitle3.copyWith(
                      fontSize: 16,
                      letterSpacing: -0.4,
                      color: palette.ink,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Semantics(
                        label: '통화 시간 ${session.formattedDuration}',
                        excludeSemantics: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: palette.control,
                            borderRadius:
                                BorderRadius.circular(AppSizes.radiusFull),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            child: Row(
                              children: [
                                Icon(LucideIcons.clock3,
                                    size: 16, color: palette.muted),
                                const SizedBox(width: 4),
                                Text(
                                  session.formattedDuration,
                                  style: HaruTypography.krPillTab.copyWith(
                                    fontSize: 12,
                                    letterSpacing: 0,
                                    height: 1.5,
                                    color: palette.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Scene extends StatelessWidget {
  const _Scene(
      {required this.palette,
      required this.title,
      required this.scenario,
      required this.episode});

  final _CallPalette palette;
  final String title;
  final ScenarioModel? scenario;
  final ConversationJourneyEpisode? episode;

  @override
  Widget build(BuildContext context) {
    final scene = episode;
    final situation = scenario?.situation.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (scene != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: palette.selected,
              borderRadius: BorderRadius.circular(AppSizes.radiusFull),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              child: Text(
                tokyoFirstDayTitle,
                style: HaruTypography.krBody3.copyWith(
                  color: palette.roseInk,
                  fontSize: 12,
                  letterSpacing: -0.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
        ],
        Semantics(
          header: true,
          child: Text(
            title,
            style: HaruTypography.krTitle2.copyWith(color: palette.ink),
          ),
        ),
        if (scene != null) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: _cardRadius,
            child: ConversationJourneyScene(
              episodeNumber: scene.number,
              height: 148,
              alignment: const Alignment(0, -0.24),
            ),
          ),
        ] else if (situation.isNotEmpty) ...[
          const SizedBox(height: 7),
          Text(situation,
              style: HaruTypography.krBody3.copyWith(color: palette.muted)),
        ],
      ],
    );
  }
}

typedef _TurnCopy = ({String title, String note, IconData icon, bool ready});

_TurnCopy _turnCopy(VoiceCallSessionState session) {
  final (title, note, icon) = switch (session.status) {
    VoiceCallStatus.connecting when session.hasConnected => (
        '다시 연결하고 있어요',
        '연결이 돌아오면 연습을 이어갈 수 있어요',
        LucideIcons.refreshCw,
      ),
    VoiceCallStatus.connecting => (
        '연결하고 있어요',
        '연결되면 상대가 먼저 인사해요',
        LucideIcons.moreHorizontal,
      ),
    VoiceCallStatus.connected when session.microphoneInterrupted => (
        '마이크 일시중지',
        '준비되면 마이크를 다시 연결해 주세요',
        LucideIcons.micOff,
      ),
    VoiceCallStatus.connected when session.firstGreetingPlaying => (
        '첫 인사를 듣는 중',
        '인사가 끝나면 마이크가 켜져요',
        LucideIcons.volume2,
      ),
    VoiceCallStatus.connected when session.receivingAiText => (
        '답변을 받고 있어요',
        '잠시 기다려 주세요',
        LucideIcons.moreHorizontal,
      ),
    VoiceCallStatus.connected when session.isMuted => (
        '마이크가 꺼져 있어요',
        '음소거를 해제하면 다시 말할 수 있어요',
        LucideIcons.micOff,
      ),
    VoiceCallStatus.connected
        when session.isMicrophoneInputActive &&
            session.firstGreetingPlaybackConfirmed =>
      (
        '이제 말해도 좋아요',
        '마이크가 켜져 있어요',
        LucideIcons.mic,
      ),
    VoiceCallStatus.connected when session.isMicrophoneInputActive => (
        '마이크가 켜져 있어요',
        '일본어로 대화를 이어가 보세요',
        LucideIcons.mic,
      ),
    VoiceCallStatus.connected => (
        '연결됨',
        '마이크를 준비하고 있어요',
        LucideIcons.moreHorizontal,
      ),
    VoiceCallStatus.ending => ('연습을 마무리하고 있어요', '', LucideIcons.moreHorizontal),
    VoiceCallStatus.ended => ('연습을 마쳤어요', '', LucideIcons.check),
    VoiceCallStatus.error => (
        '연결을 마치지 못했어요',
        session.errorMessage ?? '',
        LucideIcons.alertCircle
      ),
  };
  return (title: title, note: note, icon: icon, ready: title == '이제 말해도 좋아요');
}

class _TurnCard extends StatelessWidget {
  const _TurnCard(
      {required this.palette, required this.copy, required this.action});

  final _CallPalette palette;
  final _TurnCopy copy;
  final ({String label, VoidCallback? onTap})? action;

  @override
  Widget build(BuildContext context) {
    final recovery = action;
    return Container(
      key: const ValueKey('scenario-call-status'),
      constraints: const BoxConstraints(minHeight: 75),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: copy.ready ? palette.blush : palette.surface,
        borderRadius: _cardRadius,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: copy.ready ? palette.selected : palette.paper,
                  border: copy.ready
                      ? Border.all(
                          color: AppColors.brandPink.withValues(alpha: 0.55))
                      : null,
                ),
                child: Icon(copy.icon,
                    size: 16,
                    color: copy.ready ? palette.roseInk : palette.muted),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(copy.title,
                          style: HaruTypography.krTitle3.copyWith(
                            color: palette.ink,
                            fontSize: 16,
                            letterSpacing: -0.4,
                          )),
                      if (copy.note.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(copy.note,
                            style: HaruTypography.krBody3
                                .copyWith(color: palette.muted)),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (recovery != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                  onPressed: recovery.onTap, child: Text(recovery.label)),
            ),
          ],
        ],
      ),
    );
  }
}

class _CaptionCard extends StatelessWidget {
  const _CaptionCard(
      {required this.palette, required this.session, required this.role});

  static final _sentenceEnd = RegExp(r'([。！？])[ \t]*(?=[^\s」』）】。！？])');

  final _CallPalette palette;
  final VoiceCallSessionState session;
  final String? role;

  @override
  Widget build(BuildContext context) {
    final speaker = role?.trim() ?? '';
    final caption = session.currentAiText.trim();
    final note = !session.showSubtitle
        ? '자막이 꺼져 있어요.'
        : session.status == VoiceCallStatus.connecting && !session.hasConnected
            ? '연결되면 상대의 말이 여기에 표시돼요.'
            : '아직 표시할 자막이 없어요.';
    return Container(
      key: const ValueKey('scenario-call-caption'),
      constraints: const BoxConstraints(minHeight: 114),
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 14),
      decoration: BoxDecoration(
        color: palette.paper,
        border: Border.all(color: palette.outline),
        borderRadius: _cardRadius,
      ),
      child: SingleChildScrollView(
        primary: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                      color: palette.blush,
                      borderRadius: BorderRadius.circular(7)),
                  child: Icon(LucideIcons.messageCircle,
                      size: 16, color: palette.roseInk),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text.rich(
                    TextSpan(text: '상대의 말', children: [
                      if (speaker.isNotEmpty)
                        TextSpan(
                            text: ' · $speaker',
                            style: TextStyle(
                                color: palette.muted,
                                fontWeight: FontWeight.w400)),
                    ]),
                    style: HaruTypography.krBody3.copyWith(
                        color: palette.ink, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (session.showSubtitle && caption.isNotEmpty)
              Text(
                caption.replaceAllMapped(
                    _sentenceEnd, (match) => '${match[1]}\n'),
                locale: const Locale('ja'),
                style: HaruTypography.jpBody3.copyWith(
                    color: palette.ink, fontSize: 16, letterSpacing: -0.4),
              )
            else
              Text(note,
                  style: HaruTypography.krCompactButton.copyWith(
                    color: palette.muted,
                    fontWeight: FontWeight.w400,
                    height: 1.5,
                  )),
          ],
        ),
      ),
    );
  }
}

class _CallFooter extends StatelessWidget {
  const _CallFooter({required this.palette, required this.children});

  final _CallPalette palette;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey('scenario-call-footer'),
      decoration: BoxDecoration(
        color: palette.paper,
        border: Border(top: BorderSide(color: palette.outline)),
        boxShadow: [
          BoxShadow(
              color: palette.shadow, offset: const Offset(0, -4), blurRadius: 8)
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 9),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              for (final control in children) Expanded(child: control)
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatefulWidget {
  const _CallControl({
    required this.palette,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected,
    this.destructive = false,
  });

  final _CallPalette palette;
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final bool? selected;
  final bool destructive;

  @override
  State<_CallControl> createState() => _CallControlState();
}

class _CallControlState extends State<_CallControl> {
  bool _pressed = false;

  void _activate() {
    unawaited(HapticService().light());
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final enabled = widget.onTap != null;
    final selected = widget.selected ?? false;
    final iconInk = widget.destructive
        ? Colors.white
        : selected
            ? palette.roseInk
            : palette.ink;
    final fill = widget.destructive
        ? palette.end
        : selected
            ? palette.selected
            : palette.control;
    final animate = !MediaQuery.disableAnimationsOf(context);
    final compactLabel = MediaQuery.sizeOf(context).width < 360 &&
        MediaQuery.textScalerOf(context).scale(12) >= 18;
    final label =
        compactLabel ? widget.label.replaceFirst(' ', '\n') : widget.label;
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      enabled: enabled,
      toggled: widget.selected,
      onTap: enabled ? _activate : null,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? _activate : null,
            onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
            borderRadius: _cardRadius,
            overlayColor: HaruButtonStyles.pressOverlay(palette.ink),
            splashFactory: NoSplash.splashFactory,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 66),
              child: Column(
                children: [
                  AnimatedScale(
                    scale: animate && enabled && _pressed ? 0.94 : 1,
                    duration: animate
                        ? const Duration(milliseconds: 110)
                        : Duration.zero,
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: enabled ? fill : fill.withValues(alpha: 0.45),
                      ),
                      child: IconTheme(
                        data: IconThemeData(
                          size: 16,
                          color: enabled
                              ? iconInk
                              : iconInk.withValues(alpha: 0.48),
                        ),
                        child: widget.icon,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: HaruTypography.krPillTab.copyWith(
                      fontSize: 12,
                      letterSpacing: -0.3,
                      height: 1.35,
                      color:
                          (widget.destructive ? palette.roseInk : palette.ink)
                              .withValues(alpha: enabled ? 1 : 0.48),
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

class _CaptionIcon extends StatelessWidget {
  const _CaptionIcon();

  // The approved design uses Lucide's rectangular Captions icon. The icon
  // font's Subtitles glyph has a speech-bubble outline.
  static const _svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"
  stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
  <rect width="18" height="14" x="3" y="5" rx="2"/>
  <path d="M7 15h4M15 15h2M7 11h2M13 11h4"/>
</svg>
''';

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return SvgPicture.string(
      _svg,
      width: theme.size,
      height: theme.size,
      theme: SvgTheme(currentColor: theme.color ?? Colors.black),
      excludeFromSemantics: true,
    );
  }
}
