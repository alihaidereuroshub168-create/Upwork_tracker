import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'models/app_user.dart';
import 'providers/providers.dart';
import 'screens/auth/set_password_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/admin/admin_login_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/employee_management_screen.dart';
import 'screens/admin/add_employee_screen.dart';
import 'screens/admin/tracker_management_screen.dart';
import 'screens/admin/add_tracker_screen.dart';
import 'screens/admin/tracker_availability_screen.dart';
import 'screens/admin/pending_requests_screen.dart';
import 'screens/admin/active_sessions_screen.dart';
import 'screens/admin/notifications_screen.dart';
import 'screens/admin/usage_reports_screen.dart';
import 'screens/admin/app_settings_screen.dart';
import 'screens/admin/projects_screen.dart';
import 'screens/employee/employee_login_screen.dart';
import 'screens/employee/employee_dashboard_screen.dart';
import 'screens/employee/available_trackers_screen.dart';
import 'screens/employee/request_tracker_screen.dart';
import 'screens/employee/active_tracker_session_screen.dart';
import 'screens/employee/usage_confirmation_screen.dart';
import 'screens/employee/my_usage_history_screen.dart';
import 'screens/employee/my_profile_screen.dart';

class AppRoutes {
  static const roleSelection = '/role-selection';
  static const adminLogin = '/admin-login';
  static const adminDashboard = '/admin-dashboard';
  static const employeeManagement = '/employee-management';
  static const addEmployee = '/add-employee';
  static const trackerManagement = '/tracker-management';
  static const addTracker = '/add-tracker';
  static const trackerAvailability = '/tracker-availability';
  static const pendingRequests = '/pending-requests';
  static const activeSessions = '/active-sessions';
  static const notifications = '/notifications';
  static const usageReports = '/usage-reports';
  static const appSettings = '/app-settings';
  static const projects = '/projects';
  static const employeeLogin = '/employee-login';
  static const employeeDashboard = '/employee-dashboard';
  static const availableTrackers = '/available-trackers';
  static const requestTracker = '/request-tracker';
  static const activeTrackerSession = '/active-tracker-session';
  static const usageConfirmation = '/usage-confirmation';
  static const myUsageHistory = '/my-usage-history';
  static const myProfile = '/my-profile';
  static const setPassword = '/set-password';

  static Map<String, WidgetBuilder> routes = {
    roleSelection: (_) => const RoleSelectionScreen(),
    adminLogin: (_) => const AdminLoginScreen(),
    adminDashboard: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: AdminDashboardScreen(),
        ),
    employeeManagement: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: EmployeeManagementScreen(),
        ),
    addEmployee: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: AddEmployeeScreen(),
        ),
    trackerManagement: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: TrackerManagementScreen(),
        ),
    addTracker: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: AddTrackerScreen(),
        ),
    trackerAvailability: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: TrackerAvailabilityScreen(),
        ),
    pendingRequests: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: PendingRequestsScreen(),
        ),
    activeSessions: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: ActiveSessionsScreen(),
        ),
    notifications: (_) => const _AuthenticatedGuard(
          child: NotificationsScreen(),
        ),
    usageReports: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: UsageReportsScreen(),
        ),
    appSettings: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: AppSettingsScreen(),
        ),
    projects: (_) => const _RoleGuard(
          role: UserRole.admin,
          child: ProjectsScreen(),
        ),
    employeeLogin: (_) => const EmployeeLoginScreen(),
    employeeDashboard: (_) => const _RoleGuard(
          role: UserRole.employee,
          child: EmployeeDashboardScreen(),
        ),
    availableTrackers: (_) => const _RoleGuard(
          role: UserRole.employee,
          child: AvailableTrackersScreen(),
        ),
    requestTracker: (_) => const _RoleGuard(
          role: UserRole.employee,
          child: RequestTrackerScreen(),
        ),
    activeTrackerSession: (_) => const _RoleGuard(
          role: UserRole.employee,
          child: ActiveTrackerSessionScreen(),
        ),
    usageConfirmation: (_) => const _RoleGuard(
          role: UserRole.employee,
          child: UsageConfirmationScreen(),
        ),
    myUsageHistory: (_) => const _RoleGuard(
          role: UserRole.employee,
          child: MyUsageHistoryScreen(),
        ),
    myProfile: (_) => const _RoleGuard(
          role: UserRole.employee,
          child: MyProfileScreen(),
        ),
    // Reached from an email deep link, not from a menu — no role guard,
    // because the invite session is exactly what this screen needs.
    setPassword: (_) => const SetPasswordScreen(),
  };
}

class _RoleGuard extends ConsumerWidget {
  final UserRole role;
  final Widget child;

  const _RoleGuard({required this.role, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(currentAppUserProvider).when(
          loading: () => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => _AccessDenied(
            message: 'Could not verify your account.\n$error',
          ),
          data: (user) {
            if (user == null) return const RoleSelectionScreen();
            if (!user.isActive) {
              return const _AccessDenied(
                message: 'Your account is inactive. Contact an administrator.',
                canSignOut: true,
              );
            }
            if (user.role != role) {
              return const _AccessDenied(
                message: 'This screen is not available for your account.',
                canSignOut: true,
              );
            }
            return child;
          },
        );
  }
}

class _AuthenticatedGuard extends ConsumerWidget {
  final Widget child;

  const _AuthenticatedGuard({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(currentAppUserProvider).when(
          loading: () => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => _AccessDenied(
            message: 'Could not verify your account.\n$error',
          ),
          data: (user) {
            if (user == null) return const RoleSelectionScreen();
            if (!user.isActive) {
              return const _AccessDenied(
                message: 'Your account is inactive. Contact an administrator.',
                canSignOut: true,
              );
            }
            return child;
          },
        );
  }
}

class _AccessDenied extends ConsumerWidget {
  final String message;
  final bool canSignOut;

  const _AccessDenied({
    required this.message,
    this.canSignOut = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              if (canSignOut) ...[
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    await ref.read(authServiceProvider).signOut();
                    if (context.mounted) {
                      Navigator.pushNamedAndRemoveUntil(
                        context,
                        AppRoutes.roleSelection,
                        (_) => false,
                      );
                    }
                  },
                  child: const Text('Sign out'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
