import 'package:material_ui/material_ui.dart';
import '../app_routes.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  Widget _roleCard(BuildContext context, {required IconData icon, required String title, required String subtitle, required String route}) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.pushNamed(context, route),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              CircleAvatar(radius: 28, backgroundColor: const Color(0xFF0F766E).withValues(alpha: 0.12), child: Icon(icon, color: const Color(0xFF0F766E), size: 30)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(color: Colors.grey[600])),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 18, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CircleAvatar(radius: 40, backgroundColor: Color(0xFF0F766E), child: Icon(Icons.gps_fixed, color: Colors.white, size: 44)),
              const SizedBox(height: 20),
              const Text('Tracker Management', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Manage company trackers, requests and live sessions', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[600], fontSize: 15)),
              const SizedBox(height: 36),
              const Text('Continue as', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              _roleCard(context, icon: Icons.admin_panel_settings, title: 'Admin', subtitle: 'Manage employees, trackers & reports', route: AppRoutes.adminLogin),
              const SizedBox(height: 12),
              _roleCard(context, icon: Icons.person, title: 'Employee', subtitle: 'Request trackers & view my usage', route: AppRoutes.employeeLogin),
            ],
          ),
        ),
      ),
    );
  }
}
