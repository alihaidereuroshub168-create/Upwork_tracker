import 'package:material_ui/material_ui.dart';

import '../app_routes.dart';
import '../theme/app_theme.dart';
import '../widgets/ui_kit.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  Widget _roleCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String route,
  }) {
    return AppCard(
      onTap: () => Navigator.pushNamed(context, route),
      padding: const EdgeInsets.all(19),
      margin: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          IconBadge(icon: icon, size: 56, radius: 18, iconSize: 28),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(subtitle, style: AppText.small),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.muted),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GradientHeader(
              bottomRadius: 32,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.gps_fixed,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Tracker Management',
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Assign, request and monitor company trackers in one place.',
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.55,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 4),
                    child: Text(
                      'Who is signing in?',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 18, top: 4),
                    child: Text(
                      'Choose your role to continue to the login screen.',
                      style: AppText.small,
                    ),
                  ),
                  _roleCard(
                    context,
                    icon: Icons.shield_outlined,
                    title: 'Admin',
                    subtitle: 'Manage employees, trackers, requests and reports.',
                    route: AppRoutes.adminLogin,
                  ),
                  _roleCard(
                    context,
                    icon: Icons.person_outline,
                    title: 'Employee',
                    subtitle:
                        'Request a tracker and track your usage sessions.',
                    route: AppRoutes.employeeLogin,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
