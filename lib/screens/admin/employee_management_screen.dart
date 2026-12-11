import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

class EmployeeManagementScreen extends ConsumerStatefulWidget {
  const EmployeeManagementScreen({super.key});
  @override
  ConsumerState<EmployeeManagementScreen> createState() =>
      _EmployeeManagementScreenState();
}

class _EmployeeManagementScreenState
    extends ConsumerState<EmployeeManagementScreen> {
  String _query = '';

  /// The plain message an Edge Function returned.
  ///
  /// functions.invoke throws FunctionException, and `toString()` renders as
  /// "FunctionsHttpException(status: 409, details: {error: ...},
  /// reasonPhrase: Conflict)" — unreadable in a snackbar. The functions send
  /// {"error": "<sentence for the admin>"}, so show that instead.
  String _functionMessage(Object error, String fallback) {
    if (error is FunctionException) {
      final details = error.details;
      if (details is Map && details['error'] is String) {
        return details['error'] as String;
      }
    }
    return '$fallback $error';
  }

  void _showDetail(AppUser e) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            AppAvatar(name: e.name, size: 42),
            const SizedBox(width: 12),
            Expanded(child: Text(e.name)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KVRow(label: 'Email', value: e.email),
              KVRow(label: 'Phone', value: e.phone ?? 'Not provided'),
              KVRow(
                label: 'Department',
                value: e.department.isEmpty ? '—' : e.department,
              ),
              const KVRow(label: 'Role', value: 'Employee'),
              KVRow(
                label: 'Status',
                value: '',
                divider: false,
                trailing: StatusChip(
                  status: e.isActive ? 'Active' : 'Inactive',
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
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _resendInvite(e);
            },
            child: const Text('Resend invite'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _setEmployeeActive(e, !e.isActive);
            },
            child: Text(e.isActive ? 'Deactivate' : 'Activate'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _removeEmployee(e);
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.redFg),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  /// Sends a fresh set-password link. Invite links are one-time and expire
  /// after an hour, so this is the fix when an employee reports that their
  /// link shows "Link expired".
  Future<void> _resendInvite(AppUser employee) async {
    try {
      await ref.read(authServiceProvider).resendInvite(employee.email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'A new set-password link was sent to ${employee.email}.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  _functionMessage(error, 'Could not resend the invite:'))),
        );
      }
    }
  }

  Future<void> _setEmployeeActive(AppUser employee, bool isActive) async {
    try {
      final service = ref.read(authServiceProvider);
      if (isActive) {
        await service.activateEmployee(employee.id);
      } else {
        await service.deactivateEmployee(employee.id);
      }
      if (mounted) {
        // Re-read the list so the status label updates even if the realtime
        // event is delayed or dropped.
        ref.invalidate(allEmployeesProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${employee.name} ${isActive ? 'activated' : 'deactivated'}.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update employee: $error')),
        );
      }
    }
  }

  Future<void> _removeEmployee(AppUser employee) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove employee account?'),
        content: Text(
            'This permanently removes ${employee.name} and their account. Accounts with tracker history must be deactivated instead.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.redFg),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(authServiceProvider).removeEmployee(employee.id);
      if (mounted) {
        // A deleted row can never match a filtered subscription, so refresh
        // the list explicitly instead of waiting for a realtime event.
        ref.invalidate(allEmployeesProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${employee.name} was removed.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text(_functionMessage(error, 'Could not remove employee:'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final employeesAsync = ref.watch(allEmployeesProvider);
    return Scaffold(
      appBar: adminAppBar(context, title: 'Employee Management'),
      drawer: const AppDrawer(currentRoute: AppRoutes.employeeManagement),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.pushNamed(context, AppRoutes.addEmployee),
        child: const Icon(Icons.add, size: 27),
      ),
      body: employeesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text('Could not load employees:\n$error'),
        ),
        data: (employees) {
          final query = _query.toLowerCase();
          final list = employees
              .where((e) =>
                  e.name.toLowerCase().contains(query) ||
                  e.email.toLowerCase().contains(query) ||
                  e.department.toLowerCase().contains(query))
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 14),
                child: Text(
                  '${employees.length} employees · tap a person to manage their account',
                  style: AppText.small,
                ),
              ),
              AppSearchBar(
                hint: 'Search name, email or department',
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 14),
              if (list.isEmpty)
                const EmptyState(
                  icon: Icons.search,
                  title: 'No employees found',
                  body: 'Try a different name, email or department.',
                )
              else
                for (final e in list)
                  RowCard(
                    leading: AppAvatar(name: e.name),
                    title: e.name,
                    lines: [
                      'Employee · ${e.department.isEmpty ? 'No department' : e.department}',
                      e.email,
                    ],
                    trailing: StatusChip(
                      status: e.isActive ? 'Active' : 'Inactive',
                    ),
                    onTap: () => _showDetail(e),
                  ),
            ],
          );
        },
      ),
    );
  }
}
