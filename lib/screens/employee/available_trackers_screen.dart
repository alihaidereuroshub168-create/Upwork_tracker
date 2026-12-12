import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../models/tracker_employee_status.dart';
import '../../models/tracker_project.dart';
import '../../models/tracker_session.dart';
import '../../models/tracker_want_request.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/employee_tracker_dialogs.dart';
import '../../widgets/ui_kit.dart';

/// Employee Screen 1 — "Trackers".
///
/// Two fixed sections, each scrolling in its own area:
///   * In Use Trackers (project + running timer + Request button)
///   * Available Trackers (Play button -> project dialog -> start)
/// No full-screen scroll.
class AvailableTrackersScreen extends ConsumerStatefulWidget {
  const AvailableTrackersScreen({super.key});

  @override
  ConsumerState<AvailableTrackersScreen> createState() =>
      _AvailableTrackersScreenState();
}

class _AvailableTrackersScreenState
    extends ConsumerState<AvailableTrackersScreen> {
  static const _orange = Color(0xFFD97706);
  static const _cooldown = Duration(minutes: 5);

  Timer? _ticker;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    // Keeps every running timer and cooldown countdown live.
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

  /// Countdown text for a cooldown that ends at [until].
  String _waitText(DateTime until) {
    final left = until.difference(DateTime.now());
    final total = left.isNegative ? 0 : left.inSeconds;
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return 'Wait $minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// End of the 5-minute cooldown for this employee + tracker, if active.
  /// Comes from the employee's own released sessions (real data).
  DateTime? _cooldownUntil(
    List<TrackerSession> sessions,
    String trackerId,
    DateTime now,
  ) {
    DateTime? lastRelease;
    for (final session in sessions) {
      if (session.trackerId != trackerId) continue;
      if (session.status != SessionStatus.finished) continue;
      final end = session.endTime;
      if (end == null) continue;
      if (lastRelease == null || end.isAfter(lastRelease)) lastRelease = end;
    }
    if (lastRelease == null) return null;
    final until = lastRelease.add(_cooldown);
    return until.isAfter(now) ? until : null;
  }

  String? _codeOf(
    List<TrackerEmployeeStatus> feed,
    String? trackerId,
  ) {
    if (trackerId == null) return null;
    for (final tracker in feed) {
      if (tracker.id == trackerId) return tracker.trackerCode;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentAppUserProvider).value;
    final feedAsync = ref.watch(employeeTrackerFeedProvider);
    final unreadNotifications = me == null
        ? 0
        : (ref.watch(myNotificationsProvider(me.id)).value ?? const [])
            .where((notification) => !notification.isRead)
            .length;

    return Scaffold(
      // Fixed-height layout; the keyboard belongs to dialogs only.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        // Screen 1 is a root tab: no back arrow, like the design.
        automaticallyImplyLeading: false,
        title: const Text('Trackers'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: Badge(
              isLabelVisible: unreadNotifications > 0,
              label: Text('$unreadNotifications'),
              child: const Icon(Icons.notifications_none),
            ),
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.notifications),
          ),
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
      body: feedAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not load trackers.\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (feed) {
          if (me == null) {
            return const Center(child: Text('Sign in to view trackers.'));
          }
          return _body(context, me, feed);
        },
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppUser me,
    List<TrackerEmployeeStatus> feed,
  ) {
    final now = DateTime.now();
    // Keep the project list loaded before Play is tapped.
    ref.watch(projectsProvider);
    final activeSession = ref.watch(myActiveSessionProvider(me.id)).value;
    final mySessions =
        ref.watch(mySessionsProvider(me.id)).value ?? const <TrackerSession>[];
    final sentWants = ref.watch(sentWantRequestsProvider(me.id)).value ??
        const <TrackerWantRequest>[];

    final requestedTrackerIds = <String>{
      for (final request in sentWants)
        if (request.isPending) request.trackerId,
    };

    final busyCode = _codeOf(feed, activeSession?.trackerId);
    final busyMessage = busyCode == null
        ? 'You are already using a tracker. Stop it first.'
        : 'You are already using $busyCode. Stop it first.';

    final inUse = feed
        .where((tracker) => tracker.isInUse && tracker.startedAt != null)
        .toList();
    final available =
        feed.where((tracker) => tracker.isAvailable).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle('In Use Trackers'),
          Expanded(
            child: inUse.isEmpty
                ? const _EmptyList('No trackers in use.')
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 4),
                    itemCount: inUse.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final tracker = inUse[index];
                      final mine = activeSession?.trackerId == tracker.id;
                      return _inUseCard(
                        tracker: tracker,
                        mine: mine,
                        requested: requestedTrackerIds.contains(tracker.id),
                        now: now,
                        onOpen: () => Navigator.pushNamed(
                          context,
                          AppRoutes.activeTrackerSession,
                        ),
                        onRequest: () => _requestTracker(tracker),
                      );
                    },
                  ),
          ),
          _sectionTitle('Available Trackers'),
          Expanded(
            child: available.isEmpty
                ? const _EmptyList('No trackers available right now.')
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 4),
                    itemCount: available.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final tracker = available[index];
                      return _availableCard(
                        tracker: tracker,
                        busyCode: busyCode,
                        cooldownUntil:
                            _cooldownUntil(mySessions, tracker.id, now),
                        busyMessage: busyMessage,
                        now: now,
                        myId: me.id,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
      child: Text(title, style: AppText.sectionTitle),
    );
  }

  Widget _inUseCard({
    required TrackerEmployeeStatus tracker,
    required bool mine,
    required bool requested,
    required DateTime now,
    required VoidCallback onOpen,
    required VoidCallback onRequest,
  }) {
    final elapsed = tracker.startedAt == null
        ? Duration.zero
        : now.difference(tracker.startedAt!);

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: mine ? AppColors.teal : AppColors.line,
          width: mine ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: mine ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Row(
            children: [
              const IconBadge(
                icon: Icons.gps_fixed,
                size: 42,
                radius: 21,
                background: AppColors.amberBg,
                color: _orange,
                iconSize: 20,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tracker.trackerCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        text: 'Project: ',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF374151),
                        ),
                        children: [
                          TextSpan(
                            text: tracker.projectName ?? '—',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.teal,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatElapsed(elapsed),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _orange,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (mine)
                const _Chip(
                  label: 'YOU',
                  background: AppColors.tealSoft,
                  foreground: AppColors.teal,
                )
              else if (requested)
                const _Chip(
                  label: 'Requested',
                  background: Color(0xFFE5E7EB),
                  foreground: AppColors.muted,
                )
              else
                _RequestButton(onPressed: onRequest),
            ],
          ),
        ),
      ),
    );
  }

  Widget _availableCard({
    required TrackerEmployeeStatus tracker,
    required String? busyCode,
    required DateTime? cooldownUntil,
    required String busyMessage,
    required DateTime now,
    required String? myId,
  }) {
    final busy = busyCode != null;
    final heldForMe = tracker.isReservedFor(myId, now);
    final heldForOther = tracker.isReservedForOthers(myId, now);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Row(
        children: [
          const IconBadge(
            icon: Icons.gps_fixed,
            size: 42,
            radius: 21,
            background: AppColors.tealSoft,
            color: AppColors.teal,
            iconSize: 20,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tracker.trackerCode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  heldForMe
                      ? 'Held for you'
                      : cooldownUntil != null
                          ? 'Available — you released it'
                          : heldForOther
                              ? 'Held for another employee'
                              : 'Available',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: heldForMe ? AppColors.teal : AppColors.muted,
                    fontWeight:
                        heldForMe ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (heldForMe)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: AppColors.tealSoft,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 9),
                    child: Text(
                      'Held ${_waitText(tracker.reservedUntil!).replaceFirst('Wait ', '')}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.teal,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _PlayButton(
                  disabled: busy || _starting,
                  onPressed: busy
                      ? () => _snack(busyMessage)
                      : () => _startTracker(tracker),
                ),
              ],
            )
          else if (cooldownUntil != null)
            Material(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _snack(
                  'You released ${tracker.trackerCode}. You can use it again '
                  'after ${_waitText(cooldownUntil).replaceFirst('Wait ', '')}.',
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Text(
                    _waitText(cooldownUntil),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            )
          else if (heldForOther)
            Material(
              color: const Color(0xFFE5E7EB),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _snack(
                  '${tracker.trackerCode} is held for the employee who '
                  'requested it for another '
                  '${_waitText(tracker.reservedUntil!).replaceFirst('Wait ', '')}.',
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Text(
                    _waitText(tracker.reservedUntil!)
                        .replaceFirst('Wait', 'Held'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            )
          else
            _PlayButton(
              disabled: busy || _starting,
              onPressed: busy
                  ? () => _snack(busyMessage)
                  : () => _startTracker(tracker),
            ),
        ],
      ),
    );
  }

  /// Play -> project dropdown -> Enter -> start immediately.
  Future<void> _startTracker(TrackerEmployeeStatus tracker) async {
    if (_starting) return;
    List<TrackerProject> allProjects;
    try {
      allProjects = ref.read(projectsProvider).value ??
          await ref.read(projectsProvider.future);
    } catch (error) {
      if (!mounted) return;
      _snack(_readableError(error));
      return;
    }
    if (!mounted) return;
    final projects = allProjects.where((project) => project.isActive).toList();
    if (projects.isEmpty) {
      _snack('No projects are available. Ask an admin to add one.');
      return;
    }

    var selectedId = projects.first.id;
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: Text('Start ${tracker.trackerCode}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select the project you will use this tracker for, then '
                  'press Enter. The timer will start.',
                  style: AppText.small,
                ),
                const SizedBox(height: 16),
                const Text('Project', style: AppText.label),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                  ),
                  items: [
                    for (final project in projects)
                      DropdownMenuItem(
                        value: project.id,
                        child: Text(project.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedId = value);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, selectedId),
                child: const Text('Enter'),
              ),
            ],
          );
        },
      ),
    );
    if (chosen == null) return;
    if (!mounted) return;

    setState(() => _starting = true);
    try {
      await ref.read(supabaseServiceProvider).startSession(
            trackerRowId: tracker.id,
            projectId: chosen,
          );
      ref.invalidate(employeeTrackerFeedProvider);
      ref.invalidate(myActiveSessionProvider);
      ref.invalidate(mySessionsProvider);
      if (!mounted) return;
      Navigator.pushNamed(context, AppRoutes.activeTrackerSession);
    } catch (error) {
      if (!mounted) return;
      _snack(_readableError(error));
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// Request -> priority (High/Medium/Low) -> Send.
  /// Allowed even while this employee is using another tracker.
  Future<void> _requestTracker(TrackerEmployeeStatus tracker) async {
    var priority = 'Medium';
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: Text('Request ${tracker.trackerCode}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This tracker is used for '
                  '${tracker.projectName ?? 'another project'}. Set the '
                  'priority and send the request. The employee using it will '
                  'accept or reject it.',
                  style: AppText.small,
                ),
                const SizedBox(height: 16),
                const Text('Priority', style: AppText.label),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final option in const ['High', 'Medium', 'Low']) ...[
                      Expanded(
                        child: _PriorityButton(
                          label: option,
                          selected: priority == option,
                          onPressed: () =>
                              setDialogState(() => priority = option),
                        ),
                      ),
                      if (option != 'Low') const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, priority),
                child: const Text('Send Request'),
              ),
            ],
          );
        },
      ),
    );
    if (chosen == null) return;

    final me = ref.read(currentAppUserProvider).value;
    try {
      await ref.read(supabaseServiceProvider).requestTrackerRelease(
            trackerRowId: tracker.id,
            priority: chosen,
          );
      if (me != null) ref.invalidate(sentWantRequestsProvider(me.id));
      if (!mounted) return;
      _snack('Request sent ($chosen priority).');
    } catch (error) {
      if (!mounted) return;
      _snack(_readableError(error));
    }
  }
}

class _RequestButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _RequestButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFD97706),
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: const Text('Request'),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  final bool disabled;
  final VoidCallback onPressed;

  const _PlayButton({required this.disabled, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Material(
        color: disabled ? const Color(0xFFD1D5DB) : AppColors.teal,
        shape: const CircleBorder(),
        elevation: disabled ? 0 : 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: const Icon(Icons.play_arrow_rounded,
              color: Colors.white, size: 24),
        ),
      ),
    );
  }
}

class _PriorityButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  const _PriorityButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = switch (label) {
      'High' => AppColors.redFg,
      'Low' => AppColors.teal,
      _ => const Color(0xFFD97706),
    };
    return Material(
      color: selected ? color.withValues(alpha: 0.10) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? color : AppColors.line,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: selected ? color : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;

  const _Chip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: foreground,
        ),
      ),
    );
  }
}

class _EmptyList extends StatelessWidget {
  final String message;

  const _EmptyList(this.message);

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 2, left: 2),
        child: Text(message, style: AppText.small),
      ),
    );
  }
}
