import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/tracker_request.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/tracker_card.dart';
import '../../app_routes.dart';

// Wired to Supabase: lists pending requests; Approve creates the session
// and marks the tracker In Use, Reject frees the tracker again. The
// human tracker code (TRK-101) is looked up from trackersProvider using
// the request's tracker uuid. Layout and text unchanged.
class PendingRequestsScreen extends ConsumerStatefulWidget {
  const PendingRequestsScreen({super.key});
  @override
  ConsumerState<PendingRequestsScreen> createState() =>
      _PendingRequestsScreenState();
}

class _PendingRequestsScreenState extends ConsumerState<PendingRequestsScreen> {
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
    // uuid -> human code (TRK-101) for display.
    final trackerCodes = <String, String>{};
    for (final t in ref.watch(trackersProvider).value ?? []) {
      trackerCodes[t.id] = t.trackerId;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Pending Requests')),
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
          if (requests.isEmpty) {
            return const Center(
              child: Text('No pending requests.'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: requests.length,
            itemBuilder: (_, i) {
              final r = requests[i];
              final code = trackerCodes[r.trackerId] ?? r.trackerName;
              final busy = _busyRequestId == r.id;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(r.employeeName,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                          StatusChip(status: r.status.label),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Tracker: $code • ${formatDay(r.requestedAt)}'),
                      Text('Purpose: ${r.purpose}'),
                      const SizedBox(height: 12),
                      if (r.status == RequestStatus.pending)
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: busy ? null : () => _decide(r, true),
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green),
                                child: const Text('Approve'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    busy ? null : () => _decide(r, false),
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                    side: const BorderSide(color: Colors.red)),
                                child: const Text('Reject'),
                              ),
                            ),
                          ],
                        )
                      else
                        Text('Decision: ${r.status.label}',
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: statusColor(r.status.label))),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
