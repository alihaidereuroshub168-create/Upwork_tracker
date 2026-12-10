import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/tracker_card.dart';
import '../../app_routes.dart';

class TrackerAvailabilityScreen extends ConsumerStatefulWidget {
  const TrackerAvailabilityScreen({super.key});
  @override
  ConsumerState<TrackerAvailabilityScreen> createState() =>
      _TrackerAvailabilityScreenState();
}

class _TrackerAvailabilityScreenState
    extends ConsumerState<TrackerAvailabilityScreen> {
  String _filter = 'All';
  final _filters = [
    'All',
    'Available',
    'Requested',
    'In Use',
    'Pending Confirmation',
    'Disabled',
  ];

  @override
  Widget build(BuildContext context) {
    final trackersAsync = ref.watch(trackersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Tracker Availability')),
      drawer: const AppDrawer(currentRoute: AppRoutes.trackerAvailability),
      body: trackersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load trackers:\n$error')),
        data: (trackers) {
          final list = _filter == 'All'
              ? trackers
              : trackers.where((t) => t.status.label == _filter).toList();
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _filters
                        .map((f) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(f),
                                selected: _filter == f,
                                onSelected: (_) => setState(() => _filter = f),
                              ),
                            ))
                        .toList(),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${list.length} tracker(s) — $_filter',
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: list.isEmpty
                      ? const Center(child: Text('No trackers in this status'))
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) => TrackerCard(tracker: list[i]),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
