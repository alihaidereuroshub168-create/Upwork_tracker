import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_user.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';

class MyUsageHistoryScreen extends ConsumerWidget {
  const MyUsageHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Usage History')),
      body: ref.watch(currentAppUserProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Could not load your profile: $error')),
            data: (AppUser? user) {
              if (user == null) {
                return const Center(
                    child: Text('Sign in to view your history.'));
              }
              return ref.watch(mySessionsProvider(user.id)).when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(
                        child: Text('Could not load usage history: $error')),
                    data: (sessions) => sessions.isEmpty
                        ? const Center(child: Text('No usage history yet.'))
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: sessions.length,
                            itemBuilder: (context, index) {
                              final session = sessions[index];
                              final active = session.isActive;
                              return Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        (active ? Colors.green : Colors.grey)
                                            .withValues(alpha: 0.12),
                                    child: Icon(
                                      Icons.gps_fixed,
                                      color:
                                          active ? Colors.green : Colors.grey,
                                    ),
                                  ),
                                  title: _TrackerTitle(
                                    trackerId: session.trackerId,
                                    duration:
                                        formatDurationShort(session.duration),
                                  ),
                                  subtitle: Text(
                                      '${formatDayTime(session.startTime)}\n${session.status.label}'),
                                  isThreeLine: true,
                                  trailing: active
                                      ? const Chip(
                                          label: Text('LIVE'),
                                          side: BorderSide.none,
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                  );
            },
          ),
    );
  }
}

class _TrackerTitle extends ConsumerWidget {
  final String trackerId;
  final String duration;

  const _TrackerTitle({required this.trackerId, required this.duration});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracker = ref.watch(employeeTrackerByIdProvider(trackerId));
    final code = tracker.value?.trackerId;
    return Text(
      '${code ?? 'Tracker'} • $duration',
      style: const TextStyle(fontWeight: FontWeight.bold),
    );
  }
}
