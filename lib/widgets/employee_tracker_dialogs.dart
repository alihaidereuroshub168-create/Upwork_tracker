import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_routes.dart';
import '../models/app_user.dart';
import '../models/tracker_session.dart';
import '../providers/providers.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'ui_kit.dart';

/// Usage history dialog used by both employee tracker screens. Shows the
/// employee's own sessions: tracker, project, date and duration.
class EmployeeUsageHistoryDialog extends ConsumerWidget {
  const EmployeeUsageHistoryDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentAppUserProvider).value;
    if (user == null) {
      return const AlertDialog(title: Text('Usage History'));
    }
    final sessions =
        ref.watch(mySessionsProvider(user.id)).value ?? const <TrackerSession>[];
    final feed = ref.watch(employeeTrackerFeedProvider).value ?? const [];
    final codes = {for (final tracker in feed) tracker.id: tracker.trackerCode};

    return AlertDialog(
      title: const Text('Usage History'),
      content: SizedBox(
        width: 380,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Your recent tracker usage.', style: AppText.small),
            const SizedBox(height: 10),
            Expanded(
              child: sessions.isEmpty
                  ? const Align(
                      alignment: Alignment.topLeft,
                      child: Text('No usage yet.', style: AppText.small),
                    )
                  : ListView.separated(
                      itemCount: sessions.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final session = sessions[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      codes[session.trackerId] ??
                                          'Tracker',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    if (session.projectName != null &&
                                        session.projectName!.isNotEmpty)
                                      Text(
                                        session.projectName!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppText.small,
                                      ),
                                    Text(
                                      formatDayTime(session.startTime),
                                      style: AppText.small,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                formatDurationShort(session.duration),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ],
                          ),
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

/// Profile dialog: name, email, role, and sign out.
class EmployeeProfileDialog extends ConsumerWidget {
  const EmployeeProfileDialog({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(authServiceProvider).signOut();
    if (!context.mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.roleSelection,
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentAppUserProvider).value;
    return AlertDialog(
      title: const Text('Profile'),
      content: user == null
          ? const Text('Not signed in.', style: AppText.small)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: AppAvatar(name: user.name, size: 68, fontSize: 24),
                ),
                const SizedBox(height: 12),
                Text(
                  user.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _roleLabel(user),
                  textAlign: TextAlign.center,
                  style: AppText.small,
                ),
                const SizedBox(height: 16),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    children: [
                      KVRow(label: 'Name', value: user.name),
                      KVRow(label: 'Email', value: user.email),
                      KVRow(
                        label: 'Role',
                        value: _roleLabel(user),
                        divider: false,
                      ),
                    ],
                  ),
                ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (user != null)
          TextButton(
            onPressed: () => _signOut(context, ref),
            child: const Text(
              'Log out',
              style: TextStyle(color: AppColors.redFg),
            ),
          ),
      ],
    );
  }

  String _roleLabel(AppUser user) =>
      user.isAdmin ? 'Admin' : 'Employee';
}
