import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/section_title.dart';
import '../../widgets/stat_card.dart';

// Wired to Supabase: stat cards count live trackers and pending requests;
// "Recent Activity" shows the latest audit log entries. Layout and text
// unchanged.
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  Widget _quickAction(BuildContext context, IconData icon, String label, String route) {
    return Expanded(
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.pushNamed(context, route),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Icon(icon, color: const Color(0xFF0F766E), size: 28),
                const SizedBox(height: 8),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackersAsync = ref.watch(trackersProvider);
    // Pending count and activity load independently; show 0 / empty while
    // they load instead of blocking the whole dashboard.
    final pendingCount =
        ref.watch(pendingRequestsProvider).value?.length ?? 0;
    final activity = ref.watch(recentAuditLogsProvider).value ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          Stack(
            children: [
              IconButton(icon: const Icon(Icons.notifications), onPressed: () => Navigator.pushNamed(context, AppRoutes.notifications)),
              Positioned(right: 8, top: 8, child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: Colors.amber, shape: BoxShape.circle))),
            ],
          ),
        ],
      ),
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
          final total = trackers.length;
          final available =
              trackers.where((t) => t.isAvailable).length;
          final inUse = trackers
              .where((t) => t.status == TrackerStatus.inUse)
              .length;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Hello, Admin 👋', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                Text('Here is what is happening today', style: TextStyle(color: Colors.grey[600])),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.35,
                  children: [
                    StatCard(label: 'Total Trackers', value: '$total', icon: Icons.gps_fixed, color: const Color(0xFF0F766E)),
                    StatCard(label: 'Available', value: '$available', icon: Icons.check_circle, color: Colors.green),
                    StatCard(label: 'In Use', value: '$inUse', icon: Icons.timelapse, color: Colors.blue),
                    StatCard(label: 'Pending Requests', value: '$pendingCount', icon: Icons.pending_actions, color: Colors.amber),
                  ],
                ),
                const SectionTitle(title: 'Quick Actions'),
                Row(
                  children: [
                    _quickAction(context, Icons.person_add, 'Add Employee', AppRoutes.addEmployee),
                    const SizedBox(width: 8),
                    _quickAction(context, Icons.add_location_alt, 'Add Tracker', AppRoutes.addTracker),
                    const SizedBox(width: 8),
                    _quickAction(context, Icons.pending_actions, 'Requests', AppRoutes.pendingRequests),
                  ],
                ),
                Row(
                  children: [
                    _quickAction(context, Icons.bar_chart, 'Reports', AppRoutes.usageReports),
                    const SizedBox(width: 8),
                    _quickAction(context, Icons.check_circle, 'Availability', AppRoutes.trackerAvailability),
                    const SizedBox(width: 8),
                    _quickAction(context, Icons.settings, 'Settings', AppRoutes.appSettings),
                  ],
                ),
                SectionTitle(title: 'Recent Activity', onSeeAll: () => Navigator.pushNamed(context, AppRoutes.notifications)),
                if (activity.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.history, color: Color(0xFF0F766E)),
                      title: Text('No activity yet.'),
                    ),
                  )
                else
                  ...activity.map((a) => Card(
                        child: ListTile(
                          leading: const Icon(Icons.history,
                              color: Color(0xFF0F766E)),
                          title: Text(a.details),
                        ),
                      )),
              ],
            ),
          );
        },
      ),
    );
  }
}
