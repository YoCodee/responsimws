import 'package:flutter/material.dart';

class PrimaryCTAButton extends StatelessWidget {
  const PrimaryCTAButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return FilledButton(
      onPressed: isLoading ? null : onPressed,
      style:
          FilledButton.styleFrom(
            minimumSize: const Size(52, 52),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            textStyle: theme.textTheme.labelLarge,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            disabledBackgroundColor: isLoading
                ? colors.primary
                : colors.outlineVariant,
            disabledForegroundColor: isLoading
                ? colors.onPrimary
                : colors.onSurfaceVariant,
            animationDuration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 160),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: colors.onPrimary, width: 2)
                  : BorderSide.none,
            ),
          ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Visibility(
            visible: !isLoading,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Text(label, textAlign: TextAlign.center),
          ),
          if (isLoading)
            Semantics(
              liveRegion: true,
              label: '$label sedang diproses',
              child: reduceMotion
                  ? const Icon(Icons.hourglass_top_rounded, size: 20)
                  : SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: colors.onPrimary,
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}
