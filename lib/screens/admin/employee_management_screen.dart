import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app_routes.dart';
import '../../models/app_user.dart';
import '../../providers/providers.dart';
import '../../widgets/app_drawer.dart';

class EmployeeManagementScreen extends ConsumerStatefulWidget {
  const EmployeeManagementScreen({super.key});
  @override
  ConsumerState<EmployeeManagementScreen> createState() =>
      _EmployeeManagementScreenState();
}

class _EmployeeManagementScreenState
    extends ConsumerState<EmployeeManagementScreen> {
  String _query = '';

  void _showDetail(AppUser e) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(e.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ID: ${e.id}'),
            Text('Email: ${e.email}'),
            Text('Phone: ${e.phone ?? 'Not provided'}'),
            Text('Department: ${e.department}'),
            const Text('Role: Employee'),
            Text('Status: ${e.isActive ? 'Active' : 'Inactive'}'),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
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
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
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
            style: TextButton.styleFrom(foregroundColor: Colors.red),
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
          SnackBar(content: Text('Could not remove employee: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final employeesAsync = ref.watch(allEmployeesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Employee Management')),
      drawer: const AppDrawer(currentRoute: AppRoutes.employeeManagement),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.pushNamed(context, AppRoutes.addEmployee),
        child: const Icon(Icons.add),
      ),
      body: employeesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load employees:\n$error')),
        data: (employees) {
          final list = employees
              .where((e) =>
                  e.name.toLowerCase().contains(_query.toLowerCase()) ||
                  e.department.toLowerCase().contains(_query.toLowerCase()))
              .toList();
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search employees',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: list.isEmpty
                      ? const Center(child: Text('No employees found'))
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final e = list[i];
                            final status = e.isActive ? 'Active' : 'Inactive';
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF0F766E),
                                  child: Text(
                                    e.name.isEmpty ? '?' : e.name[0],
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  e.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text('Employee • ${e.department}'),
                                trailing: Chip(
                                  label: Text(
                                    status,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  backgroundColor: e.isActive
                                      ? Colors.green.withValues(alpha: 0.12)
                                      : Colors.grey.withValues(alpha: 0.15),
                                  side: BorderSide.none,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onTap: () => _showDetail(e),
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
