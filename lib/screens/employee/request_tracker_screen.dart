import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/tracker_employee_status.dart';
import '../../models/tracker_want_request.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui_kit.dart';

/// Employee "Request" tab.
///
/// Requesting a tracker now lives on the Trackers tab, so this screen shows
/// only trackers that are currently in use. When someone asks the signed-in
/// employee for the tracker they are using, the holder accepts or rejects the
/// request here.
class RequestTrackerScreen extends ConsumerStatefulWidget {
  const RequestTrackerScreen({super.key});
  @override
  ConsumerState<RequestTrackerScreen> createState() =>
      _RequestTrackerScreenState();
}

class _RequestTrackerScreenState extends ConsumerState<RequestTrackerScreen> {
  String? _busyRequestId;

  Future<void> _decide(TrackerWantRequest request, bool accept) async {
    final me = ref.read(currentAppUserProvider).value;
    final session =
        me == null ? null : ref.read(myActiveSessionProvider(me.id)).value;
    setState(() => _busyRequestId = request.id);
    try {
      await ref.read(supabaseServiceProvider).decideWantRequest(
            requestId: request.id,
            accept: accept,
          );
      if (accept && session != null) {
        ref.read(notificationServiceProvider).cancelReminder(session.id);
      }
      if (me != null) {
        ref.invalidate(holderWantRequestsProvider(me.id));
        ref.invalidate(myActiveSessionProvider(me.id));
        ref.invalidate(mySessionsProvider(me.id));
      }
      ref.invalidate(employeeTrackerFeedProvider);
      ref.invalidate(employeeTrackersProvider);
      ref.invalidate(availableTrackersProvider);
      ref.invalidate(trackersProvider);
      ref.invalidate(activeSessionsProvider);
      if (accept) ref.invalidate(reservationsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accept
                ? 'Accepted — ${request.trackerCode} is reserved for '
                    '${request.requesterName} for 5 minutes.'
                : 'Rejected — you keep using ${request.trackerCode}.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_readableError(error))),
      );
    } finally {
      if (mounted) setState(() => _busyRequestId = null);
    }
  }

  String _readableError(Object error) {
    final text = error.toString();
    final colon = text.indexOf(': ');
    return colon >= 0 ? text.substring(colon + 2) : text;
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentAppUserProvider).value;
    final feedAsync = ref.watch(employeeTrackerFeedProvider);
    final holderRequests = me == null
        ? const <TrackerWantRequest>[]
        : ref.watch(holderWantRequestsProvider(me.id)).value ??
            const <TrackerWantRequest>[];
    final activeSession = me == null
        ? null
        : ref.watch(myActiveSessionProvider(me.id)).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Requests')),
      bottomNavigationBar: const EmployeeBottomNav(currentIndex: 2),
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
          final inUse = feed.where((t) => t.isInUse).toList();
          if (inUse.isEmpty) {
            return const EmptyState(
              icon: Icons.gps_off,
              title: 'No trackers in use',
              body:
                  'When a tracker is in use and someone asks for it, the request appears here.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 2, bottom: 14),
                child: Text(
                  'Trackers currently in use. If someone asks for the tracker '
                  'you are using, accept or reject their request here.',
                  style: AppText.small,
                ),
              ),
              for (final tracker in inUse)
                _trackerCard(
                  tracker,
                  mine: activeSession?.trackerId == tracker.id,
                  requests: holderRequests
                      .where((r) => r.trackerId == tracker.id && r.isPending)
                      .toList(),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _trackerCard(
    TrackerEmployeeStatus tracker, {
    required bool mine,
    required List<TrackerWantRequest> requests,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: mine ? _orange : AppColors.line,
          width: mine ? 1.6 : 1,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                icon: Icons.gps_fixed,
                size: 40,
                radius: 20,
                background: mine ? AppColors.amberBg : AppColors.tealSoft,
                color: mine ? _orange : AppColors.teal,
                iconSize: 19,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tracker.trackerCode,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      mine ? 'In use by you' : 'In use',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (mine)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.amberBg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Text(
                    'Your tracker',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _orange,
                    ),
                  ),
                ),
            ],
          ),
          if (tracker.taskName != null && tracker.taskName!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              tracker.taskName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.muted,
              ),
            ),
          ],
          if (mine && requests.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            for (var i = 0; i < requests.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _requestTile(requests[i]),
            ],
          ] else if (mine) ...[
            const SizedBox(height: 8),
            const Text('No pending requests for your tracker.',
                style: AppText.small),
          ],
        ],
      ),
    );
  }

  Widget _requestTile(TrackerWantRequest request) {
    final busy = _busyRequestId == request.id;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.amberBg.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${request.requesterName} wants to use ${request.trackerCode}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'Accept to release it for 5 minutes. Reject to keep using it.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.small,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: PillButton(
                  label: 'Accept',
                  small: true,
                  busy: busy,
                  onPressed: busy ? null : () => _decide(request, true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton(
                    onPressed: busy ? null : () => _decide(request, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.redFg,
                      minimumSize: const Size.fromHeight(40),
                      side: const BorderSide(
                        color: AppColors.redFg,
                        width: 1.4,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text(
                      'Reject',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const _orange = Color(0xFFD97706);
