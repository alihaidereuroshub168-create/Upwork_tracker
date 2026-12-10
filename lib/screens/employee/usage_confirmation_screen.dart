import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';

class UsageConfirmationScreen extends ConsumerStatefulWidget {
  const UsageConfirmationScreen({super.key});

  @override
  ConsumerState<UsageConfirmationScreen> createState() =>
      _UsageConfirmationScreenState();
}

class _UsageConfirmationScreenState
    extends ConsumerState<UsageConfirmationScreen> {
  bool _busy = false;

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[600])),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Future<void> _respond({required bool stillUsing}) async {
    final user = ref.read(currentAppUserProvider).value;
    final session = ref.read(myActiveSessionProvider(user?.id ?? '')).value;
    if (user == null || session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('There is no active session to confirm.')),
      );
      return;
    }

    if (!stillUsing) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Finish this session?'),
          content: const Text('The tracker will become available to others.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep using'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Finish'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      final store = ref.read(supabaseServiceProvider);
      final reminders = ref.read(notificationServiceProvider);
      if (stillUsing) {
        await store.confirmStillUsing(session.id);
        reminders.scheduleConfirmationReminder(
          sessionId: session.id,
          trackerId: session.trackerId,
          intervalMinutes: ref.read(reminderIntervalProvider).value ?? 60,
        );
      } else {
        await store.releaseTracker(
          sessionId: session.id,
          releasedByAdmin: false,
        );
        reminders.cancelReminder(session.id);
      }

      if (!mounted) return;
      // Streams filter on status=active, so a released session never
      // produces a matching realtime update. Refresh the lists the
      // dashboard reads so the LIVE card disappears immediately.
      ref.invalidate(myActiveSessionProvider(session.employeeId));
      ref.invalidate(mySessionsProvider(session.employeeId));
      ref.invalidate(employeeTrackersProvider);
      ref.invalidate(availableTrackersProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(stillUsing
              ? 'Usage confirmed. Your session remains active.'
              : 'Session finished and tracker released.'),
        ),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.employeeDashboard,
        (_) => false,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update the session: $error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meAsync = ref.watch(currentAppUserProvider);
    final me = meAsync.value;
    final sessionAsync = ref.watch(myActiveSessionProvider(me?.id ?? ''));
    final session = sessionAsync.value;
    final tracker =
        ref.watch(employeeTrackerByIdProvider(session?.trackerId ?? '')).value;
    final purpose = ref
        .watch(sessionPurposeProvider((
          employeeId: session?.employeeId ?? '',
          trackerId: session?.trackerId ?? '',
        )))
        .value;

    return Scaffold(
      appBar: AppBar(title: const Text('Usage Confirmation')),
      body: meAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load your profile.\n$error',
                textAlign: TextAlign.center),
          ),
        ),
        data: (_) {
          if (session == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No active session to confirm.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final now = DateTime.now();
          final shortId = session.id.length > 8
              ? session.id.substring(0, 8).toUpperCase()
              : session.id.toUpperCase();
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.check_circle,
                    color: Color(0xFF0F766E), size: 64),
                const SizedBox(height: 12),
                const Text('Are you still using this tracker?',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                Text('Confirm to continue, or finish to release the tracker.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600])),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Session Summary',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        _row('Tracker', tracker?.trackerId ?? 'Loading…'),
                        _row('Session', shortId),
                        _row('Started', formatDayTime(session.startTime)),
                        _row(
                            'Duration',
                            formatDurationShort(
                                now.difference(session.startTime))),
                        _row('Purpose', purpose ?? '—'),
                        const Divider(),
                        _row('Status', 'Active'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _busy ? null : () => _respond(stillUsing: true),
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Still Using'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy ? null : () => _respond(stillUsing: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                  ),
                  child: const Text('Finished'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
