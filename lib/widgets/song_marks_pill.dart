// The song's tempo, time signature and key in one grey pill beside its title
// (as Logic's LCD, in one row): ♩ 100 | 4/4 | Cmaj ⌄. Each part opens what
// changes it: drag the tempo up or down (or tap it for − / + and Tap tempo),
// the time signature's menu, and the key wheel. Its size follows the Format
// pane's Details size.
import 'package:flutter/material.dart';

import '../bramble_icons.dart';
import '../fonts.dart';
import '../music.dart';
import 'song_marks.dart';

/// What the pill changes on the song.
class SongMarksActions {
  /// The song's tempo ("100"; empty: none).
  final ValueChanged<String> onTempo;

  /// The song's time signature ("6/8"; empty: none).
  final ValueChanged<String> onTime;

  /// Opens the key wheel, rising from [context]'s box (the pill).
  final void Function(BuildContext context) onKey;

  const SongMarksActions({
    required this.onTempo,
    required this.onTime,
    required this.onKey,
  });
}

/// The time signatures offered.
const songTimeSignatures = ['2/4', '3/4', '4/4', '5/4', '6/8', '7/8', '12/8'];

class SongMarksPill extends StatefulWidget {
  final String tempo;
  final String time;
  final MusicKey? songKey;

  /// The text's size in pixels (the pill is twice as tall).
  final double size;
  final Color? color;
  final SongMarksActions actions;

  const SongMarksPill({
    super.key,
    required this.tempo,
    required this.time,
    required this.songKey,
    required this.actions,
    this.size = 15,
    this.color,
  });

  /// "C" → ("C", "maj"), "Am" → ("A", "min").
  static (String, String) keyParts(MusicKey k) {
    final n = k.name;
    return k.minor ? (n.substring(0, n.length - 1), 'min') : (n, 'maj');
  }

  @override
  State<SongMarksPill> createState() => _SongMarksPillState();
}

class _SongMarksPillState extends State<SongMarksPill> {
  /// The tempo while it's being dragged (saved on letting go).
  int? _dragBpm;
  double _dragStart = 0;
  int _startBpm = 0;

  int? get _bpm => int.tryParse(
    SongMarks.tempoText(widget.tempo).split(RegExp('[.,]')).first,
  );

  @override
  void initState() {
    super.initState();
    FontService.ensure('sfera');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = widget.color ?? scheme.onSurface;
    final dim = scheme.onSurfaceVariant;
    final s = widget.size;
    final family = FontOption('sfera', '').family;
    TextStyle face([Color? c]) => TextStyle(
      fontFamily: family,
      fontSize: s,
      height: 1,
      fontWeight: FontWeight.w500,
      color: c ?? ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final bpm = _dragBpm ?? _bpm;
    final time = widget.time.trim();
    final key = widget.songKey;
    final pad = EdgeInsets.symmetric(horizontal: s * .7);

    Widget part({
      required String tooltip,
      required Widget child,
      VoidCallback? onTap,
      EdgeInsets? padding,
      Key? key,
    }) => Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(s * .5),
        onTap: onTap,
        child: Padding(
          padding: padding ?? pad,
          child: Center(child: child),
        ),
      ),
    );
    final divider = Container(
      width: 1,
      margin: EdgeInsets.symmetric(vertical: s * .45),
      color: scheme.outlineVariant,
    );

    final tempo = GestureDetector(
      onVerticalDragStart: (d) => setState(() {
        _dragStart = d.globalPosition.dy;
        _startBpm = _bpm ?? 100;
        _dragBpm = _startBpm;
      }),
      onVerticalDragUpdate: (d) => setState(
        () => _dragBpm = (_startBpm + (_dragStart - d.globalPosition.dy) / 3)
            .round()
            .clamp(30, 300),
      ),
      onVerticalDragEnd: (_) {
        final v = _dragBpm;
        setState(() => _dragBpm = null);
        if (v != null && v != _bpm) widget.actions.onTempo('$v');
      },
      child: Builder(
        builder: (context) => part(
          key: const ValueKey('marks-tempo'),
          tooltip: 'Tempo: drag up or down, or tap to set',
          onTap: () => _tempoMenu(context),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: Size(s * .48, s * 1.05),
                painter: QuarterNotePainter(ink),
              ),
              SizedBox(width: s * .35),
              Text(
                bpm == null ? '–' : '$bpm',
                style: face(bpm == null ? dim : null),
              ),
            ],
          ),
        ),
      ),
    );

    final sig = Builder(
      builder: (context) => part(
        key: const ValueKey('marks-time'),
        tooltip: 'Time signature',
        onTap: () => _timeMenu(context),
        child: Text(
          time.isEmpty ? '–/–' : time,
          style: face(time.isEmpty ? dim : null),
        ),
      ),
    );

    final (root, mode) = key == null
        ? ('Key', '')
        : SongMarksPill.keyParts(key);
    // The key and its ⌄ open the key wheel; the arrow sits as far from "maj"
    // as from the pill's edge.
    final keyPart = Builder(
      builder: (context) => part(
        key: const ValueKey('marks-key'),
        tooltip: 'Change key',
        onTap: () => widget.actions.onKey(context),
        padding: EdgeInsets.only(left: s * .7, right: s * .45),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$root$mode', style: face(key == null ? dim : null)),
            SizedBox(width: s * .45),
            Icon(BrambleIcons.caretDown, size: s * .8, color: dim),
          ],
        ),
      ),
    );

    return Semantics(
      label: [
        if (bpm != null) '$bpm beats per minute',
        if (time.isNotEmpty) '$time time',
        if (key != null) 'key of ${key.name}',
      ].join(', '),
      child: Material(
        color: scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(s * .62),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: s * 2,
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [tempo, divider, sig, divider, keyPart],
            ),
          ),
        ),
      ),
    );
  }

  RelativeRect _below(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final r = Rect.fromPoints(
      box.localToGlobal(Offset.zero, ancestor: overlay),
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
    );
    return RelativeRect.fromRect(
      r.translate(0, r.height + 4),
      Offset.zero & overlay.size,
    );
  }

  Future<void> _timeMenu(BuildContext context) async {
    final current = widget.time.trim();
    final v = await showMenu<String>(
      context: context,
      position: _below(context),
      initialValue: current,
      constraints: const BoxConstraints(minWidth: 140),
      // (the same compact rows on phones as on desktop: Material's touch
      // density would make each row 56 tall, the menu taller than the pill
      // is wide)
      items: [
        for (final t in songTimeSignatures) _row(t, t, t == current),
        const PopupMenuDivider(height: 9),
        _row('', 'None', current.isEmpty),
      ],
    );
    if (v != null && v != current) widget.actions.onTime(v);
  }

  /// A menu row 40 tall, with a ✓ when [checked].
  PopupMenuItem<String> _row(String value, String label, bool checked) =>
      PopupMenuItem(
        value: value,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: checked ? const Icon(BrambleIcons.check, size: 18) : null,
            ),
            Text(label),
          ],
        ),
      );

  Future<void> _tempoMenu(BuildContext context) async {
    var v = _bpm ?? 100;
    final taps = <DateTime>[];
    await showMenu<int>(
      context: context,
      position: _below(context),
      items: [
        PopupMenuItem<int>(
          enabled: false,
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: StatefulBuilder(
            builder: (context, set) {
              final ink = Theme.of(context).colorScheme.onSurface;
              void to(int n) => set(() => v = n.clamp(30, 300));
              return DefaultTextStyle.merge(
                style: TextStyle(color: ink),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Slower',
                      onPressed: () => to(v - 1),
                      icon: const Icon(BrambleIcons.minus),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '$v',
                        key: const ValueKey('marks-tempo-value'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Faster',
                      onPressed: () => to(v + 1),
                      icon: const Icon(BrambleIcons.plus),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        final now = DateTime.now();
                        taps
                          ..removeWhere(
                            (t) => now.difference(t).inMilliseconds > 2500,
                          )
                          ..add(now);
                        if (taps.length > 1) {
                          final gap =
                              now.difference(taps.first).inMilliseconds /
                              (taps.length - 1);
                          to((60000 / gap).round());
                        }
                      },
                      child: const Text('Tap'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
    // (kept as the menu closes)
    if (v != _bpm) widget.actions.onTempo('$v');
  }
}
