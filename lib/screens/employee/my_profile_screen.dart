import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_kit.dart';

class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      bottomNavigationBar: const EmployeeBottomNav(currentIndex: 3),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Center(
          child: Column(
            children: [
              AppAvatar(
                name: user.name,
                size: 76,
                fontSize: 26,
              ),
              const SizedBox(height: 12),
              Text(
                user.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                user.department.isEmpty
                    ? 'Employee'
                    : 'Employee · ${user.department}',
                textAlign: TextAlign.center,
                style: AppText.small,
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              KVRow(label: 'Name', value: user.name),
              KVRow(label: 'Email', value: user.email),
              KVRow(
                label: 'Phone',
                value: user.phone?.isNotEmpty == true
                    ? user.phone!
                    : 'Not provided',
              ),
              KVRow(
                label: 'Department',
                value:
                    user.department.isEmpty ? '—' : user.department,
              ),
              KVRow(
                label: 'Status',
                value: '',
                trailing: StatusChip(
                  status: user.isActive ? 'Active' : 'Inactive',
                ),
              ),
              KVRow(
                label: 'Joined',
                value: formatDay(user.createdAt),
                divider: false,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        PillButton(
          label: 'My usage history',
          icon: Icons.history,
          variant: PillButtonVariant.tonal,
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.myUsageHistory),
        ),
        const SizedBox(height: 12),
        PillButton(
          label: 'Logout',
          icon: Icons.logout,
          variant: PillButtonVariant.outline,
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
        ),
      ],
    );
  }
}
