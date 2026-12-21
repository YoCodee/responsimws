import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/pricing_calculator.dart';

String clock(int hour) => '${hour.toString().padLeft(2, '0')}.00';

enum _Tone {
  open('Tersedia', AppTheme.available, Icons.schedule_rounded),
  happy('Happy Hour', AppTheme.success, Icons.bolt_rounded),
  selected('Dipilih', AppTheme.primary, Icons.check_circle_rounded),
  locked('Terkunci', AppTheme.danger, Icons.lock_outline_rounded);

  const _Tone(this.label, this.color, this.icon);
  final String label;
  final Color color;
  final IconData icon;
}

class TimeSlotGrid extends StatelessWidget {
  const TimeSlotGrid({
    super.key,
    required this.locked,
    required this.peak,
    required this.selected,
    required this.onSelect,
  });

  final Set<int> locked;
  final bool peak;
  final Slot? selected;
  final ValueChanged<int> onSelect;

  _Tone tone(int hour) {
    if (locked.contains(hour)) return _Tone.locked;
    if (selected?.overlaps(Slot(hour, hour + 1)) ?? false) {
      return _Tone.selected;
    }
    return !peak && hour <= 15 ? _Tone.happy : _Tone.open;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (final item in _Tone.values)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: item == _Tone.open
                        ? AppTheme.border
                        : item.color.withValues(alpha: .35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(item.icon, color: item.color, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      item.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, bounds) {
            final columns = ((bounds.maxWidth + 8) / (68 + 40 * scale))
                .floor()
                .clamp(1, 5);
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int h = 7; h < 22; h++)
                  SizedBox(
                    width: (bounds.maxWidth - 8 * (columns - 1)) / columns,
                    child: _tile(context, h, tone(h)),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, int hour, _Tone state) {
    final active = state == _Tone.selected;
    final unavailable = state == _Tone.locked;
    final happy = state == _Tone.happy;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 180);

    final bgColor = switch (state) {
      _Tone.selected => AppTheme.primary,
      _Tone.happy => AppTheme.happySurface,
      _Tone.locked => AppTheme.lockedSurface,
      _Tone.open => AppTheme.surface,
    };
    final borderColor = switch (state) {
      _Tone.selected => AppTheme.primary,
      _Tone.happy => AppTheme.success.withValues(alpha: .65),
      _Tone.locked => AppTheme.danger.withValues(alpha: .35),
      _Tone.open => AppTheme.border,
    };
    final fgColor = switch (state) {
      _Tone.selected => AppTheme.white,
      _Tone.happy => AppTheme.success,
      _Tone.locked => AppTheme.dangerText.withValues(alpha: .72),
      _Tone.open => AppTheme.available,
    };

    void select() {
      HapticFeedback.selectionClick();
      onSelect(hour);
    }

    return Semantics(
      label: '${clock(hour)} WIB, ${state.label}',
      button: true,
      enabled: !unavailable,
      selected: active,
      onTap: unavailable ? null : select,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: !reduced && active ? 1.02 : 1.0,
        duration: duration,
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: active || happy ? 1.5 : 1.0,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: .28),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: unavailable ? null : select,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(state.icon, size: 16, color: fgColor),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          clock(hour),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: fgColor,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                decoration: unavailable
                                    ? TextDecoration.lineThrough
                                    : null,
                                decorationColor: fgColor,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
