import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_notification.dart';
import '../../models/app_user.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/section_title.dart';
import '../../widgets/tracker_card.dart';
import '../../widgets/ui_kit.dart';

class EmployeeDashboardScreen extends ConsumerStatefulWidget {
  const EmployeeDashboardScreen({super.key});

  @override
  ConsumerState<EmployeeDashboardScreen> createState() =>
      _EmployeeDashboardScreenState();
}

class _EmployeeDashboardScreenState
    extends ConsumerState<EmployeeDashboardScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Keeps the elapsed timer on the active-session hero live.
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

    return Scaffold(
      bottomNavigationBar: const EmployeeBottomNav(currentIndex: 0),
      body: meAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text('Could not load your profile: $error'),
        ),
        data: (profile) {
          if (profile == null) {
            return const Center(
              child: Text('Sign in to view your dashboard.'),
            );
          }
          return _DashboardBody(user: profile, tick: DateTime.now());
        },
      ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  final AppUser user;
  final DateTime tick;

  const _DashboardBody({required this.user, required this.tick});

  Widget _quickAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String route,
  }) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.pushNamed(context, route),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Column(
            children: [
              IconBadge(icon: icon, size: 44, radius: 22),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeSession = ref.watch(myActiveSessionProvider(user.id));
    final history = ref.watch(mySessionsProvider(user.id));
    final available = ref.watch(availableTrackersProvider);
    final notifications = ref.watch(myNotificationsProvider(user.id)).value ??
        const <AppNotification>[];
    final unread = notifications.where((n) => !n.isRead).length;
    final session = activeSession.value;
    final tracker = ref
        .watch(employeeTrackerByIdProvider(session?.trackerId ?? ''))
        .value;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GradientHeader(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppAvatar(
                          name: user.name,
                          size: 42,
                          background: Colors.white.withValues(alpha: 0.2),
                          color: Colors.white,
                        ),
                        const Spacer(),
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            IconButton(
                              tooltip: 'Notifications',
                              icon: const Icon(Icons.notifications_none,
                                  color: Colors.white),
                              onPressed: () => Navigator.pushNamed(
                                  context, AppRoutes.notifications),
                            ),
                            if (unread > 0)
                              Positioned(
                                right: 10,
                                top: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 1),
                                  constraints:
                                      const BoxConstraints(minWidth: 16),
                                  decoration: BoxDecoration(
                                    color: AppColors.red,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '$unread',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Hello, ${user.name}',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      user.department.isEmpty
                          ? user.email
                          : '${user.department} · Employee',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Colors.white.withValues(alpha: 0.88),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                activeSession.when(
                  loading: () => const AppCard(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => AppCard(
                    child: Text('Could not load your session.\n$error',
                        style: AppText.small),
                  ),
                  data: (current) => _SessionHero(
                    session: current,
                    trackerCode: tracker?.trackerId,
                    now: tick,
                  ),
                ),
                const SectionTitle(title: 'Quick actions'),
                Row(
                  children: [
                    Expanded(
                      child: _quickAction(
                        context,
                        icon: Icons.gps_fixed,
                        label: 'Available',
                        route: AppRoutes.availableTrackers,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _quickAction(
                        context,
                        icon: Icons.send,
                        label: 'Request',
                        route: AppRoutes.requestTracker,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _quickAction(
                        context,
                        icon: Icons.history,
                        label: 'History',
                        route: AppRoutes.myUsageHistory,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _quickAction(
                        context,
                        icon: Icons.person_outline,
                        label: 'Profile',
                        route: AppRoutes.myProfile,
                      ),
                    ),
                  ],
                ),
                SectionTitle(
                  title: 'Available trackers',
                  onSeeAll: () =>
                      Navigator.pushNamed(context, AppRoutes.availableTrackers),
                ),
                available.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => AppCard(
                    child: Text('Could not load trackers.\n$error',
                        style: AppText.small),
                  ),
                  data: (trackers) {
                    final free =
                        trackers.where((t) => t.isAvailable).take(3).toList();
                    if (free.isEmpty) {
                      return const AppCard(
                        padding: EdgeInsets.symmetric(
                            horizontal: 16, vertical: 18),
                        child: Text('No trackers are available right now.',
                            style: AppText.small),
                      );
                    }
                    return Column(
                      children: [
                        for (final t in free)
                          TrackerCard(
                            tracker: t,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.requestTracker,
                              arguments: t.id,
                            ),
                          ),
                      ],
                    );
                  },
                ),
                SectionTitle(
                  title: 'Recent usage',
                  onSeeAll: () =>
                      Navigator.pushNamed(context, AppRoutes.myUsageHistory),
                ),
                history.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, _) => AppCard(
                    child: Text('Could not load activity.\n$error',
                        style: AppText.small),
                  ),
                  data: (sessions) => sessions.isEmpty
                      ? const AppCard(
                          padding: EdgeInsets.symmetric(
                              horizontal: 16, vertical: 18),
                          child:
                              Text('No usage history yet.', style: AppText.small),
                        )
                      : Column(
                          children: [
                            for (final s in sessions.take(2))
                              _HistoryRow(session: s),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionHero extends StatelessWidget {
  final TrackerSession? session;
  final String? trackerCode;
  final DateTime now;

  const _SessionHero({
    required this.session,
    required this.trackerCode,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final current = session;
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(24),
      ),
      child: current == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'No active session',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Request a tracker to start your next trip.',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 15),
                PillButton(
                  label: 'Request a tracker',
                  icon: Icons.send,
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.requestTracker),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            trackerCode == null || trackerCode!.isEmpty
                                ? 'Active tracker'
                                : trackerCode!,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Active session',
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
                  formatElapsed(now.difference(current.startTime)),
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Started ${formatDayTime(current.startTime)}',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 15),
                PillButton(
                  label: 'View active session',
                  onPressed: () => Navigator.pushNamed(
                      context, AppRoutes.activeTrackerSession),
                ),
              ],
            ),
    );
  }
}

class _HistoryRow extends ConsumerWidget {
  final TrackerSession session;

  const _HistoryRow({required this.session});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracker = ref
        .watch(employeeTrackerByIdProvider(session.trackerId))
        .value;
    final code = tracker?.trackerId;
    return RowCard(
      leading: const IconBadge(icon: Icons.history),
      title: code == null || code.isEmpty ? 'Session' : code,
      lines: [formatDayTime(session.startTime)],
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
          StatusChip(status: session.status.label),
        ],
      ),
    );
  }
}
