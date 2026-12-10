import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../models/tracker.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';

class ActiveSessionsScreen extends ConsumerWidget {
  const ActiveSessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employees =
        ref.watch(allEmployeesProvider).value ?? const <AppUser>[];
    final trackers = ref.watch(trackersProvider).value ?? const <Tracker>[];
    final employeeNames = {
      for (final employee in employees) employee.id: employee.name
    };
    final trackerCodes = {
      for (final tracker in trackers) tracker.id: tracker.trackerId
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Active Sessions')),
      drawer: const AppDrawer(currentRoute: AppRoutes.activeSessions),
      body: ref.watch(activeSessionsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load active sessions.\n$error'),
              ),
            ),
            data: (sessions) => sessions.isEmpty
                ? const Center(child: Text('No active sessions'))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: sessions.length,
                    itemBuilder: (context, index) {
                      final session = sessions[index];
                      return _SessionCard(
                        session: session,
                        employeeName: employeeNames[session.employeeId] ??
                            'Employee ${_shortId(session.employeeId)}',
                        trackerCode: trackerCodes[session.trackerId] ??
                            'Tracker ${_shortId(session.trackerId)}',
                      );
                    },
                  ),
          ),
    );
  }
}

class _SessionCard extends ConsumerWidget {
  final TrackerSession session;
  final String employeeName;
  final String trackerCode;

  const _SessionCard({
    required this.session,
    required this.employeeName,
    required this.trackerCode,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFF0F766E),
                  child: Icon(Icons.person, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(employeeName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      Text(
                          '$trackerCode • Started ${formatDayTime(session.startTime)}'),
                    ],
                  ),
                ),
                const Chip(
                  label: Text('LIVE',
                      style: TextStyle(color: Colors.white, fontSize: 11)),
                  backgroundColor: Colors.green,
                  side: BorderSide.none,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.timer, size: 18, color: Color(0xFF0F766E)),
                const SizedBox(width: 6),
                Text('Elapsed: ${formatDurationShort(session.duration)}'),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Release tracker?'),
                      content: Text(
                          'This will end $employeeName’s session on $trackerCode.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Release'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true || !context.mounted) return;
                  try {
                    await ref.read(supabaseServiceProvider).releaseTracker(
                          sessionId: session.id,
                          releasedByAdmin: true,
                        );
                    // The active-sessions stream filters on status=active,
                    // so the released row would otherwise stay on screen.
                    ref.invalidate(activeSessionsProvider);
                    ref.invalidate(trackersProvider);
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text('Could not release tracker: $error')),
                      );
                    }
                  }
                },
                style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red)),
                child: const Text('Release Tracker'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _shortId(String id) =>
    id.length > 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase();
