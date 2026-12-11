import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/tracker_card.dart';
import '../../widgets/ui_kit.dart';

class TrackerManagementScreen extends ConsumerStatefulWidget {
  const TrackerManagementScreen({super.key});
  @override
  ConsumerState<TrackerManagementScreen> createState() =>
      _TrackerManagementScreenState();
}

class _TrackerManagementScreenState
    extends ConsumerState<TrackerManagementScreen> {
  String _query = '';
  String _filter = 'All';

  Future<void> _showDetail(
      BuildContext context, WidgetRef ref, Tracker tracker) async {
    final employees = ref.read(allEmployeesProvider).value ?? const <AppUser>[];
    String? holder;
    for (final employee in employees) {
      if (employee.id == tracker.assignedToEmployeeId) {
        holder = employee.name;
        break;
      }
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tracker.trackerId),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KVRow(
                label: 'Status',
                value: '',
                trailing: StatusChip(status: tracker.status.label),
              ),
              KVRow(label: 'Model', value: tracker.model),
              KVRow(
                label: 'Category',
                value: tracker.category.isEmpty ? '—' : tracker.category,
              ),
              KVRow(
                label: 'Serial',
                value: tracker.serial.isEmpty ? '—' : tracker.serial,
              ),
              KVRow(
                label: 'Device ref',
                value: tracker.deviceRef?.isNotEmpty == true
                    ? tracker.deviceRef!
                    : 'Not set',
              ),
              KVRow(
                label: 'Assigned to',
                value: holder ??
                    (tracker.assignedToEmployeeId == null
                        ? 'Unassigned'
                        : 'Employee'),
              ),
              KVRow(
                label: 'Session start',
                value: tracker.sessionStartTime == null
                    ? '—'
                    : formatDayTime(tracker.sessionStartTime!),
              ),
              KVRow(
                label: 'Last confirmation',
                value: tracker.lastConfirmationTime == null
                    ? '—'
                    : formatDayTime(tracker.lastConfirmationTime!),
                divider: false,
              ),
            ],
          ),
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
  Widget build(BuildContext context) {
    final trackersAsync = ref.watch(trackersProvider);
    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Tracker Management',
        bell: false,
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.trackerManagement),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.pushNamed(context, AppRoutes.addTracker),
        child: const Icon(Icons.add, size: 27),
      ),
      body: trackersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load trackers:\n$error')),
        data: (trackers) {
          final query = _query.toLowerCase();
          final list = trackers.where((t) {
            final matchesQuery = query.isEmpty ||
                t.trackerId.toLowerCase().contains(query) ||
                t.name.toLowerCase().contains(query) ||
                t.model.toLowerCase().contains(query);
            final matchesFilter =
                _filter == 'All' || t.status.label == _filter;
            return matchesQuery && matchesFilter;
          }).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 14),
                child: Text('${trackers.length} trackers in the fleet',
                    style: AppText.small),
              ),
              AppSearchBar(
                hint: 'Search by ID, model or name',
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              FilterChipsRow(
                options: const [
                  'All',
                  'Available',
                  'In Use',
                  'Requested',
                  'Disabled',
                ],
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
                for (final tracker in list)
                  TrackerCard(
                    tracker: tracker,
                    onTap: () => _showDetail(context, ref, tracker),
                  ),
            ],
          );
        },
      ),
    );
  }
}
