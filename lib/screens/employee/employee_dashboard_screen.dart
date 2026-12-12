import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_notification.dart';
import '../../models/app_user.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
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
    // Keeps the elapsed timer and its ring on Home live.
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeSession = ref.watch(myActiveSessionProvider(user.id));
    final notifications = ref.watch(myNotificationsProvider(user.id)).value ??
        const <AppNotification>[];
    final unread = notifications.where((n) => !n.isRead).length;
    final session = activeSession.value;
    final tracker = ref
        .watch(employeeTrackerByIdProvider(session?.trackerId ?? ''))
        .value;

    return Column(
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
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      (constraints.maxHeight - 42).clamp(0.0, double.infinity),
                ),
                child: Center(
                  child: activeSession.when(
                    loading: () => const CircularProgressIndicator(),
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
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Central circular timer on the employee Home screen.
///
/// No active session: an idle ring around a short message.
/// Active session: the elapsed timer sits in the middle and a teal arc
/// sweeps clockwise around it, completing one revolution per minute.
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
    final running = current != null;
    final elapsed =
        running ? now.difference(current.startTime) : Duration.zero;
    // One clockwise revolution every 60 seconds, so the ring visibly runs
    // while the elapsed time in the centre keeps counting the whole session.
    final progress =
        running ? (elapsed.inMilliseconds % 60000) / 60000.0 : 0.0;
    final code = trackerCode;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 246,
          height: 246,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TimerRingPainter(
                    progress: progress,
                    trackColor: AppColors.line,
                    progressColor: AppColors.teal,
                    strokeWidth: 9,
                  ),
                ),
              ),
              Container(
                width: 196,
                height: 196,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surface,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: running
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 160,
                                child: Text(
                                  code == null || code.isEmpty
                                      ? 'Active tracker'
                                      : code,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                formatElapsed(elapsed),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.ink,
                                  fontFeatures: [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text('elapsed', style: AppText.small),
                            ],
                          )
                        : const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.timer_outlined,
                                size: 36,
                                color: AppColors.teal,
                              ),
                              SizedBox(height: 10),
                              Text(
                                'No active session',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Start a tracker to begin your timer.',
                                textAlign: TextAlign.center,
                                style: AppText.small,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (running) ...[
          Text(
            'Started ${formatDayTime(current.startTime)}',
            style: AppText.small,
          ),
          const SizedBox(height: 12),
        ],
        SizedBox(
          width: 240,
          child: PillButton(
            label: running ? 'View active session' : 'Start a tracker',
            icon: running ? Icons.timeline : Icons.play_arrow,
            onPressed: () => Navigator.pushNamed(
              context,
              running
                  ? AppRoutes.activeTrackerSession
                  : AppRoutes.availableTrackers,
            ),
          ),
        ),
      ],
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  const _TimerRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    if (progress <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = progressColor;
    // -pi/2 is 12 o'clock; a positive sweep draws clockwise.
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor ||
      oldDelegate.strokeWidth != strokeWidth;
}
