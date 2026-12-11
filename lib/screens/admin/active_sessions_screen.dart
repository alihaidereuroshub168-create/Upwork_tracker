import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../models/tracker.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

class ActiveSessionsScreen extends ConsumerStatefulWidget {
  const ActiveSessionsScreen({super.key});
  @override
  ConsumerState<ActiveSessionsScreen> createState() =>
      _ActiveSessionsScreenState();
}

class _ActiveSessionsScreenState extends ConsumerState<ActiveSessionsScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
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
    final employees =
        ref.watch(allEmployeesProvider).value ?? const <AppUser>[];
    final trackers = ref.watch(trackersProvider).value ?? const <Tracker>[];
    final interval = ref.watch(reminderIntervalProvider).value ?? 60;
    final employeeNames = {
      for (final employee in employees) employee.id: employee.name
    };
    final trackerCodes = {
      for (final tracker in trackers) tracker.id: tracker.trackerId
    };

    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Active Sessions',
        bell: false,
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.activeSessions),
      body: ref.watch(activeSessionsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load active sessions.\n$error',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            data: (sessions) {
              if (sessions.isEmpty) {
                return const EmptyState(
                  icon: Icons.timeline,
                  title: 'No active sessions',
                  body:
                      'When an employee starts using a tracker, the session shows here.',
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 16),
                    child: Text(
                      '${sessions.length} tracker${sessions.length == 1 ? '' : 's'} currently in use',
                      style: AppText.small,
                    ),
                  ),
                  for (final session in sessions)
                    _SessionCard(
                      session: session,
                      employeeName:
                          employeeNames[session.employeeId] ?? 'Employee',
                      trackerCode: trackerCodes[session.trackerId] ??
                          'Tracker',
                      intervalMinutes: interval,
                      now: DateTime.now(),
                    ),
                ],
              );
            },
          ),
    );
  }
}

class _SessionCard extends ConsumerWidget {
  final TrackerSession session;
  final String employeeName;
  final String trackerCode;
  final int intervalMinutes;
  final DateTime now;

  const _SessionCard({
    required this.session,
    required this.employeeName,
    required this.trackerCode,
    required this.intervalMinutes,
    required this.now,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sinceConfirm = now.difference(session.lastConfirmedAt).inMinutes;
    final progress = (sinceConfirm / intervalMinutes).clamp(0.0, 1.0);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(name: employeeName),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(employeeName, style: AppText.cardTitle),
                    const SizedBox(height: 2),
                    Text(trackerCode, style: AppText.small),
                  ],
                ),
              ),
              const StatusChip(status: 'Live', icon: Icons.timeline),
            ],
          ),
          const SizedBox(height: 15),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text('Elapsed', style: AppText.small),
              const Spacer(),
              Text(
                formatElapsed(now.difference(session.startTime)),
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppColors.ink,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.toDouble(),
              minHeight: 8,
              backgroundColor: AppColors.line,
              color: AppColors.teal,
            ),
          ),
          const SizedBox(height: 6),
          KVRow(
            label: 'Started',
            value: formatDayTime(session.startTime),
          ),
          KVRow(
            label: 'Last confirmation',
            value: formatDayTime(session.lastConfirmedAt),
          ),
          KVRow(
            label: 'Confirmations',
            value: '${session.confirmationCount}',
            divider: false,
          ),
          const SizedBox(height: 13),
          PillButton(
            label: 'Release tracker',
            icon: Icons.pause_circle_outline,
            variant: PillButtonVariant.outline,
            onPressed: () => _confirmRelease(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRelease(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Release tracker?'),
        content: Text(
            'This will end $employeeName’s session on $trackerCode and notify the employee.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.redFg),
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
      // The active-sessions stream filters on status=active, so the
      // released row would otherwise stay on screen.
      ref.invalidate(activeSessionsProvider);
      ref.invalidate(trackersProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not release tracker: $error')),
        );
      }
    }
  }
}
