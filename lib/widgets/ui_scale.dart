import 'package:flutter/material.dart';

/// The smallest and largest UI size (Settings > UI size).
const uiScaleMin = 0.5;
const uiScaleMax = 3.0;

/// The whole app at [scale] (Settings > UI size): laid out as if the window
/// were 1 / [scale] as big, then drawn [scale] times larger, so everything
/// (text, icons, toolbars, dialogs, menus) grows or shrinks together and
/// stays sharp, as a browser's zoom. Taps land where they're drawn.
class UiScale extends StatelessWidget {
  final double scale;
  final Widget child;
  const UiScale({super.key, required this.scale, required this.child});

  @override
  Widget build(BuildContext context) {
    final k = scale.clamp(uiScaleMin, uiScaleMax);
    if ((k - 1).abs() < 0.001) return child;
    final mq = MediaQuery.of(context);
    final size = mq.size / k;
    return MediaQuery(
      data: mq.copyWith(
        size: size,
        devicePixelRatio: mq.devicePixelRatio * k,
        padding: mq.padding / k,
        viewPadding: mq.viewPadding / k,
        viewInsets: mq.viewInsets / k,
        systemGestureInsets: mq.systemGestureInsets / k,
      ),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: Transform.scale(
            scale: k,
            alignment: Alignment.topLeft,
            child: child,
          ),
        ),
      ),
    );
  }
}
