import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_notification.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';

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
        actions: [
          TextButton(
            onPressed: () async {
              final user = ref.read(currentAppUserProvider).value;
              if (user == null) return;
              try {
                await ref
                    .read(supabaseServiceProvider)
                    .markAllNotificationsRead(user.id);
              } catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content:
                            Text('Could not update notifications: $error')),
                  );
                }
              }
            },
            child: const Text('Mark all read',
                style: TextStyle(color: Colors.white)),
          ),
        ],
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
                return const Center(
                    child: Text('Sign in to view notifications.'));
              }
              return ref.watch(myNotificationsProvider(user.id)).when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(
                        child: Text('Could not load notifications: $error')),
                    data: (notifications) => notifications.isEmpty
                        ? const Center(child: Text('No notifications yet'))
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: notifications.length,
                            itemBuilder: (context, index) => _NotificationCard(
                              notification: notifications[index],
                            ),
                          ),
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
    return Card(
      color: unread
          ? const Color(0xFF0F766E).withValues(alpha: 0.06)
          : Colors.white,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF0F766E).withValues(alpha: 0.12),
          child: Icon(_iconForType(notification.type),
              color: const Color(0xFF0F766E)),
        ),
        title: Text(notification.title,
            style: TextStyle(
                fontWeight: unread ? FontWeight.bold : FontWeight.normal)),
        subtitle: Text(
            '${notification.body}\n${formatDayTime(notification.createdAt)}'),
        isThreeLine: true,
        trailing: unread
            ? Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Color(0xFF0F766E),
                  shape: BoxShape.circle,
                ),
              )
            : null,
        onTap: unread
            ? () async {
                try {
                  await ref
                      .read(supabaseServiceProvider)
                      .markNotificationRead(notification.id);
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Could not mark as read: $error')),
                    );
                  }
                }
              }
            : null,
      ),
    );
  }
}

IconData _iconForType(String type) {
  switch (type) {
    case 'request':
      return Icons.pending_actions;
    case 'no_response':
      return Icons.notification_important;
    case 'release':
      return Icons.lock_open;
    default:
      return Icons.notifications;
  }
}
