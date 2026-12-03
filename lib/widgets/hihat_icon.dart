// The drummer's toolbar icon: a hi-hat on its stand, drawn in lines the
// weight of the icon font's. While the drums play the top cymbal lifts off
// and comes down onto the bottom one in time, as a drummer's foot works it:
// closed on each beat, open between. Stopped, it opens and closes once when
// the pointer comes over it, as the other toolbar icons move on hover. Still
// on e-ink. (It moves whatever the system's reduced-motion setting: it shows
// the beat, as a metronome's light does, and the desktop app could report
// reduced motion while the user's animations are on.)
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../drummer/api.dart';
import '../eink.dart';

class HiHatIcon extends StatefulWidget {
  final DrummerApi drummer;
  final double? size;
  final Color? color;
  const HiHatIcon({super.key, required this.drummer, this.size, this.color});

  @override
  State<HiHatIcon> createState() => _HiHatIconState();
}

class _HiHatIconState extends State<HiHatIcon>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_frame);

  /// How far the top cymbal is up, 0 (closed) .. 1 (open).
  final _lift = ValueNotifier<double>(0);

  /// The beat last seen and when it came (on the ticker's clock).
  int _beat = -1;
  Duration _beatAt = Duration.zero, _now = Duration.zero;

  /// Stopped, the pointer coming over it opens and closes it once (as the
  /// other toolbar icons move on hover); when that began.
  Duration? _hoverAt;
  static const _hoverRun = Duration(milliseconds: 420);

  void _hover() {
    if (widget.drummer.playing || isEink(context) || _hoverAt != null) return;
    if (!_ticker.isActive) {
      _now = Duration.zero;
      _ticker.start();
    }
    _hoverAt = _now;
  }

  @override
  void initState() {
    super.initState();
    widget.drummer.addListener(_changed);
  }

  @override
  void didUpdateWidget(HiHatIcon old) {
    super.didUpdateWidget(old);
    if (old.drummer != widget.drummer) {
      old.drummer.removeListener(_changed);
      widget.drummer.addListener(_changed);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _changed();
  }

  @override
  void dispose() {
    widget.drummer.removeListener(_changed);
    _ticker.dispose();
    _lift.dispose();
    super.dispose();
  }

  bool get _moving =>
      widget.drummer.playing && !isEink(context);

  void _changed() {
    if (!mounted) return;
    final d = widget.drummer;
    final at = d.bar * d.beatsPerBar + d.beat;
    if (at != _beat) {
      _beat = at;
      _beatAt = _now;
    }
    if (_moving) {
      _hoverAt = null;
      if (!_ticker.isActive) {
        _now = _beatAt = Duration.zero;
        _ticker.start();
      }
    } else if (_hoverAt == null) {
      if (_ticker.isActive) _ticker.stop();
      _lift.value = 0;
    }
  }

  void _frame(Duration elapsed) {
    _now = elapsed;
    if (!widget.drummer.playing) {
      // the hover's one open and close
      final at = _hoverAt;
      final t = at == null
          ? 1.0
          : (elapsed - at).inMicroseconds / _hoverRun.inMicroseconds;
      if (t >= 1) {
        _hoverAt = null;
        _lift.value = 0;
        _ticker.stop();
      } else {
        _lift.value = 0.8 * math.pow(math.sin(math.pi * t), 2).toDouble();
      }
      return;
    }
    final bpm = widget.drummer.bpm;
    final beat = Duration(microseconds: (6e7 / (bpm > 0 ? bpm : 120)).round());
    final t = ((elapsed - _beatAt).inMicroseconds / beat.inMicroseconds).clamp(
      0.0,
      1.0,
    );
    // Closed on the beat, open half-way, closing again for the next: eased
    // at both ends (and shut if the next beat is late).
    _lift.value = math.pow(math.sin(math.pi * t), 2).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final icon = IconTheme.of(context);
    final size = widget.size ?? icon.size ?? 24;
    final color = widget.color ?? icon.color ?? Colors.black;
    return SizedBox.square(
      dimension: size,
      child: MouseRegion(
        onEnter: (_) => _hover(),
        child: CustomPaint(painter: HiHatPainter(_lift, color)),
      ),
    );
  }
}

/// Draws the hi-hat with its top cymbal [lift] up (0..1).
class HiHatPainter extends CustomPainter {
  final ValueListenable<double> lift;
  final Color color;
  HiHatPainter(this.lift, this.color) : super(repaint: lift);

  /// How far the top cymbal travels, in a 24-unit box.
  static const travel = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final up = lift.value * travel;
    final st = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      // (the icon font's line, 1.5 in 24)
      ..strokeWidth = inkW(1.5)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // A cymbal from the side: its flat face at [y], domed to the bell
    // ([dir] -1 up, 1 down).
    Path cymbal(double y, double dir) => Path()
      ..moveTo(2.5, y)
      ..lineTo(21.5, y)
      ..quadraticBezierTo(12, y + dir * 5.6, 2.5, y)
      ..close();
    // The bottom cymbal, bell down, on its stand's three legs.
    canvas.drawPath(cymbal(14, 1), st);
    canvas.drawLine(const Offset(12, 16.8), const Offset(12, 21.5), st);
    canvas.drawLine(const Offset(12, 19.2), const Offset(7.5, 21.8), st);
    canvas.drawLine(const Offset(12, 19.2), const Offset(16.5, 21.8), st);
    // The top cymbal, bell up, resting on the bottom one (the lines just
    // touching) until it lifts, and its rod rising with it.
    final y = 12.5 - up;
    canvas.drawPath(cymbal(y, -1), st);
    canvas.drawLine(Offset(12, y - 2.8), Offset(12, y - 7.5), st);
    // The rod between the two, seen as the top one lifts.
    if (up > 0) canvas.drawLine(Offset(12, y), const Offset(12, 14), st);
    canvas.restore();
  }

  @override
  bool shouldRepaint(HiHatPainter old) =>
      old.lift != lift || old.color != color;
}
