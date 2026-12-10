import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../models/tracker_session.dart';
import '../../providers/providers.dart';
import '../../utils/format.dart';
import '../../widgets/section_title.dart';

class EmployeeDashboardScreen extends ConsumerStatefulWidget {
  const EmployeeDashboardScreen({super.key});

  @override
  ConsumerState<EmployeeDashboardScreen> createState() =>
      _EmployeeDashboardScreenState();
}

class _EmployeeDashboardScreenState
    extends ConsumerState<EmployeeDashboardScreen> {
  int _index = 0;

  void _onTap(int index) {
    if (index == 0) {
      setState(() => _index = 0);
      return;
    }
    final route = switch (index) {
      1 => AppRoutes.availableTrackers,
      2 => AppRoutes.myUsageHistory,
      _ => AppRoutes.myProfile,
    };
    Navigator.pushNamed(context, route);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications),
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.notifications),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: _onTap,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF0F766E),
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.dashboard), label: 'Dashboard'),
          BottomNavigationBarItem(
              icon: Icon(Icons.gps_fixed), label: 'Trackers'),
          BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
      body: ref.watch(currentAppUserProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Center(child: Text('Could not load your profile: $error')),
            data: (user) {
              if (user == null) {
                return const Center(
                    child: Text('Sign in to view your dashboard.'));
              }
              return _DashboardBody(user: user);
            },
          ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  final AppUser user;

  const _DashboardBody({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeSession = ref.watch(myActiveSessionProvider(user.id));
    final history = ref.watch(mySessionsProvider(user.id));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hello, ${user.name}',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          Text(user.department, style: TextStyle(color: Colors.grey[600])),
          const SizedBox(height: 16),
          activeSession.when(
            loading: () => const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (error, _) => Card(
              child: ListTile(
                title: const Text('Could not load active session'),
                subtitle: Text('$error'),
              ),
            ),
            data: (session) => session == null
                ? _noActiveSession(context)
                : _activeSessionCard(context, session),
          ),
          const SectionTitle(title: 'Quick Actions'),
          Row(
            children: [
              Expanded(
                child: _action(context, Icons.add_location_alt,
                    'Request Tracker', AppRoutes.requestTracker),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _action(context, Icons.gps_fixed, 'Available Trackers',
                    AppRoutes.availableTrackers),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _action(context, Icons.check_circle, 'Confirm Usage',
                    AppRoutes.usageConfirmation),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _action(context, Icons.history, 'My Usage History',
                    AppRoutes.myUsageHistory),
              ),
            ],
          ),
          SectionTitle(
            title: 'Recent Activity',
            onSeeAll: () =>
                Navigator.pushNamed(context, AppRoutes.myUsageHistory),
          ),
          history.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Text('Could not load activity: $error'),
            data: (sessions) => sessions.isEmpty
                ? const Card(
                    child: ListTile(title: Text('No usage history yet.')),
                  )
                : Column(
                    children: sessions.take(3).map((session) {
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.history,
                              color: Color(0xFF0F766E)),
                          title: Text(
                              'Session ${_shortId(session.id)} • ${formatDurationShort(session.duration)}'),
                          subtitle: Text(formatDayTime(session.startTime)),
                          trailing: Text(
                            session.status.label,
                            style: TextStyle(
                              color: session.isActive
                                  ? Colors.green
                                  : Colors.grey[700],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _noActiveSession(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.gps_off, color: Color(0xFF0F766E), size: 36),
            const SizedBox(height: 8),
            const Text('No active tracker session'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.availableTrackers),
              child: const Text('Browse Available Trackers'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activeSessionCard(BuildContext context, TrackerSession session) {
    return Card(
      color: const Color(0xFF0F766E),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.gps_fixed, color: Colors.white),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'My Active Tracker',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold),
                  ),
                ),
                Chip(
                  label: Text('LIVE',
                      style: TextStyle(color: Colors.green, fontSize: 11)),
                  backgroundColor: Colors.white,
                  side: BorderSide.none,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _TrackerLabel(trackerId: session.trackerId),
            Text(
              'Started ${formatDayTime(session.startTime)} • ${formatDurationShort(session.duration)}',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pushNamed(
                    context, AppRoutes.activeTrackerSession),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF0F766E)),
                child: const Text('View Session'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _action(
      BuildContext context, IconData icon, String label, String route) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.pushNamed(context, route),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            children: [
              Icon(icon, color: const Color(0xFF0F766E), size: 28),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackerLabel extends ConsumerWidget {
  final String trackerId;

  const _TrackerLabel({required this.trackerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracker = ref.watch(employeeTrackerByIdProvider(trackerId));
    return tracker.when(
      loading: () =>
          const Text('Loading tracker…', style: TextStyle(color: Colors.white)),
      error: (error, _) => Text('Tracker status unavailable: $error',
          style: const TextStyle(color: Colors.white)),
      data: (value) => Text(
        value?.trackerId ?? 'Tracker unavailable',
        style: const TextStyle(
            color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }
}

String _shortId(String id) =>
    id.length > 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase();
