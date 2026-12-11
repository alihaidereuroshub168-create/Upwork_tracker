import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

class AddEmployeeScreen extends ConsumerStatefulWidget {
  const AddEmployeeScreen({super.key});
  @override
  ConsumerState<AddEmployeeScreen> createState() => _AddEmployeeScreenState();
}

class _AddEmployeeScreenState extends ConsumerState<AddEmployeeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  String _department = 'Field Operations';
  final _departments = [
    'Field Operations',
    'Logistics',
    'Sales',
    'Support',
    'HR'
  ];
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Widget _field(
    TextEditingController c,
    String label,
    IconData icon, {
    TextInputType type = TextInputType.text,
    String? hint,
  }) {
    return AppField(
      label: label,
      child: TextFormField(
        controller: c,
        keyboardType: type,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Icon(icon),
        ),
        validator: (v) =>
            (v == null || v.trim().isEmpty) ? '$label is required' : null,
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(authServiceProvider).inviteEmployee(
            name: _name.text,
            email: _email.text,
            department: _department,
            phone: _phone.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Invitation sent to ${_email.text.trim()}. They must verify their email before signing in.',
          ),
        ),
      );
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add employee: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Add Employee',
        bell: false,
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.addEmployee),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 2, bottom: 18),
                child: Text(
                  'Create an employee account. They receive an email invite and set their own password before requesting trackers.',
                  style: AppText.small,
                ),
              ),
              _field(
                _name,
                'Full name',
                Icons.person_outline,
                hint: 'e.g. Ali Raza',
              ),
              _field(
                _email,
                'Email',
                Icons.mail_outline,
                type: TextInputType.emailAddress,
                hint: 'name@company.com',
              ),
              _field(
                _phone,
                'Phone',
                Icons.phone_outlined,
                type: TextInputType.phone,
                hint: '+92 300 0000000',
              ),
              AppField(
                label: 'Department',
                child: DropdownButtonFormField<String>(
                  initialValue: _department,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.business_outlined),
                  ),
                  items: _departments
                      .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                      .toList(),
                  onChanged: (v) => setState(() => _department = v!),
                ),
              ),
              const SizedBox(height: 6),
              PillButton(
                label: _saving ? 'Sending invite…' : 'Add employee',
                icon: Icons.check,
                busy: _saving,
                onPressed: _save,
              ),
              const SizedBox(height: 12),
              PillButton(
                label: 'Cancel',
                variant: PillButtonVariant.outline,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
