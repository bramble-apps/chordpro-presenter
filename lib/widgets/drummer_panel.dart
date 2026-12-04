import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'glass.dart';
import '../drummer/api.dart';
import '../state.dart' show PresenterModel;
import 'drum_piece_icon.dart';
import 'floating_panel.dart';
import '../eink.dart';
import '../bramble_icons.dart';
import 'dialog_buttons.dart';

/// The app's drummer, or null while there is none (the toolbar button and
/// the panel then stay hidden).
DrummerApi? drummerOf(PresenterModel model) =>
    model.settings.showDrummer || model.drummer.playing ? model.drummer : null;

/// The drummer (Echoes' Session Drummer): style and kit, the song's parts,
/// the Groove pad or its Details sliders, kit pieces, fills and volume. A
/// floating panel of a fixed size (it never grows on tablets), or full
/// screen. Closing it keeps the drummer playing; the power button stops it.
class DrummerPanel extends StatefulWidget {
  final DrummerApi drummer;

  final VoidCallback? onClose;
  final bool fullscreen;
  final VoidCallback? onFullscreen;

  const DrummerPanel({
    super.key,
    required this.drummer,
    this.onClose,
    this.fullscreen = false,
    this.onFullscreen,
  });

  /// Its size as a floating panel.
  /// As wide as the Pads panel.
  static const size = Size(372, 580);

  /// The inside, below the title bar (scaled down to fit small windows).
  static const bodySize = Size(348, 508);

  /// Its height at [width]: on narrow screens the inside scales down with
  /// the width, and the panel shrinks with it (no empty band above and
  /// below).
  static double heightFor(double width) {
    final k = ((width - (size.width - bodySize.width)) / bodySize.width)
        .clamp(0.0, 1.0);
    return size.height - bodySize.height * (1 - k);
  }

  @override
  State<DrummerPanel> createState() => _DrummerPanelState();
}

class _DrummerPanelState extends State<DrummerPanel>
    with TickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this)
    ..addListener(() => setState(() {}));

  /// 1 → 0 after each beat while playing (the Groove pad's pulse).
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  int _lastBeat = -1;

  @override
  void initState() {
    super.initState();
    widget.drummer.addListener(_beat);
  }

  @override
  void didUpdateWidget(DrummerPanel old) {
    super.didUpdateWidget(old);
    if (old.drummer != widget.drummer) {
      old.drummer.removeListener(_beat);
      widget.drummer.addListener(_beat);
    }
  }

  @override
  void dispose() {
    widget.drummer.removeListener(_beat);
    _tabs.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _beat() {
    final d = widget.drummer;
    final at = d.bar * d.beatsPerBar + d.beat;
    if (at == _lastBeat) return;
    _lastBeat = at;
    if (!d.playing || !mounted) return;
    if (isEink(context) ||
        MediaQuery.maybeDisableAnimationsOf(context) == true) {
      return;
    }
    _pulse.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final drummer = widget.drummer;
    final fullscreen = widget.fullscreen;
    return ListenableBuilder(
      listenable: drummer,
      builder: (context, _) => PanelSurface(
        fullscreen: fullscreen,
        child: Column(
          children: [
            // Title bar: drag it to move the drummer.
            Padding(
              // (12 to the buttons' circles at the top and side, as the
              // grip and the inside below)
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: FloatingDragArea(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Row(
                          spacing: 6,
                          children: [
                            Icon(
                              BrambleIcons.dotsSixVertical,
                              color: scheme.outline,
                            ),
                            Text('Drummer', style: theme.textTheme.titleMedium),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.standard,
                    style: _exact,
                    tooltip: drummer.playing
                        ? 'Stop the drummer'
                        : 'Start the drummer',
                    isSelected: drummer.playing,
                    color: drummer.playing && !isEink(context)
                        ? scheme.primary
                        : null,
                    icon: const Icon(BrambleIcons.power),
                    onPressed: drummer.toggle,
                  ),
                  if (widget.onFullscreen != null)
                    IconButton(
                      visualDensity: VisualDensity.standard,
                      style: _exact,
                      tooltip: fullscreen ? 'Exit full screen' : 'Full screen',
                      icon: Icon(
                        fullscreen
                            ? BrambleIcons.cornersIn
                            : BrambleIcons.cornersOut,
                      ),
                      onPressed: widget.onFullscreen,
                    ),
                  if (widget.onClose != null)
                    IconButton(
                      visualDensity: VisualDensity.standard,
                      style: _exact,
                      tooltip: 'Close drummer (keeps playing)',
                      icon: const Icon(BrambleIcons.x),
                      onPressed: widget.onClose,
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                // Full screen: grows with the window, big enough to hit
                // from behind the kit.
                child: LayoutBuilder(
                  builder: (context, box) => Center(
                    child: SizedBox(
                      width: fullscreen
                          ? math.min(box.maxWidth, 900)
                          : box.maxWidth,
                      height: box.maxHeight,
                      child: FittedBox(
                        fit: fullscreen ? BoxFit.contain : BoxFit.scaleDown,
                        child: SizedBox.fromSize(
                          size: DrummerPanel.bodySize,
                          child: _body(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final d = widget.drummer;
    final s = d.settings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final eink = isEink(context);
    DrumStyle? style;
    for (final x in d.styles) {
      if (x.id == s.styleId) style = x;
    }
    DrumKit? kit;
    for (final x in d.kits) {
      if (x.id == s.kitId) kit = x;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: _Picker(
                label: 'Style',
                value: style?.name ?? '',
                entries: [
                  for (final x in d.styles)
                    _Entry(x.id, x.name, x.group, x.id == s.styleId),
                ],
                onSelected: d.setStyle,
              ),
            ),
            Expanded(
              child: _Picker(
                label: 'Kit',
                value: kit?.name ?? '',
                entries: [
                  for (final x in d.kits)
                    _Entry(
                      x.id,
                      x.name,
                      x.group,
                      x.id == s.kitId,
                      note: x.id == style?.kitId ? 'Style’s kit' : null,
                    ),
                ],
                onSelected: d.setKit,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.standard,
              style: _exact,
              tooltip: 'Drummer settings',
              icon: const Icon(BrambleIcons.slidersHorizontal),
              onPressed: () => _showDrumSettings(context, d),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 18,
          child: Text(
            drumStatus(d),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: eink ? scheme.onSurface : scheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(height: 34, child: _PartStrip(drummer: d)),
        const SizedBox(height: 6),
        SizedBox(
          height: 40,
          child: TabBar(
            controller: _tabs,
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorColor: eink ? scheme.onSurface : scheme.primary,
            labelColor: eink ? scheme.onSurface : scheme.primary,
            unselectedLabelColor: scheme.onSurfaceVariant,
            dividerColor: scheme.outlineVariant,
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            tabs: const [
              Tab(text: 'Groove', height: 40),
              Tab(text: 'Details', height: 40),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 164,
          child: _tabs.index == 0
              ? _GroovePad(drummer: d, pulse: _pulse)
              : _Details(drummer: d),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: Row(
            spacing: 6,
            children: [
              for (final p in DrumPiece.values)
                Expanded(
                  child: _PieceButton(drummer: d, piece: p),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: Row(
            spacing: 6,
            children: [
              Expanded(
                flex: 8,
                child: _TextChip(
                  label: 'Fill now',
                  tooltip: 'Plays a fill into the next bar',
                  onTap: d.playing ? d.fillNow : null,
                ),
              ),
              Expanded(
                flex: 11,
                child: _TextChip(
                  label: 'Crash on entry',
                  tooltip: 'A crash on the first beat of each new part',
                  selected: s.crashOnEntry,
                  onTap: () =>
                      d.update((s) => s.crashOnEntry = !s.crashOnEntry),
                ),
              ),
              Expanded(
                flex: 8,
                child: _TextChip(
                  label: 'Count-in',
                  tooltip: 'Clicks one bar in before it starts',
                  selected: s.countIn,
                  onTap: () => d.update((s) => s.countIn = !s.countIn),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Time: saved with the song like the rest.
        SizedBox(
          height: 32,
          child: Row(
            spacing: 6,
            children: [
              for (final (feel, label, tip) in const [
                (
                  DrumTimeFeel.half,
                  'Half time',
                  'The backbeat on 3: twice as spacious',
                ),
                (DrumTimeFeel.normal, 'Normal', 'The style’s own time'),
                (DrumTimeFeel.double, 'Double time', 'Twice as driving'),
              ])
                Expanded(
                  flex: feel == DrumTimeFeel.normal ? 8 : 10,
                  child: _TextChip(
                    label: label,
                    tooltip: tip,
                    selected: s.timeFeel == feel,
                    onTap: () => d.update((s) => s.timeFeel = feel),
                  ),
                ),
            ],
          ),
        ),
        const Spacer(),
        Row(
          children: [
            Icon(BrambleIcons.speakerLow, color: scheme.onSurfaceVariant),
            Expanded(
              child: Slider(
                value: d.volume.clamp(0, 1),
                semanticFormatterCallback: (v) =>
                    'Volume ${(v * 100).round()}%',
                onChanged: (v) => d.volume = v,
              ),
            ),
            Icon(BrambleIcons.speakerHigh, color: scheme.onSurfaceVariant),
            const SizedBox(width: 4),
            // The tempo: the metronome's too (one shared value), back to the
            // song's own with the arrow when changed.
            IconButton(
              tooltip: 'Slower',
              visualDensity: VisualDensity.compact,
              icon: const Icon(BrambleIcons.minus, size: 18),
              onPressed: () => d.setBpm(d.bpm.round() - 1),
            ),
            Text(
              '${d.bpm.round()} BPM',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            IconButton(
              tooltip: 'Faster',
              visualDensity: VisualDensity.compact,
              icon: const Icon(BrambleIcons.plus, size: 18),
              onPressed: () => d.setBpm(d.bpm.round() + 1),
            ),
            if (d.songBpm != null && d.bpm.round() != d.songBpm)
              IconButton(
                tooltip: 'Back to the song’s tempo (${d.songBpm} BPM)',
                visualDensity: VisualDensity.compact,
                icon: const Icon(BrambleIcons.arrowCounterClockwise, size: 18),
                onPressed: d.resetTempo,
              ),
          ],
        ),
      ],
    );
  }
}

/// Buttons whose circle is their whole size (no touch margin round it), so
/// the gaps to the panel's edges are what's seen.
const _exact = ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap);

/// What a section is called in a sentence ("the verse groove").
String drumSectionName(DrumSection s) => switch (s) {
  DrumSection.intro => 'intro',
  DrumSection.verse => 'verse',
  DrumSection.preChorus => 'pre-chorus',
  DrumSection.chorus => 'chorus',
  DrumSection.bridge => 'bridge',
  DrumSection.instrumental => 'instrumental',
  DrumSection.breakdown => 'breakdown',
  DrumSection.outro => 'outro',
};

String _capital(String s) => s[0].toUpperCase() + s.substring(1);

/// The status line: what the drummer is doing and what comes next.
String drumStatus(DrummerApi d) {
  String bars(int n) => n == 1 ? '1 bar' : '$n bars';
  DrumSection? sectionOf(int? i) =>
      i != null && i >= 0 && i < d.parts.length ? d.parts[i].section : null;
  switch (d.state) {
    case DrummerState.stopped:
      return d.parts.isEmpty
          ? 'Ready: press the power button to start'
          : 'Ready: tap a part to start';
    case DrummerState.windingDown:
      return 'Winding down, stops in ${bars(math.max(1, d.barsLeft))}';
    case DrummerState.playing:
      if (sectionOf(d.queuedPart) case final next?) {
        final when = d.barsLeft <= 1
            ? 'on the next bar'
            : 'in ${bars(d.barsLeft)}';
        return 'Fill, then ${drumSectionName(next)} $when';
      }
      if (sectionOf(d.playingPart) case final now?) {
        return 'Playing the ${drumSectionName(now)} groove';
      }
      return 'Playing';
  }
}

class _Entry {
  final String id, name, group;
  final bool chosen;
  final String? note;
  const _Entry(this.id, this.name, this.group, this.chosen, {this.note});
}

/// A small labelled field ("Style", "Kit") that opens a menu of its
/// choices in groups (over the panel, never pushing it).
class _Picker extends StatelessWidget {
  final String label, value;
  final List<_Entry> entries;
  final ValueChanged<String> onSelected;

  const _Picker({
    required this.label,
    required this.value,
    required this.entries,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final groups = <String>[];
    for (final e in entries) {
      if (!groups.contains(e.group)) groups.add(e.group);
    }
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        for (final g in groups) ...[
          if (g != groups.first) const Divider(height: 9),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: Text(
              g,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final e in entries)
            if (e.group == g)
              MenuItemButton(
                leadingIcon: SizedBox(
                  width: 18,
                  child: e.chosen
                      ? const Icon(BrambleIcons.check, size: 18)
                      : null,
                ),
                trailingIcon: e.note == null
                    ? null
                    : Text(
                        e.note!,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                onPressed: () => onSelected(e.id),
                child: Text(e.name),
              ),
        ],
      ],
      builder: (context, menu, _) => Semantics(
        button: true,
        label: '$label: $value',
        excludeSemantics: true,
        child: Tooltip(
          message: 'Choose the ${label.toLowerCase()}',
          child: InkWell(
            borderRadius: BorderRadius.circular(inkR(10)),
            onTap: () => menu.isOpen ? menu.close() : menu.open(),
            child: Container(
              height: 44,
              padding: const EdgeInsets.fromLTRB(10, 3, 6, 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(inkR(10)),
                border: Border.all(
                  color: isEink(context)
                      ? scheme.onSurface
                      : scheme.outlineVariant,
                  width: inkW(1),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.2,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(BrambleIcons.caretDown, size: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The song's parts in a row: the one playing tinted with its progress
/// under it, the chosen one (playing or next) outlined.
class _PartStrip extends StatefulWidget {
  final DrummerApi drummer;
  const _PartStrip({required this.drummer});

  @override
  State<_PartStrip> createState() => _PartStripState();
}

class _PartStripState extends State<_PartStrip> {
  final _keys = <int, GlobalKey>{};
  int? _shown;

  /// Keeps the chosen part in sight as the song moves on.
  void _reveal(int? i) {
    if (i == _shown) return;
    _shown = i;
    if (i == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _keys[i]?.currentContext;
      if (c == null || !c.mounted) return;
      Scrollable.ensureVisible(
        c,
        alignment: 0.5,
        duration: motion(c, const Duration(milliseconds: 250)),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.drummer;
    final scheme = Theme.of(context).colorScheme;
    if (d.parts.isEmpty) {
      return Center(
        child: Text(
          'No parts in this song',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
      );
    }
    final chosen = d.queuedPart ?? d.playingPart;
    _reveal(chosen);
    // How far through the phrase (four bars) the playing part is.
    final perPhrase = 4 * math.max(1, d.beatsPerBar);
    final progress = ((d.bar % 4) * d.beatsPerBar + d.beat + 1) / perPhrase;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 6,
        children: [
          for (var i = 0; i < d.parts.length; i++)
            _PartChip(
              key: _keys.putIfAbsent(i, GlobalKey.new),
              label: d.parts[i].label,
              playing: d.playing && d.playingPart == i,
              chosen: chosen == i,
              progress: progress.clamp(0, 1),
              onTap: () => d.selectPart(i),
            ),
        ],
      ),
    );
  }
}

class _PartChip extends StatelessWidget {
  final String label;
  final bool playing, chosen;
  final double progress;
  final VoidCallback onTap;

  const _PartChip({
    super.key,
    required this.label,
    required this.playing,
    required this.chosen,
    required this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final eink = isEink(context);
    final accent = eink ? scheme.onSurface : scheme.primary;
    final radius = BorderRadius.circular(inkR(17));
    return Semantics(
      button: true,
      selected: chosen,
      label: '$label${playing ? ', playing' : ''}',
      excludeSemantics: true,
      child: Material(
        color: playing
            ? (eink
                  ? scheme.surfaceContainerHighest
                  : scheme.primary.withValues(alpha: 0.16))
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: chosen ? accent : scheme.outlineVariant,
            width: inkW(chosen ? 2 : 1),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: playing ? FontWeight.w600 : FontWeight.w500,
                      color: playing && !eink
                          ? scheme.primary
                          : scheme.onSurface,
                    ),
                  ),
                ),
              ),
              if (playing)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 4,
                  height: 2.5,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(inkR(2)),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress,
                        heightFactor: 1,
                        child: ColoredBox(color: accent),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Groove pad: simple ↔ complex across, soft ↕ loud up. A grid of dots
/// that grow and take the accent colour round the handle, pulsing a little
/// on each beat while playing.
class _GroovePad extends StatelessWidget {
  final DrummerApi drummer;
  final Animation<double> pulse;
  const _GroovePad({required this.drummer, required this.pulse});

  @override
  Widget build(BuildContext context) {
    final d = drummer;
    final s = d.settings;
    final scheme = Theme.of(context).colorScheme;
    final eink = isEink(context);
    final radius = BorderRadius.circular(inkR(12));
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: scheme.onSurfaceVariant,
    );
    Widget label(String text) => DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(inkR(4)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(text, style: style),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        void move(Offset p) {
          final c = (p.dx / size.width).clamp(0.0, 1.0);
          final l = (1 - p.dy / size.height).clamp(0.0, 1.0);
          d.update((s) {
            s.complexity = c;
            s.loudness = l;
          });
        }

        return Semantics(
          label: 'Groove',
          value:
              'Loud ${(s.loudness * 100).round()}%, '
              'complex ${(s.complexity * 100).round()}%',
          child: GestureDetector(
            key: const ValueKey('groove-pad'),
            behavior: HitTestBehavior.opaque,
            onPanDown: (e) => move(e.localPosition),
            onPanUpdate: (e) => move(e.localPosition),
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: radius,
                border: Border.all(
                  color: eink ? scheme.onSurface : scheme.outlineVariant,
                  width: inkW(1),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _GroovePainter(
                          x: s.complexity,
                          y: 1 - s.loudness,
                          pulse: d.playing && !eink ? pulse : null,
                          dot: scheme.onSurfaceVariant,
                          accent: eink ? scheme.onSurface : scheme.primary,
                          ring: scheme.surface,
                          edge: eink ? scheme.onSurface : scheme.outline,
                          shadow: !eink,
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, -1),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: label('Loud'),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, 1),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: label('Soft'),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(-1, 0),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: label('Simple'),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(1, 0),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: label('Complex'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GroovePainter extends CustomPainter {
  /// The handle, 0..1 across and down.
  final double x, y;
  final Animation<double>? pulse;
  final Color dot, accent, ring, edge;
  final bool shadow;

  _GroovePainter({
    required this.x,
    required this.y,
    required this.pulse,
    required this.dot,
    required this.accent,
    required this.ring,
    required this.edge,
    required this.shadow,
  }) : super(repaint: pulse);

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 10.0, step = 14.0;
    final cols = ((size.width - 2 * inset) / step).floor();
    final rows = ((size.height - 2 * inset) / step).floor();
    final x0 = (size.width - cols * step) / 2;
    final y0 = (size.height - rows * step) / 2;
    final handle = Offset(
      inset + x * (size.width - 2 * inset),
      inset + y * (size.height - 2 * inset),
    );
    // (the pulse: strongest just after the beat, gone before the next)
    final beat = pulse == null
        ? 0.0
        : Curves.easeOut.transform(1 - pulse!.value);
    final p = Paint();
    for (var i = 0; i <= cols; i++) {
      for (var j = 0; j <= rows; j++) {
        final at = Offset(x0 + i * step, y0 + j * step);
        final dist = (at - handle).distance;
        // A soft falloff round the handle.
        final f = math.exp(-math.pow(dist / 40, 2));
        p.color = Color.lerp(dot.withValues(alpha: 0.32), accent, f)!;
        canvas.drawCircle(at, 1.3 + 1.5 * f + 1.2 * beat * f, p);
      }
    }
    // The handle: about 16 across, a ring of the surface round it.
    if (shadow) {
      canvas.drawCircle(
        handle.translate(0, 1),
        11,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    canvas.drawCircle(handle, 10, Paint()..color = ring);
    canvas.drawCircle(handle, 7.5, Paint()..color = accent);
    canvas.drawCircle(
      handle,
      10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = inkW(0.8)
        ..color = edge.withValues(alpha: shadow ? 0.5 : 1),
    );
  }

  @override
  bool shouldRepaint(_GroovePainter old) =>
      old.x != x ||
      old.y != y ||
      old.pulse != pulse ||
      old.dot != dot ||
      old.accent != accent ||
      old.ring != ring ||
      old.edge != edge;
}

/// Details: six upright sliders with their values.
class _Details extends StatelessWidget {
  final DrummerApi drummer;
  const _Details({required this.drummer});

  @override
  Widget build(BuildContext context) {
    final d = drummer;
    final s = d.settings;
    final scheme = Theme.of(context).colorScheme;
    Widget slider(
      String name,
      double v,
      void Function(DrumSettings s, double v) set,
    ) => Expanded(
      child: Column(
        children: [
          Text(
            '${(v * 100).round()}',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Expanded(
            child: RotatedBox(
              quarterTurns: 3,
              child: Slider(
                value: v.clamp(0, 1),
                semanticFormatterCallback: (v) => '$name ${(v * 100).round()}%',
                onChanged: (v) => d.update((s) => set(s, v)),
              ),
            ),
          ),
          Text(name, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
    return Row(
      children: [
        slider('Loud', s.loudness, (s, v) => s.loudness = v),
        slider('Busy', s.complexity, (s, v) => s.complexity = v),
        slider('Fills', s.fills, (s, v) => s.fills = v),
        slider('Swing', s.swing, (s, v) => s.swing = v),
        slider('Ghosts', s.ghostNotes, (s, v) => s.ghostNotes = v),
        slider('Reverb', s.reverb, (s, v) => s.reverb = v),
      ],
    );
  }
}

/// What each kit piece is called.
String drumPieceName(DrumPiece p) => switch (p) {
  DrumPiece.kick => 'Kick',
  DrumPiece.snare => 'Snare',
  DrumPiece.hiHat => 'Hi-hat',
  DrumPiece.cymbals => 'Cymbals',
  DrumPiece.toms => 'Toms',
  DrumPiece.percussion => 'Percussion',
};

/// A kit piece: lit while it plays, struck through when muted.
class _PieceButton extends StatelessWidget {
  final DrummerApi drummer;
  final DrumPiece piece;
  const _PieceButton({required this.drummer, required this.piece});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final eink = isEink(context);
    final muted = drummer.settings.muted.contains(piece);
    final name = drumPieceName(piece);
    final bg = muted
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerHighest;
    final ink = muted
        ? scheme.onSurfaceVariant.withValues(alpha: eink ? 1 : 0.45)
        : scheme.onSurface;
    return Tooltip(
      message: muted ? '$name (muted)' : name,
      child: Semantics(
        button: true,
        toggled: !muted,
        label: name,
        excludeSemantics: true,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(inkR(10)),
            side: BorderSide(
              color: muted
                  ? scheme.outlineVariant
                  : (eink ? scheme.onSurface : scheme.outline),
              width: inkW(1),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => drummer.update(
              (s) => s.muted.contains(piece)
                  ? s.muted.remove(piece)
                  : s.muted.add(piece),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                DrumPieceIcon(piece, size: 26, color: ink, detail: bg),
                if (muted)
                  CustomPaint(
                    size: const Size.square(26),
                    painter: _Strike(ink, bg),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A slash across a muted piece (with a gap of the background each side).
class _Strike extends CustomPainter {
  final Color col, bg;
  _Strike(this.col, this.bg);

  @override
  void paint(Canvas canvas, Size size) {
    final a = Offset(size.width * 0.12, size.height * 0.12);
    final b = Offset(size.width * 0.88, size.height * 0.88);
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = bg
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = col
        ..strokeWidth = inkW(1.6)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Strike old) => old.col != col || old.bg != bg;
}

/// A word button ("Fill now") or switch ("Count-in": filled when on).
class _TextChip extends StatelessWidget {
  final String label, tooltip;
  final bool? selected;
  final VoidCallback? onTap;

  const _TextChip({
    required this.label,
    required this.tooltip,
    this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final eink = isEink(context);
    final on = selected ?? false;
    final enabled = onTap != null;
    final fg = !enabled
        ? scheme.onSurface.withValues(alpha: 0.38)
        : on
        ? (eink ? scheme.surface : scheme.primary)
        : scheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        toggled: selected,
        label: label,
        excludeSemantics: true,
        child: Material(
          // (on: tinted and outlined in the accent, as the playing part)
          color: on
              ? (eink
                    ? scheme.onSurface
                    : scheme.primary.withValues(alpha: 0.16))
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(inkR(8)),
            side: BorderSide(
              color: on && !eink
                  ? scheme.primary
                  : (eink ? scheme.onSurface : scheme.outlineVariant),
              width: inkW(1),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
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

/// Switch timing, time feel, snare and what each of the song's parts is
/// played as.
void _showDrumSettings(BuildContext context, DrummerApi drummer) {
  showAppDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: drummer,
      builder: (context, _) {
        final s = drummer.settings;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        Widget row(String label, Widget field) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label)),
              field,
            ],
          ),
        );
        final bars = const [0, 1, 2, 4].contains(s.switchBars)
            ? s.switchBars
            : 1;
        return AlertDialog(
          title: const Text('Drummer settings'),
          content: SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  row(
                    'Switch parts',
                    AppDropdown<int>(
                      value: bars,
                      items: const [
                        DropdownMenuItem(
                          value: 0,
                          child: Text('On the next beat'),
                        ),
                        DropdownMenuItem(
                          value: 1,
                          child: Text('On the next bar'),
                        ),
                        DropdownMenuItem(value: 2, child: Text('After 2 bars')),
                        DropdownMenuItem(
                          value: 4,
                          child: Text('At the phrase end'),
                        ),
                      ],
                      onChanged: (v) =>
                          drummer.update((s) => s.switchBars = v!),
                    ),
                  ),
                  row(
                    'Snare',
                    AppDropdown<DrumSnare>(
                      value: s.snare,
                      items: const [
                        DropdownMenuItem(
                          value: DrumSnare.automatic,
                          child: Text('Automatic'),
                        ),
                        DropdownMenuItem(
                          value: DrumSnare.snare,
                          child: Text('Snare'),
                        ),
                        DropdownMenuItem(
                          value: DrumSnare.sideStick,
                          child: Text('Side-stick'),
                        ),
                        DropdownMenuItem(
                          value: DrumSnare.rimshot,
                          child: Text('Rimshot'),
                        ),
                      ],
                      onChanged: (v) => drummer.update((s) => s.snare = v!),
                    ),
                  ),
                  if (drummer.parts.isNotEmpty) ...[
                    const Divider(height: 24),
                    Text(
                      'This song’s parts',
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      'What the drummer plays for each one',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (var i = 0; i < drummer.parts.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    drummer.parts[i].label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    s.sectionOverrides.containsKey(i)
                                        ? 'Set by you'
                                        : switch (drummer.parts[i].match) {
                                            DrumMatch.name => 'By its name',
                                            DrumMatch.guessed => 'Guessed',
                                            DrumMatch.user => 'Set by you',
                                          },
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AppDropdown<DrumSection>(
                              value:
                                  s.sectionOverrides[i] ??
                                  drummer.parts[i].section,
                              items: [
                                for (final x in DrumSection.values)
                                  DropdownMenuItem(
                                    value: x,
                                    child: Text(_capital(drumSectionName(x))),
                                  ),
                              ],
                              onChanged: (v) => drummer.update(
                                (s) => s.sectionOverrides[i] = v!,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (s.sectionOverrides.isNotEmpty)
              TextButton(
                onPressed: () =>
                    drummer.update((s) => s.sectionOverrides.clear()),
                child: const Text('Undo my parts'),
              ),
            DialogDoneButton(onPressed: () => Navigator.pop(context)),
          ],
        );
      },
    ),
  );
}
