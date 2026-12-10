import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../widgets/app_drawer.dart';
import '../../app_routes.dart';
import '../../models/tracker.dart';
import '../../providers/providers.dart';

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

  Widget _field(TextEditingController c, String label, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: c,
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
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
      appBar: AppBar(title: const Text('Add Tracker')),
      drawer: const AppDrawer(currentRoute: AppRoutes.addTracker),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(_id, 'Tracker ID (e.g. TRK-108)', Icons.qr_code),
              _field(_model, 'Model (e.g. GPS Pro X1)', Icons.devices),
              _field(_serial, 'Serial Number', Icons.numbers),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(
                      labelText: 'Category', prefixIcon: Icon(Icons.category)),
                  items: ['Vehicle', 'Personal', 'Asset']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _category = v!),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: const InputDecoration(
                      labelText: 'Status', prefixIcon: Icon(Icons.flag)),
                  items: ['Available', 'Maintenance']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setState(() => _status = v!),
                ),
              ),
              ElevatedButton(
                onPressed: _saving ? null : _save,
                child: Text(
                  _saving ? 'Saving...' : 'Save Tracker',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
