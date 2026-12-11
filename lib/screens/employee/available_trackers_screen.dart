import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/tracker_card.dart';
import '../../widgets/ui_kit.dart';

// The employee status feed contains only tracker code and Available/In Use.
class AvailableTrackersScreen extends ConsumerStatefulWidget {
  const AvailableTrackersScreen({super.key});

  @override
  ConsumerState<AvailableTrackersScreen> createState() =>
      _AvailableTrackersScreenState();
}

class _AvailableTrackersScreenState
    extends ConsumerState<AvailableTrackersScreen> {
  String _query = '';
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final trackersAsync = ref.watch(employeeTrackersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Available Trackers')),
      bottomNavigationBar: const EmployeeBottomNav(currentIndex: 1),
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
          final availableCount = trackers.where((t) => t.isAvailable).length;
          final query = _query.toLowerCase();
          final list = trackers.where((t) {
            final matchesQuery = query.isEmpty ||
                t.trackerId.toLowerCase().contains(query);
            final matchesFilter =
                _filter == 'All' || t.status.label == _filter;
            return matchesQuery && matchesFilter;
          }).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 14),
                child: Text(
                  '$availableCount tracker${availableCount == 1 ? '' : 's'} ready to request right now',
                  style: AppText.small,
                ),
              ),
              AppSearchBar(
                hint: 'Search trackers',
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              FilterChipsRow(
                options: const ['All', 'Available', 'In Use'],
                selected: _filter,
                onSelected: (value) => setState(() => _filter = value),
              ),
              const SizedBox(height: 14),
              if (list.isEmpty)
                const EmptyState(
                  icon: Icons.search,
                  title: 'No trackers found',
                  body: 'No tracker matches this search or filter.',
                )
              else
                for (final t in list)
                  TrackerCard(
                    tracker: t,
                    trailing: t.isAvailable
                        ? PillButton(
                            label: 'Request',
                            small: true,
                            fullWidth: false,
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.requestTracker,
                              arguments: t.id,
                            ),
                          )
                        : StatusChip(status: t.status.label),
                    onTap: t.isAvailable
                        ? () => Navigator.pushNamed(
                              context,
                              AppRoutes.requestTracker,
                              arguments: t.id,
                            )
                        : null,
                  ),
            ],
          );
        },
      ),
    );
  }
}
