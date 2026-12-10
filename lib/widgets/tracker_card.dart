import 'package:material_ui/material_ui.dart';
import '../models/tracker.dart';

Color statusColor(String status) {
  switch (status) {
    case 'Available': return Colors.green;
    case 'In Use': return Colors.blue;
    case 'Maintenance': return Colors.orange;
    case 'Approved': return Colors.green;
    case 'Rejected': return Colors.red;
    default: return Colors.grey;
  }
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip({super.key, required this.status});
  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Chip(
      label: Text(status, style: TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w600)),
      backgroundColor: c.withValues(alpha: 0.12),
      side: BorderSide.none,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    );
  }
}

class TrackerCard extends StatelessWidget {
  final Tracker tracker;
  final Widget? trailing;
  final VoidCallback? onTap;
  const TrackerCard({super.key, required this.tracker, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF0F766E).withValues(alpha: 0.12),
          child: const Icon(Icons.gps_fixed, color: Color(0xFF0F766E)),
        ),
        title: Text(tracker.trackerId, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('${tracker.model} • ${tracker.category}\nSerial: ${tracker.serial}'),
        isThreeLine: true,
        trailing: trailing ?? StatusChip(status: tracker.status.label),
      ),
    );
  }
}
