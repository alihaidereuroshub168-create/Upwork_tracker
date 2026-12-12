import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../models/tracker.dart';
import '../../models/tracker_project.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

/// Admin "Trackers" screen — monitoring only, no approvals.
///
/// Sections, in order:
///   1. Available Trackers (code + green dot)
///   2. In Use Trackers (code, used by, project, running timer)
///   3. Tracker Usage (Weekly / Monthly, total hours, per-tracker bars)
/// The screen does not scroll as a whole; each section scrolls in its list.
class TrackerManagementScreen extends ConsumerStatefulWidget {
  const TrackerManagementScreen({super.key});

  @override
  ConsumerState<TrackerManagementScreen> createState() =>
      _TrackerManagementScreenState();
}

class _TrackerManagementScreenState
    extends ConsumerState<TrackerManagementScreen> {
  static const _orange = Color(0xFFD97706);

  Timer? _ticker;
  String _period = 'Week';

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

  Future<void> _setDisabled(Tracker tracker, bool disabled) async {
    try {
      await ref.read(supabaseServiceProvider).setTrackerDisabled(
            tracker.id,
            disabled,
          );
      ref.invalidate(trackersProvider);
      ref.invalidate(employeeTrackerFeedProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${tracker.trackerId} ${disabled ? 'disabled' : 'enabled'}',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update tracker: $error')),
      );
    }
  }

  /// Tracker detail with the enable/disable action.
  Future<void> _showDetail(Tracker tracker) async {
    final employees =
        ref.read(allEmployeesProvider).value ?? const <AppUser>[];
    final holder = _holderName(employees, tracker.assignedToEmployeeId);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tracker.trackerId),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KVRow(
                label: 'Status',
                value: '',
                trailing: StatusChip(status: tracker.status.label),
              ),
              KVRow(label: 'Model', value: tracker.model),
              KVRow(
                label: 'Serial',
                value: tracker.serial.isEmpty ? '—' : tracker.serial,
              ),
              KVRow(
                label: 'Assigned to',
                value: holder ??
                    (tracker.assignedToEmployeeId == null
                        ? 'Unassigned'
                        : 'Employee'),
              ),
              KVRow(
                label: 'Session start',
                value: tracker.sessionStartTime == null
                    ? '—'
                    : formatDayTime(tracker.sessionStartTime!),
                divider: false,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          if (tracker.status == TrackerStatus.available ||
              tracker.status == TrackerStatus.disabled)
            TextButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await _setDisabled(
                  tracker,
                  tracker.status != TrackerStatus.disabled,
                );
              },
              child: Text(tracker.status == TrackerStatus.disabled
                  ? 'Enable'
                  : 'Disable'),
            ),
        ],
      ),
    );
  }

  Future<void> _openProjects() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _ProjectsDialog(),
    );
    ref.invalidate(projectsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final trackersAsync = ref.watch(trackersProvider);
    final sessionsAsync = ref.watch(activeSessionsProvider);

    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Trackers',
        bell: false,
        actions: [
          IconButton(
            tooltip: 'Projects',
            icon: const Icon(Icons.folder_outlined),
            onPressed: _openProjects,
          ),
          const SizedBox(width: 4),
        ],
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.trackerManagement),
      body: trackersAsync.when(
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
        data: (trackers) => sessionsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Could not load sessions.\n$error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (sessions) => _buildBody(trackers, sessions),
        ),
      ),
    );
  }

  Widget _buildBody(List<Tracker> trackers, List<TrackerSession> sessions) {
    final now = DateTime.now();
    final employees =
        ref.watch(allEmployeesProvider).value ?? const <AppUser>[];
    final employeeNames = {
      for (final employee in employees) employee.id: employee.name
    };

    final sessionByTracker = <String, TrackerSession>{};
    for (final session in sessions) {
      sessionByTracker[session.trackerId] = session;
    }

    final available = trackers
        .where((t) =>
            t.status == TrackerStatus.available ||
            t.status == TrackerStatus.disabled)
        .toList()
      ..sort((a, b) => a.trackerId.compareTo(b.trackerId));
    final inUse = trackers
        .where((t) =>
            t.status == TrackerStatus.inUse ||
            t.status == TrackerStatus.pendingConfirmation)
        .toList()
      ..sort((a, b) => a.trackerId.compareTo(b.trackerId));
    final trackerCodes = {
      for (final tracker in trackers) tracker.id: tracker.trackerId
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle('Available Trackers'),
          Expanded(
            flex: 8,
            child: available.isEmpty
                ? const _EmptyList('No trackers available right now.')
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 4),
                    itemCount: available.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final tracker = available[index];
                      return _availableTile(tracker);
                    },
                  ),
          ),
          _sectionTitle('In Use Trackers'),
          Expanded(
            flex: 8,
            child: inUse.isEmpty
                ? const _EmptyList('No trackers in use.')
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 4),
                    itemCount: inUse.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final tracker = inUse[index];
                      final session = sessionByTracker[tracker.id];
                      final holderId =
                          session?.employeeId ?? tracker.assignedToEmployeeId;
                      return _inUseTile(
                        tracker,
                        holderName: employeeNames[holderId] ??
                            (holderId == null ? 'Employee' : 'Employee'),
                        projectName: session?.projectName,
                        startTime: session?.startTime ??
                            tracker.sessionStartTime,
                        now: now,
                      );
                    },
                  ),
          ),
          _sectionTitle('Tracker Usage'),
          _segmented(),
          const SizedBox(height: 6),
          Expanded(
            flex: 9,
            child: _usageCard(trackerCodes),
          ),
        ],
      ),
    );
  }

  String? _holderName(List<AppUser> employees, String? employeeId) {
    for (final employee in employees) {
      if (employee.id == employeeId) return employee.name;
    }
    return null;
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
      child: Text(title, style: AppText.sectionTitle),
    );
  }

  Widget _segmented() {
    Widget button(String label, String value) {
      final active = _period == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _period = value),
          child: Container(
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? AppColors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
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
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? AppColors.teal : AppColors.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 42,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          button('Weekly', 'Week'),
          button('Monthly', 'Month'),
        ],
      ),
    );
  }

  Widget _availableTile(Tracker tracker) {
    final disabled = tracker.status == TrackerStatus.disabled;
    return GestureDetector(
      onTap: () => _showDetail(tracker),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            IconBadge(
              icon: disabled ? Icons.gps_off : Icons.gps_fixed,
              size: 38,
              radius: 19,
              background:
                  disabled ? const Color(0xFFF1F5F9) : AppColors.tealSoft,
              color: disabled ? AppColors.muted : AppColors.teal,
              iconSize: 18,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tracker.trackerId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    disabled ? 'Disabled' : 'Available',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (disabled)
              TextButton(
                onPressed: () => _setDisabled(tracker, false),
                child: const Text('Enable'),
              )
            else
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Color(0xFF22C55E),
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _inUseTile(
    Tracker tracker, {
    required String holderName,
    required String? projectName,
    required DateTime? startTime,
    required DateTime now,
  }) {
    final elapsed =
        startTime == null ? Duration.zero : now.difference(startTime);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          const IconBadge(
            icon: Icons.gps_fixed,
            size: 38,
            radius: 19,
            background: AppColors.amberBg,
            color: _orange,
            iconSize: 18,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tracker.trackerId,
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
                    text: 'Used by: ',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                    children: [
                      TextSpan(
                        text: holderName,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                        text: projectName ?? '—',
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
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatElapsed(elapsed),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _orange,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _usageCard(Map<String, String> trackerCodes) {
    final usage = ref.watch(usageReportProvider(_period));
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: usage.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text(
            'Could not load usage.\n$error',
            textAlign: TextAlign.center,
            style: AppText.small,
          ),
        ),
        data: (report) {
          final entries = report.perTracker.entries.toList()
            ..sort((a, b) => (b.value['totalMinutes'] as int)
                .compareTo(a.value['totalMinutes'] as int));
          final maxMinutes = entries.isEmpty
              ? 0
              : entries
                  .map((e) => e.value['totalMinutes'] as int)
                  .reduce((a, b) => a > b ? a : b);
          final totalHours = report.totalMinutes / 60;
          final label = _period == 'Week' ? 'this week' : 'this month';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: 'Total usage $label: ',
                  style: AppText.small,
                  children: [
                    TextSpan(
                      text: '${totalHours.toStringAsFixed(1)} hours',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: entries.isEmpty
                    ? const Align(
                        alignment: Alignment.topLeft,
                        child: Text('No usage in this period.',
                            style: AppText.small),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 2),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 9),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final minutes = entry.value['totalMinutes'] as int;
                          final hours = minutes / 60;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      trackerCodes[entry.key] ??
                                          'Tracker ${entry.key.length > 6 ? entry.key.substring(0, 6) : entry.key}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${hours.toStringAsFixed(1)} hrs',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: maxMinutes == 0
                                      ? 0
                                      : (minutes / maxMinutes)
                                          .clamp(0.0, 1.0),
                                  minHeight: 8,
                                  backgroundColor: const Color(0xFFE5E7EB),
                                  color: AppColors.teal,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Admin project list: add a project, or enable/disable one.
class _ProjectsDialog extends ConsumerStatefulWidget {
  const _ProjectsDialog();

  @override
  ConsumerState<_ProjectsDialog> createState() => _ProjectsDialogState();
}

class _ProjectsDialogState extends ConsumerState<_ProjectsDialog> {
  final _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _readableError(Object error) {
    final text = error.toString();
    final colon = text.indexOf(': ');
    return colon >= 0 ? text.substring(colon + 2) : text;
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(supabaseServiceProvider).addProject(name);
      ref.invalidate(projectsProvider);
      _name.clear();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_readableError(error))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggle(TrackerProject project) async {
    try {
      await ref.read(supabaseServiceProvider).setProjectActive(
            project.id,
            !project.isActive,
          );
      ref.invalidate(projectsProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_readableError(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects =
        ref.watch(projectsProvider).value ?? const <TrackerProject>[];
    return AlertDialog(
      title: const Text('Projects'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'New project name',
                      contentPadding: EdgeInsets.symmetric(
                          horizontal: 12, vertical: 13),
                    ),
                    onSubmitted: (_) => _saving ? null : _add(),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 78,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _add,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('Add'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 240,
              child: projects.isEmpty
                  ? const Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('No projects yet. Add one above.',
                            style: AppText.small),
                      ),
                    )
                  : ListView.separated(
                      itemCount: projects.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final project = projects[index];
                        return SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            project.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          subtitle: Text(
                            project.isActive ? 'Active' : 'Inactive',
                            style: AppText.small,
                          ),
                          value: project.isActive,
                          activeThumbColor: AppColors.teal,
                          onChanged: (_) => _toggle(project),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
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
