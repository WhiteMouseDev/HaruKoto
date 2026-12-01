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
    if (ref.watch(currentAccountIdProvider) == null) {
      return const NotificationsResponse(notifications: [], unreadCount: 0);
    }
    return ref.watch(notificationRepositoryProvider).fetchNotifications();
  },
  // First failure stays visible until the user retries.
  retry: (_, __) => null,
);
