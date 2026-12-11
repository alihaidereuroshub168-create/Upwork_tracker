import 'package:material_ui/material_ui.dart';

import '../models/tracker.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

export 'ui_kit.dart' show StatusChip;

/// Legacy helper kept for screens that tint text by status.
Color statusColor(String status) {
  switch (status) {
    case 'Available':
    case 'Approved':
      return AppColors.greenFg;
    case 'In Use':
      return AppColors.blueFg;
    case 'Maintenance':
    case 'Requested':
    case 'Pending Confirmation':
      return AppColors.amberFg;
    case 'Rejected':
      return AppColors.redFg;
    default:
      return AppColors.muted;
  }
}

/// Tracker summary card matching the design's `trackerCard`: icon badge,
/// code + model, category and (for admins) the holder, plus a status pill.
class TrackerCard extends StatelessWidget {
  final Tracker tracker;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Optional line under the status, e.g. "Ready to assign".
  final String? hint;

  const TrackerCard({
    super.key,
    required this.tracker,
    this.trailing,
    this.onTap,
    this.hint,
  });

  String get _subtitle {
    final parts = <String>[
      if (tracker.model.isNotEmpty) tracker.model,
      if (tracker.category.isNotEmpty) tracker.category,
    ];
    if (parts.isNotEmpty) return parts.join(' • ');
    // Employee-safe rows only carry the tracker code (which is the title),
    // so avoid repeating it as the subtitle.
    if (tracker.name.isNotEmpty && tracker.name != tracker.trackerId) {
      return tracker.name;
    }
    return 'Tracker';
  }

  @override
  Widget build(BuildContext context) {
    final hintText = hint ??
        switch (tracker.status) {
          TrackerStatus.available => 'Ready to assign',
          TrackerStatus.inUse => 'Currently assigned',
          TrackerStatus.requested => 'Request pending approval',
          TrackerStatus.pendingConfirmation => 'Awaiting usage confirmation',
          TrackerStatus.disabled => 'Out of service',
        };
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconBadge(icon: Icons.gps_fixed, iconSize: 23),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tracker.trackerId,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(_subtitle, style: AppText.small),
                    if (tracker.deviceRef?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Device: ${tracker.deviceRef}',
                          style: AppText.small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ?? StatusChip(status: tracker.status.label),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: Text(
                  hintText,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right,
                    size: 18, color: AppColors.muted),
            ],
          ),
        ],
      ),
    );
  }
}
