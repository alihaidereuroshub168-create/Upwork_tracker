import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_kit.dart';

// Shows the signed-in employee's current active session with a live
// elapsed timer. Distance / speed / telematics are not stored by the
// backend, so those tiles are intentionally not shown.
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

  @override
  Widget build(BuildContext context) {
    final meAsync = ref.watch(currentAppUserProvider);
    final me = meAsync.value;
    final sessionAsync = ref.watch(myActiveSessionProvider(me?.id ?? ''));

    return Scaffold(
      appBar: AppBar(title: const Text('Active Tracker Session')),
      bottomNavigationBar: const EmployeeBottomNav(currentIndex: 0),
      body: sessionAsync.when(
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
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const EmptyState(
                  icon: Icons.timeline,
                  title: 'No active session',
                  body:
                      'You are not using a tracker right now. Request one to get started.',
                ),
                PillButton(
                  label: 'Request a tracker',
                  icon: Icons.send,
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.requestTracker),
                ),
                const SizedBox(height: 12),
                PillButton(
                  label: 'View my usage history',
                  variant: PillButtonVariant.outline,
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.myUsageHistory),
                ),
              ],
            );
          }
          return _SessionBody(
            sessionId: session.id,
            trackerId: session.trackerId,
            employeeId: session.employeeId,
            startTime: session.startTime,
            now: DateTime.now(),
          );
        },
      ),
    );
  }
}

class _SessionBody extends ConsumerWidget {
  final String sessionId;
  final String trackerId;
  final String employeeId;
  final DateTime startTime;
  final DateTime now;

  const _SessionBody({
    required this.sessionId,
    required this.trackerId,
    required this.employeeId,
    required this.startTime,
    required this.now,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracker = ref.watch(employeeTrackerByIdProvider(trackerId)).value;
    final purpose = ref
        .watch(sessionPurposeProvider((
          employeeId: employeeId,
          trackerId: trackerId,
        )))
        .value;
    final shortId = sessionId.length > 8
        ? sessionId.substring(0, 8).toUpperCase()
        : sessionId.toUpperCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(19),
          decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tracker?.trackerId ?? 'Active tracker',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Session $shortId',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.timeline, size: 13, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Live',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                formatElapsed(now.difference(startTime)),
                style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Elapsed time · Started ${formatDayTime(startTime)}',
                style: TextStyle(
                  fontSize: 13.5,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              KVRow(
                label: 'Tracker',
                value: tracker?.trackerId ?? 'Loading…',
              ),
              KVRow(label: 'Session', value: shortId),
              KVRow(label: 'Started', value: formatDayTime(startTime)),
              KVRow(
                label: 'Duration',
                value: formatDurationShort(now.difference(startTime)),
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
        const SizedBox(height: 16),
        PillButton(
          label: 'Confirm usage',
          icon: Icons.check_circle_outline,
          variant: PillButtonVariant.tonal,
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.usageConfirmation),
        ),
        const SizedBox(height: 12),
        PillButton(
          label: 'End session & return tracker',
          icon: Icons.pause_circle_outline,
          variant: PillButtonVariant.danger,
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.usageConfirmation),
        ),
      ],
    );
  }
}
