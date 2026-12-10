import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/section_title.dart';

class UsageReportsScreen extends ConsumerStatefulWidget {
  const UsageReportsScreen({super.key});

  @override
  ConsumerState<UsageReportsScreen> createState() => _UsageReportsScreenState();
}

class _UsageReportsScreenState extends ConsumerState<UsageReportsScreen> {
  String _period = 'Week';

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(usageReportProvider(_period));
    final trackers = ref.watch(trackersProvider).value ?? const <Tracker>[];
    final trackerCodes = {
      for (final tracker in trackers) tracker.id: tracker.trackerId
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Usage Reports')),
      drawer: const AppDrawer(currentRoute: AppRoutes.usageReports),
      body: report.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load usage report.\n$error'),
          ),
        ),
        data: (data) {
          final users = data.perEmployee.entries.toList()
            ..sort((a, b) => (b.value['totalMinutes'] as int)
                .compareTo(a.value['totalMinutes'] as int));
          final maxMinutes = users.isEmpty
              ? 0
              : users
                  .map((entry) => entry.value['totalMinutes'] as int)
                  .reduce((a, b) => a > b ? a : b);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: ['Week', 'Month']
                      .map(
                        (period) => ChoiceChip(
                          label: Text('This $period'),
                          selected: _period == period,
                          onSelected: (_) => setState(() => _period = period),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _summary(
                        'Total Hours',
                        '${(data.totalMinutes / 60).toStringAsFixed(1)}h',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _summary('Sessions', '${data.totalSessions}'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _summary('Active Users', '${users.length}'),
                    ),
                  ],
                ),
                const SectionTitle(title: 'Top Users (hours)'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: users.isEmpty
                        ? const Text('No sessions in this period.')
                        : Column(
                            children: users.take(10).map((entry) {
                              final minutes =
                                  entry.value['totalMinutes'] as int;
                              final fraction =
                                  maxMinutes == 0 ? 0.0 : minutes / maxMinutes;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 110,
                                      child: Text(
                                        entry.value['name'] as String,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: LinearProgressIndicator(
                                          value: fraction,
                                          minHeight: 14,
                                          backgroundColor: Colors.grey[200],
                                          color: const Color(0xFF0F766E),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                        '${(minutes / 60).toStringAsFixed(1)}h'),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                ),
                const SectionTitle(title: 'Recent Sessions'),
                if (data.recentSessions.isEmpty)
                  const Card(
                    child: ListTile(title: Text('No sessions in this period.')),
                  )
                else
                  ...data.recentSessions.take(5).map(
                        (TrackerSession session) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.gps_fixed,
                                color: Color(0xFF0F766E)),
                            title: Text(trackerCodes[session.trackerId] ??
                                'Tracker ${_shortId(session.trackerId)}'),
                            subtitle: Text(formatDayTime(session.startTime)),
                            trailing: Text(
                              formatDurationShort(session.duration),
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _summary(String label, String value) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Text(value,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

String _shortId(String id) =>
    id.length > 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase();
