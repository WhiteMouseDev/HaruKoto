import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/auth/current_account_provider.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/sizes.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/constants/character_assets.dart';
import '../../../../shared/widgets/app_skeleton.dart';
import '../../data/models/conversation_model.dart';
import '../../providers/chat_provider.dart';
import '../voice_call_record_page.dart';

enum ConversationHistoryMode { practice, friend }

const _historyLoadingRows = 3;
const _historyAvatarSize = 40.0;
const _historyMinHeight =
    _historyLoadingRows * (_historyAvatarSize + AppSizes.gap * 2 + AppSizes.sm);

class ConversationHistoryList extends ConsumerWidget {
  final ConversationHistoryMode mode;

  const ConversationHistoryList({super.key, required this.mode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final historyAsync = ref.watch(chatHistoryProvider);
    final isFriendMode = mode == ConversationHistoryMode.friend;
    final previous = retainedChatRead(historyAsync);
    final owner = previous?.ownerAccountId;
    if (owner != null &&
        (ref.watch(currentAccountIdProvider) != owner ||
            ref.read(currentAccountReaderProvider)() != owner)) {
      return const _HistoryLoading();
    }
    void retry() => ref.invalidate(chatHistoryProvider);

    if (previous == null) {
      if (historyAsync.isLoading || !historyAsync.hasError) {
        return const _HistoryLoading();
      }
      return _HistoryStatus(
        icon: LucideIcons.cloudOff,
        message: '기록을 불러올 수 없습니다.',
        onRetry: retry,
      );
    }

    final filtered = previous.page.history
        .where((item) => item.isFriendCall == isFriendMode)
        .toList();
    final hasOlderRecords = previous.page.nextCursor != null;
    final refreshFailed = historyAsync.hasError && !historyAsync.isLoading;

    if (filtered.isEmpty && !hasOlderRecords) {
      return _HistoryStatus(
        icon: LucideIcons.messageCircle,
        message: '아직 회화 기록이 없어요',
        detail: refreshFailed
            ? '최신 기록을 불러오지 못했어요.'
            : isFriendMode
                ? '친구를 골라 첫 통화를 시작해 보세요'
                : '위 시나리오를 선택해서 첫 회화를 시작해 보세요',
        onRetry: refreshFailed ? retry : null,
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _historyMinHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in filtered)
            _HistoryItem(
              key: ValueKey(item.id),
              item: item,
              ownerAccountId: owner,
              canOpen: () =>
                  owner == null ||
                  ref.read(currentAccountReaderProvider)() == owner,
            ),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
              child: Text(
                '최근 기록에 해당하는 회화가 없어요',
                style: theme.textTheme.bodySmall,
              ),
            ),
          Visibility(
            visible: previous.hasLoadMoreError || refreshFailed,
            maintainSize: true,
            maintainState: true,
            maintainAnimation: true,
            child: Text(
              previous.hasLoadMoreError
                  ? '이전 기록을 불러오지 못했어요.'
                  : '최신 기록을 불러오지 못했어요.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          Visibility(
            visible: refreshFailed || hasOlderRecords,
            maintainSize: true,
            maintainState: true,
            maintainAnimation: true,
            child: TextButton(
              onPressed: previous.isLoadingMore || historyAsync.isLoading
                  ? null
                  : refreshFailed
                      ? retry
                      : () => ref.read(chatHistoryProvider.notifier).loadMore(),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Visibility(
                    visible: false,
                    maintainSize: true,
                    maintainState: true,
                    maintainAnimation: true,
                    child: Text('이전 기록 불러오는 중…', textAlign: TextAlign.center),
                  ),
                  Text(
                    refreshFailed
                        ? '다시 시도'
                        : previous.isLoadingMore
                            ? '이전 기록 불러오는 중…'
                            : '이전 기록 더 보기',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryStatus extends StatelessWidget {
  const _HistoryStatus({
    required this.icon,
    required this.message,
    this.detail,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final String? detail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final detail = this.detail;
    final retry = onRetry;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _historyMinHeight),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSizes.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 36, color: color)),
              const SizedBox(height: AppSizes.gap),
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: AppSizes.xs),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
              ],
              if (retry != null)
                TextButton(onPressed: retry, child: const Text('다시 시도')),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryLoading extends StatelessWidget {
  const _HistoryLoading();

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Semantics(
      container: true,
      liveRegion: true,
      label: '회화 기록 불러오는 중',
      child: ExcludeSemantics(
        child: Column(
          children: List.generate(
            _historyLoadingRows,
            (_) => Padding(
              padding: const EdgeInsets.only(bottom: AppSizes.sm),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(AppSizes.gap),
                  child: Row(
                    children: [
                      AppSkeletonBlock(
                        width: _historyAvatarSize,
                        height: _historyAvatarSize,
                        radius: AppSizes.radiusFull,
                      ),
                      SizedBox(width: AppSizes.gap),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppSkeletonBlock(width: 132, height: 14),
                            SizedBox(height: AppSizes.xs),
                            AppSkeletonBlock(width: 82, height: 10),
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
    );
  }
}

class _HistoryItem extends StatelessWidget {
  final ConversationModel item;
  final String? ownerAccountId;
  final bool Function() canOpen;

  const _HistoryItem({
    super.key,
    required this.item,
    this.ownerAccountId,
    required this.canOpen,
  });

  Widget _buildAvatar(ConversationModel item, bool isVoice) {
    final fallback = Icon(
      isVoice ? LucideIcons.phone : LucideIcons.messageSquare,
      size: 16,
      color: AppColors.primary,
    );
    final localPath = CharacterAssets.pathFor(item.character?.name);
    if (localPath != null) {
      return ClipOval(
        child: Image.asset(
          localPath,
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          frameBuilder: (_, child, frame, loadedSynchronously) =>
              loadedSynchronously || frame != null ? child : fallback,
          errorBuilder: (_, __, ___) => fallback,
        ),
      );
    }
    if (item.character?.avatarUrl != null) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: item.character!.avatarUrl!,
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          placeholder: (_, __) => fallback,
          errorWidget: (_, __, ___) => fallback,
        ),
      );
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isVoice = item.type == 'VOICE';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.sm),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          onTap: () {
            if (!canOpen()) return;
            HapticService().selection();
            if (isVoice) {
              Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => VoiceCallRecordPage(
                      conversation: item, ownerAccountId: ownerAccountId)));
            } else {
              context.go('/chat/${item.id}/feedback');
            }
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Row(
              children: [
                // Icon
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: _buildAvatar(item, isVoice),
                  ),
                ),
                const SizedBox(width: 12),

                // Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.character != null
                            ? '${item.character!.name}와의 통화'
                            : item.scenario?.title ?? '음성 통화',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 4,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(LucideIcons.clock,
                              size: 12,
                              color:
                                  colorScheme.onSurface.withValues(alpha: 0.5)),
                          Text(
                            _formatDate(item.createdAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color:
                                  colorScheme.onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 4),
                            child: Text(
                              '${item.messageCount}턴',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurface
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Score
                if (item.overallScore != null) ...[
                  _ScoreBadge(score: item.overallScore!),
                  const SizedBox(width: 4),
                ],
                Icon(LucideIcons.chevronRight,
                    size: 16,
                    color: colorScheme.onSurface.withValues(alpha: 0.4)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(String dateStr) {
    try {
      final d = DateTime.parse(dateStr).toLocal();
      final month = d.month;
      final day = d.day;
      final hours = d.hour.toString().padLeft(2, '0');
      final mins = d.minute.toString().padLeft(2, '0');
      return '$month/$day $hours:$mins';
    } catch (_) {
      return dateStr;
    }
  }
}

class _ScoreBadge extends StatelessWidget {
  final int score;

  const _ScoreBadge({required this.score});

  @override
  Widget build(BuildContext context) {
    final stars = (score / 100 * 5 * 10).round() / 10;
    final color = score >= 80
        ? AppColors.hkYellowLight
        : score >= 50
            ? AppColors.scoreMid
            : AppColors.overlay(0.5);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(LucideIcons.star, size: 12, color: color),
        const SizedBox(width: 2),
        Text(
          stars.toStringAsFixed(1),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
