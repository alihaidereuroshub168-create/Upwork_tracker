// Shared UI building blocks that mirror the approved design preview:
// white 20px cards with hairline borders, pill buttons, icon badges and
// 46px avatars. Screens compose these instead of raw Material widgets so
// every screen keeps the same visual language.
import 'package:material_ui/material_ui.dart';

import '../app_routes.dart';
import '../theme/app_theme.dart';

/// White surface with a hairline border, matching `.card` in the preview.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final EdgeInsetsGeometry? margin;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = AppColors.surface,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    final card = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        border: Border.all(color: AppColors.line, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    return card;
  }
}

/// Rounded soft-teal icon container (`.ico-badge`).
class IconBadge extends StatelessWidget {
  final IconData icon;
  final double size;
  final double radius;
  final Color background;
  final Color color;
  final double iconSize;

  const IconBadge({
    super.key,
    required this.icon,
    this.size = 46,
    this.radius = 14,
    this.background = AppColors.tealSoft,
    this.color = AppColors.teal,
    this.iconSize = 22,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}

/// Circular initials avatar (`.avatar`).
class AppAvatar extends StatelessWidget {
  final String name;
  final double size;
  final Color background;
  final Color color;
  final double fontSize;

  const AppAvatar({
    super.key,
    required this.name,
    this.size = 46,
    this.background = AppColors.tealSoft,
    this.color = AppColors.teal,
    this.fontSize = 15,
  });

  static String initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2);
    final text = parts.map((part) => part[0].toUpperCase()).join();
    return text.isEmpty ? '?' : text;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Text(
        initialsOf(name),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: fontSize,
        ),
      ),
    );
  }
}

enum PillButtonVariant { primary, tonal, outline, danger }

/// Pill button (`.btn`, `.btn.tonal`, `.btn.outline`, `.btn.danger`).
class PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final PillButtonVariant variant;
  final bool small;
  final bool fullWidth;
  final bool busy;

  const PillButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = PillButtonVariant.primary,
    this.small = false,
    this.fullWidth = true,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final BorderSide side;
    switch (variant) {
      case PillButtonVariant.primary:
        bg = AppColors.teal;
        fg = Colors.white;
        side = BorderSide.none;
      case PillButtonVariant.tonal:
        bg = AppColors.tealSoft;
        fg = AppColors.teal;
        side = BorderSide.none;
      case PillButtonVariant.outline:
        bg = Colors.transparent;
        fg = AppColors.ink;
        side = const BorderSide(color: AppColors.line, width: 1.5);
      case PillButtonVariant.danger:
        bg = AppColors.red;
        fg = Colors.white;
        side = BorderSide.none;
    }

    final height = small ? 40.0 : 52.0;
    final child = busy
        ? const SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: small ? 17 : 19, color: fg),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w600,
                  fontSize: small ? 13.5 : 15.5,
                ),
              ),
            ],
          );

    return SizedBox(
      width: fullWidth ? double.infinity : null,
      height: height,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: side),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onPressed,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: small ? 18 : 20),
            child: Center(widthFactor: fullWidth ? 1 : null, child: child),
          ),
        ),
      ),
    );
  }
}

/// Colored status pill (`.chip`), keyed by the human status label.
class StatusChip extends StatelessWidget {
  final String status;
  final IconData? icon;

  const StatusChip({super.key, required this.status, this.icon});

  static (Color bg, Color fg) colorsFor(String status) {
    switch (status.toLowerCase()) {
      case 'available':
      case 'active':
      case 'completed':
      case 'live':
      case 'approved':
        return (AppColors.greenBg, AppColors.greenFg);
      case 'in use':
        return (AppColors.blueBg, AppColors.blueFg);
      case 'rejected':
        return (AppColors.redBg, AppColors.redFg);
      case 'disabled':
      case 'inactive':
        return (AppColors.tealSoft, AppColors.muted);
      default:
        return (AppColors.amberBg, AppColors.amberFg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = colorsFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            status,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Row with a leading badge/avatar, stacked text lines and a trailing widget.
class RowCard extends StatelessWidget {
  final Widget leading;
  final String title;
  final List<String> lines;
  final Widget? trailing;
  final VoidCallback? onTap;
  final CrossAxisAlignment alignment;

  const RowCard({
    super.key,
    required this.leading,
    required this.title,
    this.lines = const [],
    this.trailing,
    this.onTap,
    this.alignment = CrossAxisAlignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(
        crossAxisAlignment: alignment,
        children: [
          leading,
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cardTitle,
                ),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      line,
                      style: AppText.small,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Label + bordered control used on the login and form screens.
class AppField extends StatelessWidget {
  final String label;
  final Widget child;
  final EdgeInsetsGeometry margin;

  const AppField({
    super.key,
    required this.label,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 16),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 7),
            child: Text(label, style: AppText.label),
          ),
          child,
        ],
      ),
    );
  }
}

/// Rounded search bar (`.searchbar`).
class AppSearchBar extends StatelessWidget {
  final String hint;
  final ValueChanged<String>? onChanged;
  final TextEditingController? controller;

  const AppSearchBar({
    super.key,
    this.hint = 'Search',
    this.onChanged,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.line),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          const Icon(Icons.search, size: 20, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(fontSize: 14.5, color: AppColors.ink),
              decoration: InputDecoration(
                hintText: hint,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                hintStyle: const TextStyle(
                  fontSize: 14.5,
                  color: AppColors.muted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontally scrollable filter pills (`.filter-chips`).
class FilterChipsRow extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  const FilterChipsRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final option = options[index];
          final active = option == selected;
          return ChoiceChip(
            label: Text(option),
            selected: active,
            onSelected: (_) => onSelected(option),
            labelStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : AppColors.muted,
            ),
            selectedColor: AppColors.teal,
            backgroundColor: AppColors.surface,
            side: BorderSide(
              color: active ? AppColors.teal : AppColors.line,
              width: 1.5,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
          );
        },
      ),
    );
  }
}

/// Empty state block (`.empty`).
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconBadge(
            icon: icon,
            size: 56,
            radius: 18,
            iconSize: 26,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppText.cardTitle.copyWith(fontSize: 15.5),
          ),
          const SizedBox(height: 4),
          Text(body, textAlign: TextAlign.center, style: AppText.small),
          if (action != null) ...[
            const SizedBox(height: 16),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Label/value row with a hairline divider (`.kv`).
class KVRow extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;
  final bool divider;

  const KVRow({
    super.key,
    required this.label,
    required this.value,
    this.trailing,
    this.divider = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: divider
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.line)),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.small),
          const SizedBox(width: 14),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: trailing ??
                  Text(
                    value,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Teal gradient header used by role selection, login and dashboards.
class GradientHeader extends StatelessWidget {
  final Widget child;
  final double bottomRadius;

  const GradientHeader({
    super.key,
    required this.child,
    this.bottomRadius = 28,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(bottomRadius),
          bottomRight: Radius.circular(bottomRadius),
        ),
      ),
      child: child,
    );
  }
}

/// Bottom navigation shared by the employee screens.
/// The old "Request" tab is gone: trackers start directly from Trackers.
class EmployeeBottomNav extends StatelessWidget {
  /// 0 Home, 1 Trackers, 2 History, 3 Profile.
  final int currentIndex;

  const EmployeeBottomNav({super.key, required this.currentIndex});

  static const _routes = [
    AppRoutes.employeeDashboard,
    AppRoutes.availableTrackers,
    AppRoutes.myUsageHistory,
    AppRoutes.myProfile,
  ];

  static const _items = [
    BottomNavigationBarItem(icon: Icon(Icons.grid_view_rounded), label: 'Home'),
    BottomNavigationBarItem(icon: Icon(Icons.gps_fixed), label: 'Trackers'),
    BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
    BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: currentIndex,
      items: _items,
      onTap: (index) {
        if (index == currentIndex) return;
        if (index == 0) {
          // Never pop to "the first route": after an invite/password setup
          // the first route can be Role Selection, which made Home jump
          // there instead of the dashboard. Open the dashboard explicitly
          // and clear the tab stack underneath it.
          Navigator.pushNamedAndRemoveUntil(
            context,
            AppRoutes.employeeDashboard,
            (route) => false,
          );
          return;
        }
        Navigator.pushNamed(context, _routes[index]);
      },
    );
  }
}

/// Soft summary tile used on dashboards and reports (`.stat-card`).
class SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  const SummaryTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, size: 42, radius: 13),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              height: 1,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// App bar with the admin drawer button and notification bell + unread dot.
AppBar adminAppBar(
  BuildContext context, {
  required String title,
  bool bell = true,
  int unread = 0,
  List<Widget> actions = const [],
}) {
  return AppBar(
    title: Text(title),
    actions: [
      if (bell)
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: 'Notifications',
                icon: const Icon(Icons.notifications_none),
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.notifications),
              ),
              if (unread > 0)
                Positioned(
                  right: 8,
                  top: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    constraints: const BoxConstraints(minWidth: 16),
                    decoration: BoxDecoration(
                      color: AppColors.red,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$unread',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ...actions,
    ],
  );
}
