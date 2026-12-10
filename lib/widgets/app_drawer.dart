import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../app_routes.dart';
import '../providers/providers.dart';

class AppDrawer extends ConsumerWidget {
  final String currentRoute;
  const AppDrawer({super.key, required this.currentRoute});

  Widget _item(BuildContext context, String label, IconData icon, String route) {
    final selected = currentRoute == route;
    return ListTile(
      leading: Icon(icon, color: selected ? const Color(0xFF0F766E) : null),
      title: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
      selected: selected,
      selectedTileColor: const Color(0xFF0F766E).withValues(alpha: 0.08),
      onTap: () {
        Navigator.pop(context);
        if (!selected) Navigator.pushNamed(context, route);
      },
    );
  }

  Future<void> _signOutAndGo(BuildContext context, WidgetRef ref, String route) async {
    await ref.read(authServiceProvider).signOut();
    if (!context.mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, route, (_) => false);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(currentAppUserProvider).value;
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: Color(0xFF0F766E)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const CircleAvatar(
                  radius: 26,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.admin_panel_settings,
                      color: Color(0xFF0F766E), size: 30),
                ),
                const SizedBox(height: 10),
                const Text('Admin Panel',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                Text(
                  admin?.email ?? 'Admin',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          _item(context, 'Dashboard', Icons.dashboard, AppRoutes.adminDashboard),
          _item(context, 'Employee Management', Icons.people, AppRoutes.employeeManagement),
          _item(context, 'Add Employee', Icons.person_add, AppRoutes.addEmployee),
          _item(context, 'Tracker Management', Icons.gps_fixed, AppRoutes.trackerManagement),
          _item(context, 'Add Tracker', Icons.add_location_alt, AppRoutes.addTracker),
          _item(context, 'Tracker Availability', Icons.check_circle, AppRoutes.trackerAvailability),
          _item(context, 'Pending Requests', Icons.pending_actions, AppRoutes.pendingRequests),
          _item(context, 'Active Sessions', Icons.timelapse, AppRoutes.activeSessions),
          _item(context, 'Notifications', Icons.notifications, AppRoutes.notifications),
          _item(context, 'Usage Reports', Icons.bar_chart, AppRoutes.usageReports),
          _item(context, 'Application Settings', Icons.settings, AppRoutes.appSettings),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.switch_account),
            title: const Text('Switch Role'),
            onTap: () => _signOutAndGo(context, ref, AppRoutes.roleSelection),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Logout', style: TextStyle(color: Colors.red)),
            onTap: () => _signOutAndGo(context, ref, AppRoutes.roleSelection),
          ),
        ],
      ),
    );
  }
}
