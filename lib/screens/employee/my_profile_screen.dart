import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';

class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: ref.watch(currentAppUserProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Could not load your profile: $error')),
            data: (AppUser? user) {
              if (user == null) {
                return const Center(
                    child: Text('Sign in to view your profile.'));
              }
              return _profile(context, ref, user);
            },
          ),
    );
  }

  Widget _profile(BuildContext context, WidgetRef ref, AppUser user) {
    final initials = user.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          CircleAvatar(
            radius: 48,
            backgroundColor: const Color(0xFF0F766E),
            child: Text(
              initials.isEmpty ? '?' : initials,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 12),
          Text(user.name,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          Text(user.department,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600])),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                _row(Icons.email, 'Email', user.email),
                if (user.phone?.isNotEmpty == true)
                  _row(Icons.phone, 'Phone', user.phone!),
                _row(Icons.business, 'Department', user.department),
                _row(Icons.verified_user, 'Account status',
                    user.isActive ? 'Active' : 'Inactive'),
                _row(Icons.calendar_today, 'Joined', formatDay(user.createdAt)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await ref.read(authServiceProvider).signOut();
                if (context.mounted) {
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRoutes.roleSelection,
                    (_) => false,
                  );
                }
              } catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Could not sign out: $error')),
                  );
                }
              }
            },
            icon: const Icon(Icons.logout, color: Colors.red),
            label: const Text('Logout', style: TextStyle(color: Colors.red)),
            style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return ListTile(
      leading: Icon(icon, color: const Color(0xFF0F766E)),
      title:
          Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
      subtitle: Text(value,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
    );
  }
}
