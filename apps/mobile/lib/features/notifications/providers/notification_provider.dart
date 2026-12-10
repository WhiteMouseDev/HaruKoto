import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/current_account_provider.dart';
import '../../../core/providers/dio_provider.dart';
import '../data/models/notification_model.dart';
import '../data/notification_repository.dart';

final notificationRepositoryProvider = Provider((ref) {
  return NotificationRepository(ref.watch(dioProvider));
});

final notificationsProvider = FutureProvider.autoDispose<NotificationsResponse>(
  (ref) async {
    final owner = ref.watch(currentAccountIdProvider);
    final currentOwner = ref.watch(currentAccountReaderProvider);
    if (owner == null || currentOwner() != owner) {
      return const NotificationsResponse(notifications: [], unreadCount: 0);
    }
    final result =
        await ref.watch(notificationRepositoryProvider).fetchNotifications();
    if (!ref.mounted || currentOwner() != owner) {
      return const NotificationsResponse(notifications: [], unreadCount: 0);
    }
    return result;
  },
  // First failure stays visible until the user retries.
  retry: (_, __) => null,
);
