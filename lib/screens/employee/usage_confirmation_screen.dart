import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_kit.dart';

class UsageConfirmationScreen extends ConsumerStatefulWidget {
  const UsageConfirmationScreen({super.key});

  @override
  ConsumerState<UsageConfirmationScreen> createState() =>
      _UsageConfirmationScreenState();
}

class _UsageConfirmationScreenState
    extends ConsumerState<UsageConfirmationScreen> {
  bool _busy = false;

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
              style: TextButton.styleFrom(foregroundColor: AppColors.redFg),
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
            return const EmptyState(
              icon: Icons.check_circle_outline,
              title: 'No active session to confirm',
              body: 'Request a tracker to start a new usage session.',
            );
          }
          final shortId = session.id.length > 8
              ? session.id.substring(0, 8).toUpperCase()
              : session.id.toUpperCase();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              const Column(
                children: [
                  IconBadge(
                    icon: Icons.assignment_outlined,
                    size: 64,
                    radius: 20,
                    iconSize: 30,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Are you still using this tracker?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Confirm to keep the session running, or finish to\nrelease the tracker for others.',
                    textAlign: TextAlign.center,
                    style: AppText.small,
                  ),
                  SizedBox(height: 18),
                ],
              ),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    KVRow(
                      label: 'Tracker',
                      value: tracker?.trackerId ?? 'Loading…',
                    ),
                    KVRow(label: 'Session', value: shortId),
                    KVRow(
                      label: 'Started',
                      value: formatDayTime(session.startTime),
                    ),
                    KVRow(
                      label: 'Duration',
                      value: formatDurationShort(
                          DateTime.now().difference(session.startTime)),
                    ),
                    KVRow(label: 'Purpose', value: purpose ?? '—'),
                    const KVRow(
                      label: 'Status',
                      divider: false,
                      value: '',
                      trailing: StatusChip(status: 'Active'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              PillButton(
                label: 'Still using',
                icon: Icons.check,
                busy: _busy,
                onPressed: () => _respond(stillUsing: true),
              ),
              const SizedBox(height: 12),
              PillButton(
                label: 'Finished',
                icon: Icons.pause_circle_outline,
                variant: PillButtonVariant.outline,
                onPressed: () => _respond(stillUsing: false),
              ),
              const SizedBox(height: 12),
              PillButton(
                label: 'Back to active session',
                variant: PillButtonVariant.tonal,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          );
        },
      ),
    );
  }
}
