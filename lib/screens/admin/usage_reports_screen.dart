import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/ui_kit.dart';

class UsageReportsScreen extends ConsumerStatefulWidget {
  const UsageReportsScreen({super.key});

  @override
  ConsumerState<UsageReportsScreen> createState() =>
      _UsageReportsScreenState();
}

class _UsageReportsScreenState extends ConsumerState<UsageReportsScreen> {
  String _period = 'Week';

  static const _weekLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _monthLabels = ['Week 1', 'Week 2', 'Week 3', 'Week 4'];

  /// Minutes per chart column, computed from the sessions in the period.
  List<int> _chartData(List<TrackerSession> sessions) {
    final bucketCount =
        _period == 'Week' ? _weekLabels.length : _monthLabels.length;
    final totals = List<int>.filled(bucketCount, 0);
    final now = DateTime.now();
    for (final session in sessions) {
      final date = session.startTime;
      if (_period == 'Week') {
        final daysAgo = now.difference(date).inDays;
        if (daysAgo >= 7) continue;
        final index = (date.weekday - 1).clamp(0, 6);
        totals[index] += session.duration.inMinutes;
      } else {
        final daysAgo = now.difference(date).inDays;
        if (daysAgo >= 28) continue;
        final index = (3 - (daysAgo ~/ 7)).clamp(0, 3);
        totals[index] += session.duration.inMinutes;
      }
    }
    return totals;
  }

  Widget _segmented() {
    Widget button(String label, String value) {
      final active = _period == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _period = value),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? AppColors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              boxShadow: active
                  ? const [
                      BoxShadow(
                        color: Color(0x1F000000),
                        blurRadius: 5,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: active ? AppColors.teal : AppColors.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.tealSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          button('This week', 'Week'),
          button('This month', 'Month'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(usageReportProvider(_period));
    final trackers = ref.watch(trackersProvider).value ?? const <Tracker>[];
    final trackerCodes = {
      for (final tracker in trackers) tracker.id: tracker.trackerId
    };

    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Usage Reports',
        bell: false,
      ),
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
          final labels =
              _period == 'Week' ? _weekLabels : _monthLabels;
          final minutes = _chartData(data.recentSessions);
          final maxMinutes =
              minutes.isEmpty ? 0 : minutes.reduce((a, b) => a > b ? a : b);
          final totalHours = data.totalMinutes / 60;
          final avgMinutes = data.totalSessions == 0
              ? 0
              : (data.totalMinutes / data.totalSessions).round();

          final perTracker = data.perTracker.entries.toList()
            ..sort((a, b) => (b.value['sessions'] as int)
                .compareTo(a.value['sessions'] as int));

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              _segmented(),
              const SizedBox(height: 14),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        const Expanded(
                          child: Text(
                            'Tracker usage hours',
                            style: AppText.cardTitle,
                          ),
                        ),
                        StatusChip(
                          status: '${totalHours.toStringAsFixed(1)} hrs total',
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 150,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < labels.length; i++)
                            Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 5),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${(minutes[i] / 60).toStringAsFixed(0)}h',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.teal,
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    Container(
                                      height: maxMinutes == 0
                                          ? 6
                                          : (minutes[i] /
                                                      maxMinutes *
                                                      92)
                                                  .clamp(6, 92)
                                                  .toDouble(),
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0xFF14A08F),
                                            AppColors.teal,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.vertical(
                                          top: Radius.circular(9),
                                          bottom: Radius.circular(4),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    Text(
                                      labels[i],
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      label: 'Total sessions',
                      value: '${data.totalSessions}',
                      icon: Icons.timeline,
                      color: AppColors.teal,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      label: 'Avg. session',
                      value: formatDurationShort(
                          Duration(minutes: avgMinutes)),
                      icon: Icons.schedule,
                      color: AppColors.teal,
                    ),
                  ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(2, 18, 2, 10),
                child: Text('Most used trackers', style: AppText.sectionTitle),
              ),
              if (perTracker.isEmpty)
                const AppCard(
                  padding:
                      EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                  child: Text('No sessions in this period.',
                      style: AppText.small),
                )
              else
                for (final entry in perTracker.take(3))
                  AppCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                trackerCodes[entry.key] ??
                                    'Tracker ${entry.key.substring(0, 6)}',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            Text(
                              '${entry.value['sessions']} uses',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: perTracker.isEmpty
                                ? 0
                                : ((entry.value['sessions'] as int) /
                                        (perTracker.first.value['sessions']
                                            as int))
                                    .clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: AppColors.line,
                            color: AppColors.teal,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
