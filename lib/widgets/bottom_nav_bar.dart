import 'package:flutter/material.dart';
import '../theme.dart';

class BottomNavBar extends StatelessWidget {
  final int currentIndex;
  final Function(int index) onTap;
  final bool isAdmin;
  final bool showCreateScheduleTab;

  const BottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.isAdmin = false,
    this.showCreateScheduleTab = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ShuttleTheme.surfaceContainerLowest,
        border: Border(
          top: BorderSide(color: ShuttleTheme.neonPink.withValues(alpha: 0.2), width: 1.2),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(
              index: 0,
              icon: Icons.calendar_today_outlined,
              activeIcon: Icons.calendar_today,
              label: 'Schedule',
            ),
            if (isAdmin) ...[
              if (showCreateScheduleTab)
                _buildNavItem(
                  index: 1,
                  icon: Icons.add_box_outlined,
                  activeIcon: Icons.add_box,
                  label: 'Create Schedule',
                )
              else
                _buildNavItem(
                  index: 1,
                  icon: Icons.content_paste_outlined,
                  activeIcon: Icons.content_paste,
                  label: 'Paste Schedule',
                ),
              _buildNavItem(
                index: 2,
                icon: Icons.stadium_outlined,
                activeIcon: Icons.stadium,
                label: 'Courts',
              ),
              _buildNavItem(
                index: 3,
                icon: Icons.admin_panel_settings_outlined,
                activeIcon: Icons.admin_panel_settings,
                label: 'Manage Club',
              ),
              _buildNavItem(
                index: 4,
                icon: Icons.receipt_long_outlined,
                activeIcon: Icons.receipt_long,
                label: 'Payments',
              ),
            ] else ...[
              _buildNavItem(
                index: 1,
                icon: Icons.receipt_long_outlined,
                activeIcon: Icons.receipt_long,
                label: 'Payments',
              ),
              _buildNavItem(
                index: 2,
                icon: Icons.help_outline_outlined,
                activeIcon: Icons.help_outline,
                label: 'Info',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final bool isActive = currentIndex == index;

    return InkWell(
      onTap: () => onTap(index),
      borderRadius: BorderRadius.circular(ShuttleTheme.radiusFull),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: isActive ? 20.0 : 12.0,
          vertical: 6.0,
        ),
        decoration: BoxDecoration(
          color: isActive 
              ? ShuttleTheme.neonPink 
              : Colors.transparent,
          borderRadius: BorderRadius.circular(ShuttleTheme.radiusFull),
          boxShadow: isActive ? [
            BoxShadow(
              color: ShuttleTheme.neonPink.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            )
          ] : [],
        ),
        child: Icon(
          isActive ? activeIcon : icon,
          color: isActive 
              ? Colors.white 
              : ShuttleTheme.secondary,
          size: 24,
        ),
      ),
    );
  }
}
