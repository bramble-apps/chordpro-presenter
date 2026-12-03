// The round ✕ and ✓ that close the app's dialogs and editors (song editor,
// song structure, settings…): the same look everywhere, in every style and
// colour theme. ✕ in the surface's neutral tint, ✓ filled with the theme's
// accent; no room round them for touch, so the circle is the edge (the
// padding to it is what's seen).
import 'package:flutter/material.dart';

import '../bramble_icons.dart';
import '../themes.dart';
import 'glass.dart';

/// Glass Effect: Apple's round sheet buttons (iOS / macOS 26: Close is a circle of plain
/// glass with ✕, Done a circle of prominent glass, tinted with the accent, with a white ✓).
/// A hover or press fills the circle just inside its rim; the press grows it as Echoes'.
Widget _glassRound(
  BuildContext context, {
  required String tooltip,
  required VoidCallback? onPressed,
  required IconData icon,
  required bool prominent,
}) {
  final scheme = Theme.of(context).colorScheme;
  final light = Theme.of(context).brightness == Brightness.light;
  final ink = prominent ? scheme.onPrimary : scheme.onSurface;
  final wash = prominent || !light
      ? Colors.white.withValues(alpha: 0.14)
      : Colors.black.withValues(alpha: 0.06);
  return GlassSurface(
    color: prominent ? scheme.primary : null,
    tint: prominent ? (onPressed == null ? 0.45 : 0.92) : 0.72,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(CircleBorder()),
        fixedSize: const WidgetStatePropertyAll(Size.square(44)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        animationDuration: Duration.zero,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? Colors.transparent
              : s.contains(WidgetState.pressed)
              ? Color.alphaBlend(wash, wash)
              : s.contains(WidgetState.hovered)
              ? wash
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? ink.withValues(alpha: 0.4)
              : ink,
        ),
      ),
      icon: Icon(icon, size: 22),
    ),
  );
}

ButtonStyle _round({Color? fill, Color? ink}) => IconButton.styleFrom(
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  backgroundColor: fill,
  foregroundColor: ink,
);

/// ✕: closes without keeping changes.
class DialogCancelButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String tooltip;
  const DialogCancelButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Cancel',
  });

  @override
  Widget build(BuildContext context) {
    if (StyleExtras.of(context).glass) {
      return _glassRound(
        context,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: BrambleIcons.x,
        prominent: false,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      tooltip: tooltip,
      style: _round(
        fill: scheme.surfaceContainerHighest,
        ink: scheme.onSurface,
      ),
      onPressed: onPressed,
      icon: const Icon(BrambleIcons.x),
    );
  }
}

/// ✓: keeps the changes (Save, Done).
class DialogDoneButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String tooltip;
  const DialogDoneButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Done',
  });

  @override
  Widget build(BuildContext context) => StyleExtras.of(context).glass
      ? _glassRound(
          context,
          tooltip: tooltip,
          onPressed: onPressed,
          icon: BrambleIcons.check,
          prominent: true,
        )
      : IconButton.filled(
          tooltip: tooltip,
          // (the theme's accent: primary, on primary)
          style: _round(),
          onPressed: onPressed,
          icon: const Icon(BrambleIcons.check),
        );
}
