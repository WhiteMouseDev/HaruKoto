import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/constants/colors.dart';
import '../../../core/constants/sizes.dart';
import '../../../core/theme/haru_typography.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../data/models/conversation_journey_episode.dart';
import 'widgets/conversation_journey_elements.dart';

enum _ThemeStatus { ready, loading, empty, error, accountChanged }

class ConversationThemePage extends StatelessWidget {
  const ConversationThemePage({
    Key? key,
    required int practicedCount,
    required int totalCount,
    required VoidCallback onOpenTheme,
    VoidCallback? onRetryRefresh,
  }) : this._(
          key: key,
          status: _ThemeStatus.ready,
          practicedCount: practicedCount,
          totalCount: totalCount,
          onOpenTheme: onOpenTheme,
          onRetry: onRetryRefresh,
        );

  const ConversationThemePage.loading({Key? key})
      : this._(key: key, status: _ThemeStatus.loading);

  const ConversationThemePage.empty({Key? key, VoidCallback? onRetryRefresh})
      : this._(
          key: key,
          status: _ThemeStatus.empty,
          onRetry: onRetryRefresh,
        );

  const ConversationThemePage.error({Key? key, required VoidCallback onRetry})
      : this._(key: key, status: _ThemeStatus.error, onRetry: onRetry);

  const ConversationThemePage.accountChanged({Key? key})
      : this._(key: key, status: _ThemeStatus.accountChanged);

  const ConversationThemePage._({
    super.key,
    required _ThemeStatus status,
    this.practicedCount = 0,
    this.totalCount = 0,
    this.onOpenTheme,
    this.onRetry,
  }) : _status = status;

  final _ThemeStatus _status;
  final int practicedCount;
  final int totalCount;
  final VoidCallback? onOpenTheme;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    final foreground = light ? AppColors.redesignForeground : colors.onSurface;
    final surface = light ? Colors.white : colors.surface;
    final outline = light ? AppColors.redesignOutline : colors.outlineVariant;
    final badge =
        light ? AppColors.redesignVocabulary : AppColors.sakuraContainer;
    final titleStyle = HaruTypography.krTitle2.copyWith(color: foreground);
    final openTheme = onOpenTheme;
    final retry = onRetry;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: surface,
        body: SafeArea(
          minimum: const EdgeInsets.only(top: 50),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: AppSizes.pageHorizontal,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        child: IconButton(
                          key: const ValueKey('conversation-theme-back'),
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          alignment: AlignmentDirectional.centerEnd,
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSizes.sm,
                          ),
                          onPressed: () => Navigator.maybePop(context),
                          icon: Icon(
                            LucideIcons.arrowLeft,
                            size: AppSizes.iconLg,
                            color: foreground,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Semantics(
                          header: true,
                          namesRoute: true,
                          child: Text('회화 테마', style: titleStyle),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.pageHorizontal,
                    AppSizes.xs,
                    AppSizes.pageHorizontal,
                    AppSizes.lg,
                  ),
                  children: [
                    if (_status == _ThemeStatus.loading) const _ThemeLoading(),
                    if (_status == _ThemeStatus.empty) ...[
                      Text(
                        '0개',
                        style: HaruTypography.krBody3.copyWith(
                          color: foreground,
                        ),
                      ),
                      const SizedBox(height: AppSizes.sm),
                      _ThemeStatusCard(
                        key: const ValueKey('conversation-theme-empty'),
                        icon: LucideIcons.messagesSquare,
                        message: retry == null
                            ? '지금 연습할 회화 테마가 없어요'
                            : '최근 확인한 테마가 없어요. 최신 확인에 실패했어요.',
                        onRetry: retry,
                      ),
                    ],
                    if (_status == _ThemeStatus.error)
                      _ThemeStatusCard(
                        key: const ValueKey('conversation-theme-error'),
                        icon: LucideIcons.cloudOff,
                        message: '회화 테마를 불러오지 못했어요',
                        onRetry: retry,
                      ),
                    if (_status == _ThemeStatus.accountChanged)
                      const _ThemeStatusCard(
                        key: ValueKey('conversation-theme-account-changed'),
                        icon: LucideIcons.user,
                        message: '계정이 바뀌었어요. 회화 테마를 다시 열어 주세요.',
                      ),
                    if (openTheme != null) ...[
                      Text(
                        '1개',
                        style: HaruTypography.krBody3.copyWith(
                          color: foreground,
                        ),
                      ),
                      const SizedBox(height: AppSizes.sm),
                      OutlinedButton(
                        key: const ValueKey(
                            'conversation-theme-tokyo-first-day'),
                        onPressed: openTheme,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: surface,
                          foregroundColor: foreground,
                          side: BorderSide(color: outline),
                          padding: const EdgeInsets.all(AppSizes.md + 1),
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(AppSizes.gap),
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: AppSizes.sm,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: badge,
                                  shape: const StadiumBorder(),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSizes.sm,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    '첫 말하기 연습',
                                    style: HaruTypography.krPillTab.copyWith(
                                      fontSize: 12,
                                      letterSpacing: -0.3,
                                      color: light
                                          ? Colors.white
                                          : AppColors.sakuraOn,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Text(tokyoFirstDayTitle, style: titleStyle),
                            ConversationJourneyProgressSummary(
                              practicedCount: practicedCount,
                              totalCount: totalCount,
                              filled: true,
                            ),
                          ],
                        ),
                      ),
                      if (retry != null) ...[
                        const SizedBox(height: AppSizes.sm),
                        _ThemeStatusCard(
                          key: const ValueKey(
                            'conversation-theme-refresh-error',
                          ),
                          icon: LucideIcons.cloudOff,
                          message: '최신 정보를 불러오지 못했어요',
                          retryKey: const ValueKey(
                            'conversation-theme-refresh-retry',
                          ),
                          onRetry: retry,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeLoading extends StatelessWidget {
  const _ThemeLoading();

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    return Semantics(
      key: const ValueKey('conversation-theme-loading'),
      container: true,
      liveRegion: true,
      label: '회화 테마를 불러오는 중',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSkeletonBlock(
              width: 32,
              height: scale.scale(HaruTypography.krBody3.fontSize!) *
                  HaruTypography.krBody3.height!,
            ),
            const SizedBox(height: AppSizes.sm),
            AppSkeletonBlock(
              width: double.infinity,
              height: 60 + scale.scale(71),
              radius: AppSizes.gap,
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeStatusCard extends StatelessWidget {
  const _ThemeStatusCard({
    super.key,
    required this.icon,
    required this.message,
    this.retryKey = const ValueKey('conversation-theme-retry'),
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final Key retryKey;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final retry = onRetry;
    return AppCard.compactSurface(
      darkSurface: colors.surfaceContainerHigh,
      child: Column(
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: 24, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSizes.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: HaruTypography.krTitle3.copyWith(color: colors.onSurface),
            ),
          ),
          if (retry != null) ...[
            const SizedBox(height: AppSizes.xs),
            TextButton(
              key: retryKey,
              onPressed: retry,
              child: const Text('다시 시도'),
            ),
          ],
        ],
      ),
    );
  }
}
