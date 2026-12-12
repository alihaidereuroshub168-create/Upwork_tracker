import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_notification.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Both watched up front (Riverpod rule: no watch inside a branch).
    // The list itself is already scoped to the signed-in user; only the
    // chrome differs: admins get the Admin Panel drawer, employees get a
    // plain "My Notifications" screen with a back button.
    final profile = ref.watch(currentAppUserProvider);
    final isAdmin = profile.value?.isAdmin ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(isAdmin ? 'Notifications' : 'My Notifications'),
      ),
      // Employees must never see admin navigation from here.
      drawer: isAdmin
          ? const AppDrawer(currentRoute: AppRoutes.notifications)
          : null,
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load profile: $error')),
        data: (user) {
          if (user == null) {
            return const Center(child: Text('Sign in to view notifications.'));
          }
          return ref.watch(myNotificationsProvider(user.id)).when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(
                    child: Text('Could not load notifications: $error')),
                data: (notifications) {
                  if (notifications.isEmpty) {
                    return const EmptyState(
                      icon: Icons.notifications_none,
                      title: 'No notifications yet',
                      body:
                          'Approvals, releases and reminders will appear here.',
                    );
                  }
                  final unread =
                      notifications.where((n) => !n.isRead).length;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Text('$unread unread', style: AppText.small),
                            const Spacer(),
                            TextButton(
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(supabaseServiceProvider)
                                      .markAllNotificationsRead(user.id);
                                } catch (error) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            'Could not update notifications: $error'),
                                      ),
                                    );
                                  }
                                }
                              },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                              ),
                              child: const Text('Mark all as read'),
                            ),
                          ],
                        ),
                      ),
                      for (final notification in notifications)
                        _NotificationCard(notification: notification),
                      const SizedBox(height: 14),
                      PillButton(
                        label: isAdmin
                            ? 'Open trackers'
                            : 'Browse available trackers',
                        icon: Icons.gps_fixed,
                        variant: PillButtonVariant.tonal,
                        onPressed: () => Navigator.pushNamed(
                          context,
                          isAdmin
                              ? AppRoutes.trackerManagement
                              : AppRoutes.availableTrackers,
                        ),
                      ),
                    ],
                  );
                },
              );
        },
      ),
    );
  }
}

class _NotificationCard extends ConsumerWidget {
  final AppNotification notification;

  const _NotificationCard({required this.notification});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = !notification.isRead;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: unread
          ? () async {
              try {
                await ref
                    .read(supabaseServiceProvider)
                    .markNotificationRead(notification.id);
              } catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Could not mark as read: $error')),
                  );
                }
              }
            }
          : null,
      child: Opacity(
        opacity: unread ? 1 : 0.72,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(icon: _iconForType(notification.type)),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    notification.body,
                    style: AppText.small.copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    formatDayTime(notification.createdAt),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (unread)
              Container(
                margin: const EdgeInsets.only(top: 7, left: 8),
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: AppColors.teal,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

IconData _iconForType(String type) {
  switch (type) {
    case 'request':
      return Icons.inbox;
    case 'approval':
      return Icons.check_circle_outline;
    case 'rejection':
      return Icons.cancel_outlined;
    case 'no_response':
      return Icons.notification_important_outlined;
    case 'release':
      return Icons.lock_open;
    case 'reminder':
      return Icons.alarm;
    case 'session_start':
      return Icons.play_circle_outline;
    case 'session_end':
      return Icons.stop_circle_outlined;
    case 'want_request_admin':
      return Icons.swap_horiz;
    default:
      return Icons.notifications_none;
  }
}
