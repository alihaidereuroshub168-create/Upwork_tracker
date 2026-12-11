import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

class AppSettingsScreen extends ConsumerWidget {
  const AppSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentAppUserProvider);
    final interval = ref.watch(reminderIntervalProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Application Settings')),
      drawer: const AppDrawer(currentRoute: AppRoutes.appSettings),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          user.when(
            loading: () => const AppCard(
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => AppCard(
              child: Text('Could not load account: $error',
                  style: AppText.small),
            ),
            data: (profile) => AppCard(
              onTap: () =>
                  Navigator.pushNamed(context, AppRoutes.adminDashboard),
              padding: const EdgeInsets.symmetric(
                  horizontal: 15, vertical: 13),
              child: Row(
                children: [
                  AppAvatar(name: profile?.name ?? 'Admin'),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(profile?.name ?? 'Admin',
                            style: AppText.cardTitle),
                        const SizedBox(height: 2),
                        Text(
                          '${profile?.email ?? 'Administrator'} · Administrator',
                          style: AppText.small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.muted),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(2, 18, 2, 10),
            child: Text('Preferences', style: AppText.sectionTitle),
          ),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    IconBadge(icon: Icons.alarm),
                    SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Usage reminders', style: AppText.cardTitle),
                          SizedBox(height: 2),
                          Text(
                            'How often employees confirm they are still using a tracker.',
                            style: AppText.small,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                interval.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Text(
                    'Could not load reminder settings. Apply the latest Supabase migrations.\n$error',
                    style: AppText.small,
                  ),
                  data: (minutes) => Row(
                    children: [
                      for (final value in const [40, 60]) ...[
                        if (value != 40) const SizedBox(width: 10),
                        Expanded(
                          child: _IntervalOption(
                            minutes: value,
                            selected: minutes == value,
                            onTap: minutes == value
                                ? null
                                : () => _setInterval(context, ref, value),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'A missed reminder notifies administrators but does not end the session.',
                  style: AppText.small,
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(2, 18, 2, 10),
            child: Text('Account', style: AppText.sectionTitle),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                KVRow(
                  label: 'Email',
                  value: user.value?.email ?? '—',
                ),
                KVRow(
                  label: 'Account created',
                  value: user.value == null
                      ? '—'
                      : formatDay(user.value!.createdAt),
                ),
                const KVRow(
                  label: 'About',
                  value: 'Tracker Management · v1.0.0',
                  divider: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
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
      ),
    );
  }

  Future<void> _setInterval(
      BuildContext context, WidgetRef ref, int minutes) async {
    try {
      await ref.read(reminderIntervalProvider.notifier).set(minutes);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Reminder interval set to $minutes minutes.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save reminder interval: $error')),
        );
      }
    }
  }
}

/// Selectable reminder interval card (40 / 60 minutes).
class _IntervalOption extends StatelessWidget {
  final int minutes;
  final bool selected;
  final VoidCallback? onTap;

  const _IntervalOption({
    required this.minutes,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.tealSoft : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.teal : AppColors.line,
          width: 1.5,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                size: 18,
                color: selected ? AppColors.teal : AppColors.muted,
              ),
              const SizedBox(width: 8),
              Text(
                '$minutes minutes',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.teal : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
