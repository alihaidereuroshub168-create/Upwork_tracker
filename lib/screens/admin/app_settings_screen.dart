import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';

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
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Usage Reminders',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: interval.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (error, _) => Text(
                    'Could not load reminder settings. Apply the latest Supabase migrations.\n$error'),
                data: (minutes) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Employees will be asked to confirm tracker usage at this interval.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [40, 60]
                          .map(
                            (value) => ChoiceChip(
                              label: Text('$value minutes'),
                              selected: minutes == value,
                              onSelected: minutes == value
                                  ? null
                                  : (_) => _setInterval(
                                        context,
                                        ref,
                                        value,
                                      ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'A missed reminder notifies administrators but does not end the session.',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text('Admin Account',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            child: user.when(
              loading: () => const ListTile(
                leading: CircularProgressIndicator(),
                title: Text('Loading account…'),
              ),
              error: (error, _) => ListTile(
                leading: const Icon(Icons.error_outline),
                title: Text('Could not load account: $error'),
              ),
              data: (profile) => profile == null
                  ? const ListTile(title: Text('No signed-in account.'))
                  : Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.person),
                          title: Text(profile.name),
                          subtitle: const Text('Administrator'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.email),
                          title: const Text('Email'),
                          subtitle: Text(profile.email),
                        ),
                        ListTile(
                          leading: const Icon(Icons.calendar_today),
                          title: const Text('Account created'),
                          subtitle: Text(formatDay(profile.createdAt)),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 24),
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
