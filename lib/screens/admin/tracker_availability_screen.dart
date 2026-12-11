import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/tracker_card.dart';
import '../../widgets/ui_kit.dart';

class TrackerAvailabilityScreen extends ConsumerStatefulWidget {
  const TrackerAvailabilityScreen({super.key});
  @override
  ConsumerState<TrackerAvailabilityScreen> createState() =>
      _TrackerAvailabilityScreenState();
}

class _TrackerAvailabilityScreenState
    extends ConsumerState<TrackerAvailabilityScreen> {
  String _filter = 'All';

  static const _filters = [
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
    final pendingCount =
        ref.watch(pendingRequestsProvider).value?.length ?? 0;

    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Tracker Availability',
        bell: false,
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.trackerAvailability),
      body: trackersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load trackers:\n$error')),
        data: (trackers) {
          final available =
              trackers.where((t) => t.status == TrackerStatus.available).length;
          final list = _filter == 'All'
              ? trackers
              : trackers.where((t) => t.status.label == _filter).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              AppCard(
                child: Row(
                  children: [
                    const IconBadge(icon: Icons.calendar_month, iconSize: 23),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$available of ${trackers.length} trackers available',
                            style: AppText.cardTitle,
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Live status across the whole fleet',
                            style: AppText.small,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilterChipsRow(
                options: _filters,
                selected: _filter,
                onSelected: (value) => setState(() => _filter = value),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 2, top: 6, bottom: 10),
                child: Text(
                  '${list.length} tracker(s) — $_filter',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
              if (list.isEmpty)
                const EmptyState(
                  icon: Icons.gps_off,
                  title: 'No trackers in this status',
                  body: 'Pick another filter to see the rest of the fleet.',
                )
              else
                for (final tracker in list) TrackerCard(tracker: tracker),
              const SizedBox(height: 18),
              PillButton(
                label: 'Review pending requests ($pendingCount)',
                icon: Icons.inbox,
                variant: PillButtonVariant.tonal,
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.pendingRequests),
              ),
            ],
          );
        },
      ),
    );
  }
}
