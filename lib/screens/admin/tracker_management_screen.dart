import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/tracker_card.dart';

class TrackerManagementScreen extends ConsumerWidget {
  const TrackerManagementScreen({super.key});

  Future<void> _showDetail(
      BuildContext context, WidgetRef ref, Tracker tracker) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tracker.trackerId),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Model: ${tracker.model}'),
            Text('Serial: ${tracker.serial}'),
            Text('Category: ${tracker.category}'),
            Text(
                'Device reference: ${tracker.deviceRef?.isNotEmpty == true ? tracker.deviceRef : 'Not set'}'),
            Text('Status: ${tracker.status.label}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          if (tracker.status == TrackerStatus.available ||
              tracker.status == TrackerStatus.disabled)
            TextButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                try {
                  await ref.read(supabaseServiceProvider).setTrackerDisabled(
                        tracker.id,
                        tracker.status != TrackerStatus.disabled,
                      );
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('Could not update tracker: $error')),
                    );
                  }
                }
              },
              child: Text(tracker.status == TrackerStatus.disabled
                  ? 'Enable'
                  : 'Disable'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackersAsync = ref.watch(trackersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Tracker Management')),
      drawer: const AppDrawer(currentRoute: AppRoutes.trackerManagement),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.pushNamed(context, AppRoutes.addTracker),
        child: const Icon(Icons.add),
      ),
      body: trackersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load trackers:\n$error')),
        data: (trackers) => trackers.isEmpty
            ? const Center(child: Text('No trackers found'))
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: trackers.length,
                itemBuilder: (_, index) => TrackerCard(
                  tracker: trackers[index],
                  onTap: () => _showDetail(context, ref, trackers[index]),
                ),
              ),
      ),
    );
  }
}
