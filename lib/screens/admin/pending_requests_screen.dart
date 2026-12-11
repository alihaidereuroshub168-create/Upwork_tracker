import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker_request.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

// Wired to Supabase: lists pending requests; Approve creates the session
// and marks the tracker In Use, Reject frees the tracker again.
class PendingRequestsScreen extends ConsumerStatefulWidget {
  const PendingRequestsScreen({super.key});
  @override
  ConsumerState<PendingRequestsScreen> createState() =>
      _PendingRequestsScreenState();
}

class _PendingRequestsScreenState
    extends ConsumerState<PendingRequestsScreen> {
  /// Id of the request currently being decided (buttons disabled meanwhile).
  String? _busyRequestId;

  Future<void> _decide(TrackerRequest r, bool approve) async {
    setState(() => _busyRequestId = r.id);
    try {
      final store = ref.read(supabaseServiceProvider);
      if (approve) {
        await store.approveRequest(requestId: r.id);
      } else {
        await store.rejectRequest(requestId: r.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'Request ${r.trackerCode ?? r.trackerName} ${approve ? 'Approved' : 'Rejected'}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_readableError(e))),
      );
    } finally {
      if (mounted) {
        // The pending list is a server-filtered realtime stream: when a
        // request leaves "pending", the client never receives a matching
        // update, so the decided row/counter would stay stale. Refresh the
        // affected lists explicitly (also covers a request decided twice).
        ref.invalidate(pendingRequestsProvider);
        ref.invalidate(trackersProvider);
        ref.invalidate(activeSessionsProvider);
        setState(() => _busyRequestId = null);
      }
    }
  }

  /// Strip the exception class name so the user sees the message only.
  String _readableError(Object e) {
    final text = e.toString();
    final colon = text.indexOf(': ');
    return colon >= 0 ? text.substring(colon + 2) : text;
  }

  @override
  Widget build(BuildContext context) {
    final requestsAsync = ref.watch(pendingRequestsProvider);
    final trackerCodes = <String, String>{};
    for (final t in ref.watch(trackersProvider).value ?? []) {
      trackerCodes[t.id] = t.trackerId;
    }

    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Pending Requests',
        bell: false,
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.pendingRequests),
      body: requestsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not load requests.\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (requests) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 16),
                child: Text(
                  requests.isEmpty
                      ? 'All caught up'
                      : '${requests.length} request${requests.length > 1 ? 's' : ''} waiting for your decision',
                  style: AppText.small,
                ),
              ),
              if (requests.isEmpty)
                const EmptyState(
                  icon: Icons.check_circle_outline,
                  title: 'No pending requests',
                  body: 'New employee requests will appear here for approval.',
                )
              else
                for (final r in requests)
                  AppCard(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AppAvatar(name: r.employeeName),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(r.employeeName,
                                      style: AppText.cardTitle),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Requested ${formatDayTime(r.requestedAt)}',
                                    style: AppText.small,
                                  ),
                                ],
                              ),
                            ),
                            const StatusChip(status: 'Pending'),
                          ],
                        ),
                        const SizedBox(height: 8),
                        KVRow(
                          label: 'Tracker',
                          value: trackerCodes[r.trackerId] ??
                              (r.trackerName.isEmpty
                                  ? (r.trackerCode ?? '—')
                                  : r.trackerName),
                        ),
                        KVRow(
                          label: 'Dates',
                          value:
                              '${formatDay(r.fromDate)} → ${formatDay(r.toDate)}',
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            r.purpose.isEmpty
                                ? 'No purpose provided.'
                                : r.purpose,
                            style: AppText.body.copyWith(fontSize: 13.5),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: PillButton(
                                label: 'Reject',
                                icon: Icons.close,
                                variant: PillButtonVariant.outline,
                                busy: _busyRequestId == r.id,
                                onPressed: () => _decide(r, false),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: PillButton(
                                label: 'Approve',
                                icon: Icons.check,
                                busy: _busyRequestId == r.id,
                                onPressed: () => _decide(r, true),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              if (requests.isEmpty) const SizedBox(height: 4),
              const SizedBox(height: 8),
              PillButton(
                label: 'Check tracker availability',
                icon: Icons.calendar_month,
                variant: PillButtonVariant.tonal,
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.trackerAvailability),
              ),
            ],
          );
        },
      ),
    );
  }
}
