import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/ui_kit.dart';

class MyUsageHistoryScreen extends ConsumerWidget {
  const MyUsageHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Usage History')),
      bottomNavigationBar: const EmployeeBottomNav(currentIndex: 2),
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
                    data: (sessions) {
                      final totalMinutes = sessions.fold<int>(
                        0,
                        (sum, s) => sum + s.duration.inMinutes,
                      );
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: StatCard(
                                  label: 'Total sessions',
                                  value: '${sessions.length}',
                                  icon: Icons.history,
                                  color: AppColors.teal,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: StatCard(
                                  label: 'Total usage',
                                  value: formatDurationShort(
                                      Duration(minutes: totalMinutes)),
                                  icon: Icons.schedule,
                                  color: AppColors.teal,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (sessions.isEmpty)
                            const EmptyState(
                              icon: Icons.history,
                              title: 'No usage history yet',
                              body:
                                  'Your completed and active sessions will appear here.',
                            )
                          else
                            for (final session in sessions)
                              _HistoryCard(session: session),
                          if (sessions.isNotEmpty)
                            const SizedBox(height: 8),
                          PillButton(
                            label: 'Back to Trackers',
                            icon: Icons.gps_fixed,
                            variant: PillButtonVariant.tonal,
                            onPressed: () => Navigator.pushNamed(
                                context, AppRoutes.availableTrackers),
                          ),
                        ],
                      );
                    },
                  );
            },
          ),
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  final TrackerSession session;

  const _HistoryCard({required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracker = ref
        .watch(employeeTrackerByIdProvider(session.trackerId))
        .value;
    final active = session.isActive;
    return RowCard(
      leading: IconBadge(
        icon: Icons.gps_fixed,
        background: active ? AppColors.blueBg : AppColors.tealSoft,
        color: active ? AppColors.blueFg : AppColors.teal,
      ),
      title: tracker?.trackerId ?? 'Tracker',
      lines: [
        if (session.projectName != null && session.projectName!.isNotEmpty)
          'Project: ${session.projectName}',
        formatDayTime(session.startTime),
        session.status.label,
      ],
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatDurationShort(session.duration),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          StatusChip(status: active ? 'Live' : session.status.label),
        ],
      ),
    );
  }
}
