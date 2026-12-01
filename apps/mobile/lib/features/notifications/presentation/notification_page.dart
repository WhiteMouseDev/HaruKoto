import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/constants/colors.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/widgets/app_error_retry.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../data/models/notification_model.dart';
import '../providers/notification_provider.dart';

class NotificationPage extends ConsumerWidget {
  const NotificationPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final notificationsAsync = ref.watch(notificationsProvider);

    final accountId = ref.watch(currentAccountIdProvider);

    bool isCurrentAccount() =>
        context.mounted &&
        accountId != null &&
        accountId == ref.read(currentAccountReaderProvider)();

    Future<void> markRead([String? id]) async {
      if (!isCurrentAccount()) return;
      final repository = ref.read(notificationRepositoryProvider);
      try {
        if (id == null) {
          await repository.markAllAsRead();
        } else {
          await repository.markAsRead(id);
        }
      } on Exception catch (error) {
        if (context.mounted && isCurrentAccount()) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(_notificationErrorMessage(error))),
          );
        }
        return;
      }
      if (isCurrentAccount()) ref.invalidate(notificationsProvider);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('알림'),
        actions: [
          if (notificationsAsync.whenOrNull(
                data: (data) => data.unreadCount > 0,
              ) ??
              false)
            IconButton(
              onPressed: markRead,
              icon: const Icon(LucideIcons.checkCheck, size: 20),
              tooltip: '모두 읽음',
            ),
        ],
      ),
      body: notificationsAsync.when(
        skipLoadingOnRefresh:
            notificationsAsync.hasValue && !notificationsAsync.hasError,
        loading: () => Semantics(
          label: '알림을 불러오는 중',
          liveRegion: true,
          child: ExcludeSemantics(
            child: ListView.separated(
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 5,
              separatorBuilder: _buildDivider,
              itemBuilder: (_, index) => _NotificationRow(
                key: ValueKey('notification-placeholder-$index'),
              ),
            ),
          ),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AppErrorRetry(
            message: '알림을 불러오지 못했어요',
            submessage: _notificationErrorMessage(error),
            onRetry: () => ref.invalidate(notificationsProvider),
          ),
        ),
        data: (data) {
          if (data.notifications.isEmpty) return _buildEmpty(theme);
          return ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: data.notifications.length,
            separatorBuilder: _buildDivider,
            itemBuilder: (context, index) {
              final notification = data.notifications[index];
              return _NotificationRow(
                key: ValueKey('notification-row-${notification.id}'),
                notification: notification,
                onTap: notification.isRead
                    ? null
                    : () => markRead(notification.id),
              );
            },
          );
        },
      ),
    );
  }

  static Widget _buildDivider(BuildContext context, int index) =>
      const Divider(height: 1);

  Widget _buildEmpty(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.bellOff,
            size: 48,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          Text(
            '새로운 알림이 없어요',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

String _notificationErrorMessage(Object error) => switch (error) {
      final ApiException exception => exception.userMessage,
      final DioException exception =>
        ApiException.fromDioException(exception).userMessage,
      _ => const ApiException(message: '잠시 후 다시 시도해 주세요.').userMessage,
    };

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    super.key,
    this.notification,
    this.onTap,
  });

  final NotificationModel? notification;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final notification = this.notification;
    final unread = notification != null && !notification.isRead;

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (notification == null)
            const AppSkeletonBlock(width: 36, height: 36, radius: 10)
          else
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _iconBgColor(theme, notification.type),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  _emojiForType(notification),
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _NotificationTextSlot(
                  text: notification?.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  placeholderWidth: 132,
                ),
                const SizedBox(height: 2),
                _NotificationTextSlot(
                  text: notification?.body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurface.withValues(alpha: 0.6),
                  ),
                  maxLines: 2,
                  placeholderWidth: 176,
                ),
                const SizedBox(height: 4),
                _NotificationTextSlot(
                  text: notification == null
                      ? null
                      : _formatRelativeTime(notification.createdAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurface.withValues(alpha: 0.4),
                  ),
                  placeholderWidth: 52,
                ),
              ],
            ),
          ),
          // Reserve the dot space so marking an item read cannot rewrap it.
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 8),
            child: SizedBox(
              width: 8,
              height: 8,
              child: unread
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );

    if (notification == null) return row;
    return InkWell(
      onTap: onTap,
      child: Opacity(opacity: unread ? 1.0 : 0.6, child: row),
    );
  }

  static String _emojiForType(NotificationModel notification) {
    if (notification.emoji != null && notification.emoji!.isNotEmpty) {
      return notification.emoji!;
    }
    switch (notification.type) {
      case 'level_up':
        return '🎉';
      case 'streak':
        return '🔥';
      case 'achievement':
        return '🏆';
      default:
        return '📢';
    }
  }

  static Color _iconBgColor(ThemeData theme, String type) {
    switch (type) {
      case 'level_up':
        return AppColors.notifLevelUp;
      case 'streak':
        return AppColors.notifStreak;
      case 'achievement':
        return AppColors.notifAchievement;
      default:
        return theme.colorScheme.surfaceContainerHigh;
    }
  }

  static String _formatRelativeTime(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.inMinutes < 1) return '방금 전';
    if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
    if (diff.inHours < 24) return '${diff.inHours}시간 전';
    if (diff.inDays < 7) return '${diff.inDays}일 전';
    return '${dateTime.month}월 ${dateTime.day}일';
  }
}

/// Reserves the same text metrics in loaded and placeholder rows, including
/// the two body lines a notification can use after loading.
class _NotificationTextSlot extends StatelessWidget {
  const _NotificationTextSlot({
    required this.text,
    required this.style,
    required this.placeholderWidth,
    this.maxLines,
  });

  final String? text;
  final TextStyle? style;
  final double placeholderWidth;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    return Stack(
      alignment: AlignmentDirectional.topStart,
      children: [
        ExcludeSemantics(
          child: Opacity(
            opacity: 0,
            child: Text(
              maxLines == 2 ? '가\n가' : '가',
              style: style,
              maxLines: maxLines,
            ),
          ),
        ),
        if (text != null)
          Text(
            text,
            style: style,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
          )
        else
          Positioned.fill(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppSkeletonBlock(width: placeholderWidth, height: 8),
            ),
          ),
      ],
    );
  }
}
