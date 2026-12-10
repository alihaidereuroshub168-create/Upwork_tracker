import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';

// Wired to Supabase: shows the signed-in employee's current active
// session (if any) with a live elapsed timer. Layout unchanged.
// NOTE: Distance / Avg Speed / Stops / Battery / Signal are live device
// telematics — the Supabase schema does not store them, so they show '—'
// instead of the prototype's hard-coded demo values. Purpose comes from
// the approved request for this session.
class ActiveTrackerSessionScreen extends ConsumerStatefulWidget {
  const ActiveTrackerSessionScreen({super.key});
  @override
  ConsumerState<ActiveTrackerSessionScreen> createState() =>
      _ActiveTrackerSessionScreenState();
}

class _ActiveTrackerSessionScreenState
    extends ConsumerState<ActiveTrackerSessionScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Refresh the elapsed timer once a second.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Text(value,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[600])),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Both providers are watched unconditionally at the top of build
    // (Riverpod rule: never watch inside a branch or callback). When no
    // user is signed in yet, the session stream is watched with an empty
    // id, which simply returns no session.
    final meAsync = ref.watch(currentAppUserProvider);
    final me = meAsync.value;
    final sessionAsync = ref.watch(myActiveSessionProvider(me?.id ?? ''));

    return Scaffold(
      appBar: AppBar(title: const Text('Active Tracker Session')),
      body: meAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not load your profile.\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (_) {
          if (me == null) {
            return const Center(
              child: Text('Please sign in again.'),
            );
          }
          return sessionAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load your session.\n$error',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            data: (session) {
              if (session == null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'No active session.',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Request a tracker to start a session.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: () => Navigator.pushNamed(
                              context, AppRoutes.availableTrackers),
                          child: const Text('Browse Available Trackers'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return _SessionBody(
                session: session,
                employeeName: me.name,
                stat: _stat,
                row: _row,
              );
            },
          );
        },
      ),
    );
  }
}

class _SessionBody extends ConsumerWidget {
  final TrackerSession session;
  final String employeeName;
  final Widget Function(String label, String value) stat;
  final Widget Function(String label, String value) row;

  const _SessionBody({
    required this.session,
    required this.employeeName,
    required this.stat,
    required this.row,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracker =
        ref.watch(employeeTrackerByIdProvider(session.trackerId)).value;
    final purpose = ref
        .watch(sessionPurposeProvider((
          employeeId: session.employeeId,
          trackerId: session.trackerId,
        )))
        .value;
    final trackerTitle = tracker == null ? 'Loading…' : tracker.trackerId;
    final shortId = session.id.length > 8
        ? session.id.substring(0, 8).toUpperCase()
        : session.id.toUpperCase();
    final elapsed = DateTime.now().difference(session.startTime);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: const Color(0xFF0F766E),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Icon(Icons.gps_fixed, color: Colors.white, size: 40),
                  const SizedBox(height: 8),
                  Text(trackerTitle,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('Session $shortId • LIVE',
                      style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 12),
                  Text(formatElapsed(elapsed),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.bold)),
                  const Text('Elapsed time',
                      style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              stat('Distance', '—'),
              const SizedBox(width: 12),
              stat('Avg Speed', '—'),
              const SizedBox(width: 12),
              stat('Stops', '—'),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Session Details',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  row('Started', formatDayTime(session.startTime)),
                  row('Employee', employeeName),
                  row('Purpose', purpose ?? '—'),
                  row('Battery', '—'),
                  row('Signal', '—'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.usageConfirmation),
            child: const Text('End Session', style: TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.usageConfirmation),
            child: const Text('Confirm Usage'),
          ),
        ],
      ),
    );
  }
}
