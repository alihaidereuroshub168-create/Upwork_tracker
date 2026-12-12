import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker_want_request.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/employee_tracker_dialogs.dart';
import '../../widgets/ui_kit.dart';

/// Employee Screen 2 — "My Tracker".
///
/// Opens when the employee starts a tracker (Play -> project -> Enter) or
/// taps their own tracker card on Screen 1. Back returns to Screen 1 and the
/// tracker keeps running. Stop releases the tracker. Requests from other
/// employees appear here for Accept / Reject.
class ActiveTrackerSessionScreen extends ConsumerStatefulWidget {
  const ActiveTrackerSessionScreen({super.key});

  @override
  ConsumerState<ActiveTrackerSessionScreen> createState() =>
      _ActiveTrackerSessionScreenState();
}

class _ActiveTrackerSessionScreenState
    extends ConsumerState<ActiveTrackerSessionScreen> {
  Timer? _ticker;
  String? _busyRequestId;
  bool _stopping = false;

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

  String _readableError(Object error) {
    final text = error.toString();
    final colon = text.indexOf(': ');
    return colon >= 0 ? text.substring(colon + 2) : text;
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _stop(String sessionId, String trackerCode) async {
    if (_stopping) return;
    setState(() => _stopping = true);
    try {
      await ref.read(supabaseServiceProvider).stopSession(sessionId);
      ref.invalidate(myActiveSessionProvider);
      ref.invalidate(mySessionsProvider);
      ref.invalidate(employeeTrackerFeedProvider);
      if (!mounted) return;
      _snack('$trackerCode released. You can use it again after 5 minutes.');
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      _snack(_readableError(error));
      setState(() => _stopping = false);
    }
  }

  Future<void> _decide(
    TrackerWantRequest request, {
    required bool accept,
    required String trackerCode,
  }) async {
    setState(() => _busyRequestId = request.id);
    try {
      await ref.read(supabaseServiceProvider).decideWantRequest(
            requestId: request.id,
            accept: accept,
          );
      final me = ref.read(currentAppUserProvider).value;
      if (me != null) ref.invalidate(holderWantRequestsProvider(me.id));
      ref.invalidate(myActiveSessionProvider);
      ref.invalidate(mySessionsProvider);
      ref.invalidate(employeeTrackerFeedProvider);
      if (!mounted) return;
      if (accept) {
        _snack(
          'Tracker released. ${request.requesterName} can start it now.',
        );
        Navigator.pop(context);
      } else {
        _snack(
          'Request rejected. ${request.requesterName} was notified.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      _snack(_readableError(error));
    } finally {
      if (mounted) setState(() => _busyRequestId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentAppUserProvider).value;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: const Text('My Tracker'),
        actions: [
          IconButton(
            tooltip: 'Usage history',
            icon: const Icon(Icons.history),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const EmployeeUsageHistoryDialog(),
            ),
          ),
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.person_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const EmployeeProfileDialog(),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: me == null
          ? const Center(child: Text('Sign in to view your tracker.'))
          : ref.watch(myActiveSessionProvider(me.id)).when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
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
                    return _NoSession(
                      onBack: () => Navigator.pushNamedAndRemoveUntil(
                        context,
                        AppRoutes.availableTrackers,
                        (route) => route.isFirst,
                      ),
                    );
                  }
                  final tracker =
                      ref.watch(employeeTrackerByIdProvider(session.trackerId))
                          .value;
                  final trackerCode = tracker?.trackerId ?? 'Your tracker';
                  final requests = (ref
                              .watch(holderWantRequestsProvider(me.id))
                              .value ??
                          const <TrackerWantRequest>[])
                      .where((request) =>
                          request.isPending &&
                          request.trackerId == session.trackerId)
                      .toList();

                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _MyTrackerCard(
                          trackerCode: trackerCode,
                          projectName: session.projectName,
                          startTime: session.startTime,
                          now: DateTime.now(),
                          stopping: _stopping,
                          onStop: () => _stop(session.id, trackerCode),
                        ),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(2, 20, 2, 8),
                          child: Text(
                            'Requests for Your Tracker',
                            style: AppText.sectionTitle,
                          ),
                        ),
                        Expanded(
                          child: requests.isEmpty
                              ? const Align(
                                  alignment: Alignment.topLeft,
                                  child: Padding(
                                    padding: EdgeInsets.only(top: 2, left: 2),
                                    child: Text(
                                      'No one has requested your tracker. '
                                      'Requests appear here with their '
                                      'priority.',
                                      style: AppText.small,
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  itemCount: requests.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final request = requests[index];
                                    return _RequestCard(
                                      request: request,
                                      busy: _busyRequestId == request.id,
                                      onAccept: () => _decide(
                                        request,
                                        accept: true,
                                        trackerCode: trackerCode,
                                      ),
                                      onReject: () => _decide(
                                        request,
                                        accept: false,
                                        trackerCode: trackerCode,
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  );
                },
              ),
    );
  }
}

class _MyTrackerCard extends StatelessWidget {
  final String trackerCode;
  final String? projectName;
  final DateTime startTime;
  final DateTime now;
  final bool stopping;
  final VoidCallback onStop;

  const _MyTrackerCard({
    required this.trackerCode,
    required this.projectName,
    required this.startTime,
    required this.now,
    required this.stopping,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.teal,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.teal.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trackerCode,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              text: 'Project: ',
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.9),
              ),
              children: [
                TextSpan(
                  text: projectName ?? '—',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            formatElapsed(now.difference(startTime)),
            style: const TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: stopping ? null : onStop,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.redFg,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(stopping ? 'Stopping…' : 'Stop'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final TrackerWantRequest request;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _RequestCard({
    required this.request,
    required this.busy,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${request.requesterName} wants to use '
                  '${request.trackerCode}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                _PriorityChip(priority: request.priority),
                const SizedBox(height: 8),
                const Text(
                  'If you have no need of this tracker anymore, accept and it '
                  'will be released for them. If you still need it, reject.',
                  style: AppText.small,
                ),
                const SizedBox(height: 11),
                Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: ElevatedButton(
                    onPressed: busy ? null : onAccept,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Accept'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton(
                    onPressed: busy ? null : onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.redFg,
                      side: const BorderSide(color: AppColors.redFg, width: 1.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Reject'),
                  ),
                ),
              ),
                ],
              ),
            ],
          ),
        ),
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: ColoredBox(color: Color(0xFFD97706)),
          ),
        ],
      ),
    );
  }
}

class _PriorityChip extends StatelessWidget {
  final String priority;

  const _PriorityChip({required this.priority});

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (priority) {
      'High' => (AppColors.redBg, AppColors.redFg),
      'Low' => (AppColors.tealSoft, AppColors.teal),
      _ => (AppColors.amberBg, const Color(0xFFD97706)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$priority Priority',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}

class _NoSession extends StatelessWidget {
  final VoidCallback onBack;

  const _NoSession({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmptyState(
              icon: Icons.timer_outlined,
              title: 'No active tracker',
              body: 'Start a tracker from the Trackers screen.',
            ),
            PillButton(
              label: 'Go to Trackers',
              icon: Icons.gps_fixed,
              onPressed: onBack,
            ),
          ],
        ),
      ),
    );
  }
}
