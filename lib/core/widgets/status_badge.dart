import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum StatusTone {
  success(AppTheme.success, Icons.check_circle_outline_rounded),
  warning(AppTheme.warning, Icons.schedule_rounded),
  danger(AppTheme.danger, Icons.block_rounded);

  const StatusTone(this.color, this.icon);
  final Color color;
  final IconData icon;
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = tone.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(alpha: .10),
          theme.colorScheme.surface,
        ),
        border: Border.all(color: color.withValues(alpha: .32)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(tone.icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: Color.lerp(color, AppTheme.textPrimary, .22),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
