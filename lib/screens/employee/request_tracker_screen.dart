import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui_kit.dart';

// Wired to Supabase: submits a real tracker request. The route argument
// is the asset_trackers.id uuid of the tracker (passed from Available
// Trackers). Dates default to today / today + 3 days.
class RequestTrackerScreen extends ConsumerStatefulWidget {
  const RequestTrackerScreen({super.key});
  @override
  ConsumerState<RequestTrackerScreen> createState() =>
      _RequestTrackerScreenState();
}

class _RequestTrackerScreenState extends ConsumerState<RequestTrackerScreen> {
  final _formKey = GlobalKey<FormState>();
  final _purpose = TextEditingController();
  late final TextEditingController _from;
  late final TextEditingController _to;

  /// asset_trackers.id uuid of the selected tracker.
  String _trackerId = '';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    _from = TextEditingController(text: formatDay(today));
    _to = TextEditingController(
        text: formatDay(today.add(const Duration(days: 3))));
  }

  @override
  void dispose() {
    _purpose.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _pickDate(TextEditingController c) async {
    final initial = parseDay(c.text) ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2026, 1, 1),
      lastDate: DateTime(2027, 12, 31),
    );
    if (d != null) setState(() => c.text = formatDay(d));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final me = ref.read(currentAppUserProvider).value;
    final available = ref.read(availableTrackersProvider).value;
    if (me == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in again.')),
      );
      return;
    }
    if (available == null || available.isEmpty) return;
    final tracker = available.firstWhere(
      (t) => t.id == _trackerId,
      orElse: () => available.first,
    );
    final from = parseDay(_from.text);
    final to = parseDay(_to.text);
    if (from == null || to == null || to.isBefore(from)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please pick a valid date range.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref.read(supabaseServiceProvider).requestTracker(
            tracker: tracker,
            purpose: _purpose.text.trim(),
            fromDate: from,
            toDate: to,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('Request for ${tracker.trackerId} submitted for approval')));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_readableError(e))),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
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
    final arg = ModalRoute.of(context)?.settings.arguments as String?;
    if (arg != null && _trackerId != arg) _trackerId = arg;
    final availableAsync = ref.watch(availableTrackersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Request Tracker')),
      bottomNavigationBar: const EmployeeBottomNav(currentIndex: 2),
      body: availableAsync.when(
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
        data: (available) {
          if (available.isEmpty) {
            return const EmptyState(
              icon: Icons.gps_off,
              title: 'No trackers available',
              body: 'All trackers are in use right now. Try again shortly.',
            );
          }
          if (!available.any((t) => t.id == _trackerId)) {
            _trackerId = available.first.id;
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 18),
                    child: Text(
                      'Your request goes to the admin for approval. You will be notified once it is approved.',
                      style: AppText.small,
                    ),
                  ),
                  AppField(
                    label: 'Select tracker',
                    child: DropdownButtonFormField<String>(
                      initialValue: _trackerId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.gps_fixed),
                      ),
                      items: available
                          .map((t) => DropdownMenuItem(
                              value: t.id, child: Text(t.trackerId)))
                          .toList(),
                      onChanged: (v) => setState(() => _trackerId = v!),
                      validator: (v) =>
                          (v == null || v.isEmpty) ? 'Select a tracker' : null,
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: AppField(
                          label: 'From date',
                          child: TextFormField(
                            controller: _from,
                            readOnly: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.calendar_today_outlined),
                            ),
                            onTap: () => _pickDate(_from),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppField(
                          label: 'To date',
                          child: TextFormField(
                            controller: _to,
                            readOnly: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.calendar_today_outlined),
                            ),
                            onTap: () => _pickDate(_to),
                          ),
                        ),
                      ),
                    ],
                  ),
                  AppField(
                    label: 'Purpose of use',
                    child: TextFormField(
                      controller: _purpose,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Delivery route verification',
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Purpose is required'
                          : null,
                    ),
                  ),
                  PillButton(
                    label: _submitting ? 'Submitting…' : 'Submit request',
                    icon: Icons.send,
                    busy: _submitting,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 12),
                  PillButton(
                    label: 'Browse available trackers',
                    variant: PillButtonVariant.outline,
                    onPressed: () => Navigator.pushNamed(
                        context, AppRoutes.availableTrackers),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
