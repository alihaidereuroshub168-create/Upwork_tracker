import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_routes.dart';
import '../providers/providers.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

/// Admin navigation drawer matching the design: teal header with initials,
/// pill-shaped items with the active route highlighted, logout at the foot.
class AppDrawer extends ConsumerWidget {
  final String currentRoute;

  const AppDrawer({super.key, required this.currentRoute});

  static const _items = [
    (AppRoutes.adminDashboard, 'Dashboard', Icons.grid_view_rounded),
    (AppRoutes.employeeManagement, 'Employee Management', Icons.people_outline),
    (AppRoutes.addEmployee, 'Add Employee', Icons.person_add_alt),
    (AppRoutes.trackerManagement, 'Tracker Management', Icons.gps_fixed),
    (AppRoutes.addTracker, 'Add Tracker', Icons.add_circle_outline),
    (AppRoutes.trackerAvailability, 'Tracker Availability', Icons.calendar_month),
    (AppRoutes.pendingRequests, 'Pending Requests', Icons.inbox),
    (AppRoutes.activeSessions, 'Active Sessions', Icons.timeline),
    (AppRoutes.notifications, 'Notifications', Icons.notifications_none),
    (AppRoutes.usageReports, 'Usage Reports', Icons.insert_chart_outlined),
    (AppRoutes.appSettings, 'Settings', Icons.tune),
  ];

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(authServiceProvider).signOut();
    if (!context.mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.roleSelection,
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(currentAppUserProvider).value;
    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 40, 20, 16),
            decoration: const BoxDecoration(gradient: AppColors.heroGradient),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppAvatar(
                  name: admin?.name ?? 'Admin',
                  size: 46,
                  background: Colors.white.withValues(alpha: 0.2),
                  color: Colors.white,
                ),
                const SizedBox(height: 12),
                Text(
                  admin?.name ?? 'Admin',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  admin?.email ?? 'Administrator',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(10),
              children: [
                for (final (route, label, icon) in _items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: _DrawerItem(
                      icon: icon,
                      label: label,
                      selected: currentRoute == route,
                      onTap: () {
                        Navigator.pop(context);
                        if (currentRoute != route) {
                          Navigator.pushNamed(context, route);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(10),
            child: _DrawerItem(
              icon: Icons.logout,
              label: 'Logout',
              color: AppColors.redFg,
              onTap: () => _signOut(context, ref),
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  const _DrawerItem({
    required this.icon,
    required this.label,
    this.selected = false,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final fg = color ?? (selected ? AppColors.teal : AppColors.ink);
    return Material(
      color: selected ? AppColors.tealSoft : Colors.transparent,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
