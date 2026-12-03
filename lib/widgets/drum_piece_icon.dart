// The drummer's kit pieces, drawn as Echoes draws them (its Step Sequencer's
// kit art, lg-app stepicons.rs kit_piece): the icon font has no drums.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../drummer/api.dart';
import '../eink.dart';

/// A kit piece at [size] (the drawing is about 20 of every 24), in [color]
/// (the icon theme's by default). Drums and the hi-hat are filled; their
/// skins and lugs are cut out in [detail] (the surface behind).
class DrumPieceIcon extends StatelessWidget {
  final DrumPiece piece;
  final double? size;
  final Color? color;
  final Color? detail;

  const DrumPieceIcon(
    this.piece, {
    super.key,
    this.size,
    this.color,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final col = color ?? IconTheme.of(context).color ?? Colors.black;
    final behind = detail ?? Theme.of(context).colorScheme.surfaceContainerHigh;
    return SizedBox.square(
      dimension: size ?? IconTheme.of(context).size ?? 24,
      child: CustomPaint(
        painter: _PiecePainter(piece, col, behind.withValues(alpha: 0.6)),
      ),
    );
  }
}

class _PiecePainter extends CustomPainter {
  final DrumPiece piece;
  final Color col, detail;
  _PiecePainter(this.piece, this.col, this.detail);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // (drawn round the centre of a 24 × 24 box, as Echoes' 28 pt row icon)
    canvas.scale(size.width / 24);
    const c = Offset(12, 12);
    final st = Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = inkW(1.3)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = col;
    final dark = Paint()
      ..color = detail
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    List<Offset> ellipse(
      double cx,
      double cy,
      double rx,
      double ry,
      double from,
      double to,
    ) => [
      for (var k = 0; k <= 24; k++)
        Offset(
          cx + rx * math.cos(from + (to - from) * k / 24),
          cy + ry * math.sin(from + (to - from) * k / 24),
        ),
    ];
    Path poly(List<Offset> pts, {bool close = true}) {
      final p = Path()..addPolygon(pts, close);
      return p;
    }

    void line(Offset a, Offset b, [Paint? p]) => canvas.drawLine(a, b, p ?? st);
    const pi = math.pi, tau = 2 * math.pi;

    switch (piece) {
      case DrumPiece.kick:
        // the bass drum's front skin, its beater and pedal
        canvas.drawCircle(c.translate(0, -1.5), 8, st);
        line(c.translate(0, -3.5), c.translate(0, 3));
        canvas.drawCircle(c.translate(0, -4), 1.6, fill);
        canvas.drawPath(
          poly([
            c.translate(-2.2, 3),
            c.translate(2.2, 3),
            c.translate(2.8, 8.5),
            c.translate(-2.8, 8.5),
          ]),
          fill,
        );
        line(c.translate(-7, 4), c.translate(-8.5, 8.5));
        line(c.translate(7, 4), c.translate(8.5, 8.5));
      case DrumPiece.hiHat:
        // a closed hi-hat from the side: the top cymbal's dome and rod over
        // the bottom cymbal
        const gap = 1.0;
        final top = c.dy - 1;
        final dome = ellipse(c.dx, top, 9, 1.6, pi, tau);
        final under = ellipse(c.dx, top, 9, 1.2, 0, pi);
        final low = ellipse(c.dx, top + gap + 1.8, 9, 1.8, 0, tau);
        canvas.drawPath(poly(low), fill);
        canvas.drawPath(poly([...dome, ...under.skip(1)]), fill);
        canvas.drawPath(
          poly([
            Offset(c.dx - 3.5, top - 1),
            Offset(c.dx, top - 4),
            Offset(c.dx + 3.5, top - 1),
          ]),
          fill,
        );
        canvas.drawPath(poly(under, close: false), dark);
        line(Offset(c.dx, top - 7), Offset(c.dx, top - 3));
      case DrumPiece.cymbals:
        // a cymbal on its stand, tilted
        canvas.drawPath(poly(ellipse(c.dx, c.dy - 2, 9, 2.6, 0, tau)), fill);
        canvas.drawCircle(c.translate(0, -3.2), 2, fill);
        line(c, c.translate(0, 8));
        line(c.translate(0, 8), c.translate(-4, 9.5));
        line(c.translate(0, 8), c.translate(4, 9.5));
      case DrumPiece.snare:
      case DrumPiece.toms:
        // a drum from the side, filled: the shell with its lugs, the top
        // skin; toms deeper
        final deep = piece == DrumPiece.toms;
        final rx = deep ? 7.5 : 8.5, h = deep ? 10.0 : 7.0;
        final top = c.dy - h / 2;
        canvas.drawPath(
          poly([
            ...ellipse(c.dx, top, rx, 2.4, pi, tau),
            ...ellipse(c.dx, top + h, rx, 2.4, 0, pi),
          ]),
          fill,
        );
        canvas.drawPath(poly(ellipse(c.dx, top, rx - 0.6, 1.8, 0, tau)), dark);
        canvas.drawPath(
          poly(
            ellipse(c.dx, top + h - 1.2, rx, 2.2, 0.1, pi - 0.1),
            close: false,
          ),
          dark,
        );
        for (final dx in deep ? const [0.0] : const [-4.5, -1.5, 1.5, 4.5]) {
          line(
            Offset(c.dx + dx, top + 2.8),
            Offset(c.dx + dx, top + h + 0.5),
            dark,
          );
        }
        if (deep) {
          line(
            Offset(c.dx - rx + 1.5, top + h * 0.55),
            Offset(c.dx + rx - 1.5, top + h * 0.55),
            dark,
          );
        }
      case DrumPiece.percussion:
        // a shaker
        canvas.drawCircle(c.translate(-1.5, -2.5), 4.5, fill);
        line(
          c.translate(0.5, 0),
          c.translate(5, 7),
          Paint()
            ..color = col
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PiecePainter old) =>
      old.piece != piece || old.col != col || old.detail != detail;
}
