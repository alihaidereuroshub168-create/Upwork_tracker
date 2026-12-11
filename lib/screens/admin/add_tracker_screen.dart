import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

class AddTrackerScreen extends ConsumerStatefulWidget {
  const AddTrackerScreen({super.key});
  @override
  ConsumerState<AddTrackerScreen> createState() => _AddTrackerScreenState();
}

class _AddTrackerScreenState extends ConsumerState<AddTrackerScreen> {
  final _formKey = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _model = TextEditingController();
  final _serial = TextEditingController();
  String _category = 'Vehicle';
  String _status = 'Available';
  bool _saving = false;

  @override
  void dispose() {
    _id.dispose();
    _model.dispose();
    _serial.dispose();
    super.dispose();
  }

  Widget _field(
    TextEditingController c,
    String label,
    IconData icon,
    String hint,
  ) {
    return AppField(
      label: label,
      child: TextFormField(
        controller: c,
        decoration: InputDecoration(hintText: hint, prefixIcon: Icon(icon)),
        validator: (v) =>
            (v == null || v.trim().isEmpty) ? '$label is required' : null,
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final status = _status == 'Maintenance'
        ? TrackerStatus.disabled
        : TrackerStatus.available;
    final tracker = Tracker(
      id: '',
      trackerId: _id.text.trim(),
      name: _model.text.trim(),
      deviceRef: '',
      model: _model.text.trim(),
      serial: _serial.text.trim(),
      category: _category,
      status: status,
      createdAt: DateTime.now(),
    );
    try {
      await ref.read(supabaseServiceProvider).addTracker(tracker);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Tracker ${_id.text.trim()} added successfully')),
      );
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add tracker: $error')),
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
        title: 'Add Tracker',
        bell: false,
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.addTracker),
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
                  'Register a new tracker so employees can request it.',
                  style: AppText.small,
                ),
              ),
              _field(_id, 'Tracker ID', Icons.gps_fixed, 'TRK-109'),
              _field(
                _model,
                'Model name',
                Icons.layers_outlined,
                'e.g. GPS Pro X2',
              ),
              _field(_serial, 'Serial / IMEI', Icons.memory, '15-digit IMEI'),
              AppField(
                label: 'Category',
                child: DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: ['Vehicle', 'Personal', 'Asset']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _category = v!),
                ),
              ),
              AppField(
                label: 'Status',
                child: DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.flag_outlined),
                  ),
                  items: ['Available', 'Maintenance']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setState(() => _status = v!),
                ),
              ),
              const SizedBox(height: 6),
              PillButton(
                label: _saving ? 'Saving…' : 'Add tracker',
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
