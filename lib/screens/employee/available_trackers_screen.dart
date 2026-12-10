import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';

// The employee status feed contains only tracker code and Available/In Use.
class AvailableTrackersScreen extends ConsumerWidget {
  const AvailableTrackersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackersAsync = ref.watch(employeeTrackersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Available Trackers')),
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
          if (trackers.isEmpty) {
            return const Center(
              child: Text('No trackers are configured.'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: trackers.length,
            itemBuilder: (_, i) {
              final t = trackers[i];
              final available = t.isAvailable;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        const Color(0xFF0F766E).withValues(alpha: 0.12),
                    child:
                        const Icon(Icons.gps_fixed, color: Color(0xFF0F766E)),
                  ),
                  title: Text(t.trackerId,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(t.status.label),
                  trailing: available
                      ? ElevatedButton(
                          onPressed: () => Navigator.pushNamed(
                            context,
                            AppRoutes.requestTracker,
                            arguments: t.id,
                          ),
                          child: const Text('Request'),
                        )
                      : const Chip(label: Text('In Use')),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
