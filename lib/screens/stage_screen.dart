// The stage view on this device's own screen, full screen: the band's
// chords on the tablet or phone in front of you while the projector (HDMI,
// cast or a window) keeps showing the lyrics. It still drives the show:
// tap a part (classic layout) or the right or left side (modern), swipe, or
// use a page-turner pedal to move the lyrics on; it follows along. A slim
// bar above it holds the X (leave) and the projector's blackout.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bramble_icons.dart';
import '../projection.dart';
import '../state.dart';
import '../widgets/projection_view.dart';

class StageScreen extends StatefulWidget {
  final PresenterModel model;
  const StageScreen({super.key, required this.model});

  static Future<void> show(BuildContext context, PresenterModel model) =>
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: true,
          pageBuilder: (_, _, _) => StageScreen(model: model),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );

  @override
  State<StageScreen> createState() => _StageScreenState();
}

class _StageScreenState extends State<StageScreen> {
  PresenterModel get model => widget.model;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.pageDown ||
        k == LogicalKeyboardKey.space) {
      model.next();
    } else if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.pageUp) {
      model.previous();
    } else if (k == LogicalKeyboardKey.keyB && e is KeyDownEvent) {
      model.toggleBlackout();
    } else if (k == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  ProjectionData _data() {
    final p = model.shownProjection.toJson()
      ..['view'] = ProjectionView.stage.name;
    return ProjectionData(
      settings: ProjectionSettings()..updateFrom(p),
      slides: model.slides,
      selection: model.selection,
      transitionSeconds: model.transitionDuration,
      projectorFont: model.projectorFont,
      // (the band keeps its chords through a blackout, as on a stage screen)
      blackout: false,
      stage: model.stageData,
      countdown: model.countdown,
      onSelectPart: model.selectPart,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final s = model.projection;
          final modern = s.stageLayout == StageLayout.modern;
          final dark = s.stageScheme == StageScheme.dark;
          // The bar matches the stage view below it.
          final bar = modern
              ? const Color(0xFF262626)
              : (dark ? Colors.black : Colors.white);
          final fg = modern || dark ? Colors.white : Colors.black;
          return Scaffold(
            backgroundColor: bar,
            body: SafeArea(
              child: Column(
                children: [
                  // Its own strip, so the buttons never cover the view.
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        const Spacer(),
                        _BarButton(
                          icon: model.blackout
                              ? BrambleIcons.eye
                              : BrambleIcons.eyeSlash,
                          tip: model.blackout
                              ? 'Show the lyrics again'
                              : 'Blackout the projector',
                          color: fg,
                          onTap: model.toggleBlackout,
                        ),
                        _BarButton(
                          icon: BrambleIcons.x,
                          tip: 'Leave the stage view',
                          color: fg,
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        // (classic: the chord sheet takes taps on its parts)
                        onTapUp: modern
                            ? (d) => d.localPosition.dx > c.maxWidth / 2
                                  ? model.next()
                                  : model.previous()
                            : null,
                        onHorizontalDragEnd: (d) {
                          final v = d.primaryVelocity ?? 0;
                          if (v < -200) model.next();
                          if (v > 200) model.previous();
                        },
                        child: ProjectorDisplay(data: _data()),
                      ),
                    ),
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

class _BarButton extends StatelessWidget {
  final IconData icon;
  final String tip;
  final Color color;
  final VoidCallback onTap;
  const _BarButton({
    required this.icon,
    required this.tip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tip,
    onPressed: onTap,
    icon: Icon(icon, color: color.withValues(alpha: 0.8), size: 24),
  );
}
