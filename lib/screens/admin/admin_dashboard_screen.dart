import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_notification.dart';
import '../../models/app_user.dart';
import '../../models/tracker.dart';
import '../../models/tracker_request.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/section_title.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/ui_kit.dart';

// Dashboard layout follows the approved design: teal gradient header with
// menu/bell/settings, four summary tiles, quick actions, then previews of
// pending requests and live sessions. All values are live Supabase data.
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  Widget _quickAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String route,
  }) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.pushNamed(context, route),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Column(
            children: [
              IconBadge(icon: icon, size: 44, radius: 22),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackersAsync = ref.watch(trackersProvider);
    final employees = ref.watch(allEmployeesProvider).value ?? const <AppUser>[];
    final pending = ref.watch(pendingRequestsProvider).value ??
        const <TrackerRequest>[];
    final sessions =
        ref.watch(activeSessionsProvider).value ?? const <TrackerSession>[];
    final admin = ref.watch(currentAppUserProvider).value;
    final notifications = admin == null
        ? const <AppNotification>[]
        : ref.watch(myNotificationsProvider(admin.id)).value ??
            const <AppNotification>[];
    final unread = notifications.where((n) => !n.isRead).length;
    final employeeNames = {
      for (final employee in employees) employee.id: employee.name
    };

    return Scaffold(
      drawer: const AppDrawer(currentRoute: AppRoutes.adminDashboard),
      body: trackersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not load trackers.\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (trackers) {
          final available = trackers.where((t) => t.isAvailable).length;
          final inUse =
              trackers.where((t) => t.status == TrackerStatus.inUse).length;

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GradientHeader(
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Builder(
                                builder: (context) => IconButton(
                                  icon: const Icon(Icons.menu,
                                      color: Colors.white),
                                  tooltip: 'Open menu',
                                  onPressed: () =>
                                      Scaffold.of(context).openDrawer(),
                                ),
                              ),
                              const Spacer(),
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                        Icons.notifications_none,
                                        color: Colors.white),
                                    tooltip: 'Notifications',
                                    onPressed: () => Navigator.pushNamed(
                                        context, AppRoutes.notifications),
                                  ),
                                  if (unread > 0)
                                    Positioned(
                                      right: 8,
                                      top: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 1),
                                        constraints:
                                            const BoxConstraints(minWidth: 16),
                                        decoration: BoxDecoration(
                                          color: AppColors.red,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '$unread',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              IconButton(
                                icon: const Icon(Icons.tune,
                                    color: Colors.white),
                                tooltip: 'Settings',
                                onPressed: () => Navigator.pushNamed(
                                    context, AppRoutes.appSettings),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Hello, Admin',
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '$inUse trackers in use · $available available · ${pending.length} requests waiting',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color:
                                        Colors.white.withValues(alpha: 0.88),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Two explicit rows instead of a fixed-aspect grid:
                        // the tiles size to their content, so larger system
                        // font scales can never clip the bottom of a card.
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: StatCard(
                                  label: 'Total Employees',
                                  value: '${employees.length}',
                                  icon: Icons.people_outline,
                                  color: AppColors.teal,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: StatCard(
                                  label: 'Total Trackers',
                                  value: '${trackers.length}',
                                  icon: Icons.gps_fixed,
                                  color: AppColors.teal,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment:
                                CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: StatCard(
                                  label: 'Available Now',
                                  value: '$available',
                                  icon: Icons.check_circle_outline,
                                  color: AppColors.teal,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: StatCard(
                                  label: 'Pending Requests',
                                  value: '${pending.length}',
                                  icon: Icons.inbox_outlined,
                                  color: AppColors.teal,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SectionTitle(title: 'Quick actions'),
                        Row(
                          children: [
                            Expanded(
                              child: _quickAction(
                                context,
                                icon: Icons.person_add_alt,
                                label: 'Add Employee',
                                route: AppRoutes.addEmployee,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _quickAction(
                                context,
                                icon: Icons.add_location_alt_outlined,
                                label: 'Add Tracker',
                                route: AppRoutes.addTracker,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _quickAction(
                                context,
                                icon: Icons.timeline,
                                label: 'Sessions',
                                route: AppRoutes.activeSessions,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _quickAction(
                                context,
                                icon: Icons.insert_chart_outlined,
                                label: 'Reports',
                                route: AppRoutes.usageReports,
                              ),
                            ),
                          ],
                        ),
                        SectionTitle(
                          title: 'Pending requests',
                          onSeeAll: () =>
                              Navigator.pushNamed(context, AppRoutes.pendingRequests),
                        ),
                        if (pending.isEmpty)
                          const AppCard(
                            padding: EdgeInsets.symmetric(
                                horizontal: 16, vertical: 18),
                            child: Text(
                              'No pending requests right now.',
                              style: AppText.small,
                            ),
                          )
                        else
                          for (final request in pending.take(2))
                            RowCard(
                              leading: AppAvatar(
                                name: request.employeeName,
                              ),
                              title: request.employeeName,
                              lines: [
                                '${request.trackerName.isNotEmpty ? request.trackerName : 'Tracker'} · ${formatDayTime(request.requestedAt)}',
                              ],
                              trailing: const StatusChip(status: 'Pending'),
                              onTap: () => Navigator.pushNamed(
                                  context, AppRoutes.pendingRequests),
                            ),
                        SectionTitle(
                          title: 'Active sessions',
                          onSeeAll: () => Navigator.pushNamed(
                              context, AppRoutes.activeSessions),
                        ),
                        if (sessions.isEmpty)
                          const AppCard(
                            padding: EdgeInsets.symmetric(
                                horizontal: 16, vertical: 18),
                            child: Text(
                              'No active sessions right now.',
                              style: AppText.small,
                            ),
                          )
                        else
                          for (final session in sessions.take(2))
                            RowCard(
                              leading: const IconBadge(
                                icon: Icons.timeline,
                              ),
                              title: employeeNames[session.employeeId] ??
                                  'Employee',
                              lines: [
                                'Since ${formatDayTime(session.startTime)}',
                              ],
                              trailing: Text(
                                formatDurationShort(session.duration),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                  fontFeatures: [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              onTap: () => Navigator.pushNamed(
                                  context, AppRoutes.activeSessions),
                            ),
                        const SizedBox(height: 22),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
