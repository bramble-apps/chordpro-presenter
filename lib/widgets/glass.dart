// The Glass Effect style's liquid glass, as Echoes Pro Studio draws it (the suite's kn-ui
// glass.rs and press.rs, measured frame by frame on Logic's recordings):
//
// * The glass: what's behind blurred, the surface tint over it (#FAFAFA / #2A2A2C at 40 %
//   where the page shows through, 72 % on a panel), a fine white rim lit at 45° (both lit
//   corners, up to 42 %), a hairline edge and a faint contact shadow.
// * A press: the capsule grows a point each end and a third of one top and bottom at once
//   (an ease-out over ~55 ms), its buttons with it; a light centred on the pointer eases in
//   and follows it while held. Let go, it shrinks back in ~20 ms, dips a touch under its
//   size, and the light travels on outward as a wave and fades over 200 ms.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../eink.dart';
import '../themes.dart';

/// The glass's surface tint (glass.rs).
Color glassTint(bool light) =>
    light ? const Color(0xFFFAFAFA) : const Color(0xFF2A2A2C);

/// Points round a rounded rectangle with their outward normals (glass.rs outline).
List<(Offset, Offset)> _outline(Rect r, double radius) {
  final rad = math.max(
    0.5,
    math.min(radius, math.min(r.width / 2, r.height / 2)),
  );
  final corners = [
    (Offset(r.left + rad, r.top + rad), math.pi),
    (Offset(r.right - rad, r.top + rad), 1.5 * math.pi),
    (Offset(r.right - rad, r.bottom - rad), 0.0),
    (Offset(r.left + rad, r.bottom - rad), 0.5 * math.pi),
  ];
  const steps = 16;
  final out = <(Offset, Offset)>[];
  for (var i = 0; i < 4; i++) {
    final (c, a0) = corners[i];
    for (var k = 0; k <= steps; k++) {
      final a = a0 + k / steps * math.pi / 2;
      final n = Offset(math.cos(a), math.sin(a));
      out.add((c + n * rad, n));
    }
    // along the straight side to the next corner
    final (next, na) = corners[(i + 1) % 4];
    final end = next + Offset(math.cos(na), math.sin(na)) * rad;
    final (start, n) = out.last;
    final parts = ((end - start).distance / 5).floor();
    for (var j = 1; j < parts; j++) {
      out.add((Offset.lerp(start, end, j / parts)!, n));
    }
  }
  return out;
}

/// The contact shadow under a glass shape (macOS 26: tight and faint).
void paintGlassShadow(Canvas c, Rect r, double radius, bool light) {
  final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
  c.drawRRect(
    rr.shift(const Offset(0, 1)),
    Paint()
      ..color = Color.fromARGB(light ? 14 : 40, 0, 0, 0)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );
}

/// The glass's surface: its tint at [tint] strength (0.4 over the page, 0.72 on a panel).
void paintGlassTint(Canvas c, Rect r, double radius, bool light, double tint) {
  c.drawRRect(
    RRect.fromRectAndRadius(r, Radius.circular(radius)),
    Paint()..color = glassTint(light).withValues(alpha: tint),
  );
}

/// Bands round an outline, as kn-ui's meshes: for each row an offset along the outward normal
/// (pt) and its colour by the normal; the colour eases from row to row across the band.
void _bands(
  Canvas c,
  List<(Offset, Offset)> pts,
  List<(double, Color Function(Offset n))> rows,
) {
  final pos = <Offset>[];
  final col = <Color>[];
  for (var i = 0; i < pts.length; i++) {
    final (q, n) = pts[i];
    final (q2, n2) = pts[(i + 1) % pts.length];
    for (var k = 0; k < rows.length - 1; k++) {
      final (o0, f0) = rows[k];
      final (o1, f1) = rows[k + 1];
      final a = q + n * o0, b = q + n * o1, a2 = q2 + n2 * o0, b2 = q2 + n2 * o1;
      var ca = f0(n), cb = f1(n), ca2 = f0(n2), cb2 = f1(n2);
      if (ca.a == 0 && cb.a == 0 && ca2.a == 0 && cb2.a == 0) continue;
      // (a transparent end takes the colour it fades from: the web renderer blends vertex
      // colours unpremultiplied, so transparent *black* turned a white fade grey, a dark ring)
      Color clearOf(Color c, Color other) => c.a == 0 ? other.withValues(alpha: 0) : c;
      ca = clearOf(ca, cb);
      cb = clearOf(cb, ca);
      ca2 = clearOf(ca2, cb2);
      cb2 = clearOf(cb2, ca2);
      pos.addAll([a, b, a2, b, b2, a2]);
      col.addAll([ca, cb, ca2, cb, cb2, ca2]);
    }
  }
  if (pos.isEmpty) return;
  c.drawVertices(
    ui.Vertices(ui.VertexMode.triangles, pos, colors: col),
    BlendMode.dst,
    Paint(),
  );
}

const _clear = Color(0x00000000);

/// Prominent glass's rim (Apple's tinted Done button): a bright edge all round just inside,
/// strongest at the lit corners (top left, bottom right), soft over two points.
void paintProminentRim(Canvas c, Rect r, double radius) {
  const dir = Offset(-math.sqrt1_2, -math.sqrt1_2);
  _bands(c, _outline(r, radius), [
    (0, (_) => const Color(0x00FFFFFF)),
    (
      -0.75,
      (n) => Color.fromARGB(
        ((0.28 + 0.42 * (n.dx * dir.dx + n.dy * dir.dy).abs()) * 255).round(),
        255,
        255,
        255,
      ),
    ),
    (-2.25, (_) => const Color(0x00FFFFFF)),
  ]);
}

/// The rim lit at 45° (glass.rs: both lit corners, white at up to 42 %, soft outside,
/// brightest on the edge, gone a point inside) and the hairline edge, over everything else.
void paintGlassRim(Canvas c, Rect r, double radius, bool light) {
  const dir = Offset(math.sqrt1_2, math.sqrt1_2);
  _bands(c, _outline(r, radius), [
    (0.4, (_) => _clear),
    (
      -0.2,
      (n) => Color.fromARGB(
        ((n.dx * dir.dx + n.dy * dir.dy).abs() * 0.42 * 255).round(),
        255,
        255,
        255,
      ),
    ),
    (-1.0, (_) => _clear),
  ]);
  c.drawRRect(
    RRect.fromRectAndRadius(r, Radius.circular(radius)).deflate(0.25),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = Color.fromARGB(light ? 28 : 14, 255, 255, 255),
  );
}

// ---- light mode (kn-ui capsule.rs): on a white page the glass all but vanishes, so the
// suite's light capsules add Apple Notes' edges (measured on macOS 26) and a shadow below.

/// How much darker than Apple's the light rim is drawn (Linux laptop panels: capsule.rs).
const rimBoost = 1.6;

/// The shadow only under a light capsule: cast by the capsule 4 pt smaller all round, so none
/// shows beside it (0, 6 pt down, 16 pt blur, black at 6 %).
void paintUnderShadow(Canvas c, Rect r, double radius) {
  c.drawRRect(
    RRect.fromRectAndRadius(
      r.deflate(4).shift(const Offset(0, 6)),
      Radius.circular(math.max(radius - 4, 0)),
    ),
    Paint()
      ..color = const Color.fromARGB(15, 0, 0, 0)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
  );
}

/// A light capsule's edges by the edge's angle (capsule.rs edges, Apple Notes measured): a
/// faint shade ~15 pt deep inside the round ends; a white line just inside the top and bottom
/// (brightest a pixel in, gone by three); the rim, one pixel just outside, black at 25 % on the
/// round ends falling to 7.5 % along the top and bottom (times [rimBoost]). [px]: a device
/// pixel.
void paintLightEdges(Canvas c, Rect r, double radius, double px) {
  final pts = _outline(r, radius);
  _bands(c, pts, [
    (-30 * px, (_) => _clear),
    (-0.5 * px, (n) => Color.fromARGB((5 * n.dx * n.dx).round(), 0, 0, 0)),
  ]);
  _bands(c, pts, [
    (0, (_) => _clear),
    (
      -px,
      (n) => Color.fromARGB(
        (255 * math.pow(n.dy.abs(), 3)).round(),
        255,
        255,
        255,
      ),
    ),
    (-3 * px, (_) => _clear),
  ]);
  _bands(c, pts, [
    (-0.5 * px, (_) => _clear),
    (
      0.5 * px,
      (n) => Color.fromARGB(
        ((0.075 + 0.175 * math.pow(n.dx.abs(), 3.5)) * rimBoost * 255)
            .round()
            .clamp(0, 255),
        0,
        0,
        0,
      ),
    ),
    (1.5 * px, (_) => _clear),
  ]);
}

// ---- the press (press.rs)

/// A press's look at a moment: `grow` 1 = settled, `light` the glow's strength, `front` the
/// release wave's radius (pt).
class PressLook {
  const PressLook(this.grow, this.light, this.front);
  final double grow, light;
  final double? front;
}

double _smoothstep(double e0, double e1, double t) {
  final x = ((t - e0) / (e1 - e0)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// A press's look `now` (seconds), for one that began at [down] and was let go at [up].
PressLook pressLook(double down, double? up, double now) {
  double rise(double t) {
    final x = math.min((math.max(t, 0) + 0.005) / 0.055, 1.0);
    return 1 - (1 - x) * (1 - x);
  }

  if (up == null) {
    final g = rise(now - down);
    return PressLook(g, g, null);
  }
  // (a quick tap still shows ~150 ms)
  final end = math.max(up, down + 0.15);
  final held = rise(math.min(end, now) - down);
  final tr = math.max(now - end, 0.0);
  final under =
      0.08 * math.sin(math.pi * ((tr - 0.012) / 0.09).clamp(0.0, 1.0));
  return PressLook(
    held * (1 - _smoothstep(0, 0.015, tr)) - under,
    held * (1 - _smoothstep(0, 0.2, tr)),
    now > end ? 800 * tr : null,
  );
}

/// Whether a press let go at [up] has finished playing by [now].
bool pressDone(double down, double? up, double now) =>
    up != null && now > math.max(up, down + 0.15) + 0.3;

/// The glow's strength (0..1) [d] pt from its centre; [front]: the release wave's radius.
/// Held: brightest at the pointer, half by ~25 pt, nearly none 75 pt away. Let go: the
/// bright part moves outward, the middle darkening behind it.
double glowAt(double d, double? front) {
  double f(double d) => math.exp(-math.pow(math.max(d, 0) / 34, 1.5));
  if (front == null) return f(d);
  final behind = d < front ? math.exp(-math.pow((front - d) / 60, 2)) : 1.0;
  return f(d - front) * behind;
}

/// How much the capsule grows on each side (pt) for `grow`: +1 pt each end, +0.3 pt top and
/// bottom; never under a device pixel ([px]) while it shows.
Offset pressGrow(double grow, double px) {
  if (grow < 0) return Offset(grow, 0.3 * grow);
  final floor = px >= 0.99 ? px * grow.clamp(0.0, 1.0) : 0.0;
  return Offset(math.max(grow, floor), math.max(0.3 * grow, floor));
}

/// The light's peak over a capsule [w] wide: 16 % in a narrow one, 2 % from 230 pt; none in
/// light mode (Logic shows none on its light capsules).
double lightAmp(double w, bool lightMode) => lightMode
    ? 0
    : 0.16 + (0.02 - 0.16) * ((w - 120) / 110).clamp(0.0, 1.0);

/// The pressed capsule's light: white over the glass, strongest at [at], inside the capsule.
void paintPressLight(
  Canvas c,
  Rect cap,
  double radius,
  Offset at,
  PressLook l,
  double amp,
) {
  if (l.light <= 0 || amp <= 0) return;
  final r = math.min(radius, cap.height / 2);
  final centre = Offset(
    at.dx.clamp(cap.left + r * 0.5, math.max(cap.left + r * 0.5, cap.right - r * 0.5)),
    cap.center.dy,
  );
  final reach = [
    cap.topLeft,
    cap.topRight,
    cap.bottomLeft,
    cap.bottomRight,
  ].map((p) => (p - centre).distance).reduce(math.max);
  const n = 32;
  final stops = [for (var k = 0; k <= n; k++) k / n];
  final colors = [
    for (final t in stops)
      Color.fromARGB(
        (amp * l.light * glowAt(t * reach, l.front) * 255).round().clamp(0, 255),
        255,
        255,
        255,
      ),
  ];
  c.save();
  c.clipRRect(
    RRect.fromRectAndRadius(
      cap.deflate(0.75),
      Radius.circular(math.max(r - 0.75, 0)),
    ),
  );
  c.drawRect(cap, Paint()..shader = ui.Gradient.radial(centre, reach, colors, stops));
  c.restore();
}

// ---- widgets

/// A piece of liquid glass under [child]: a capsule (no [radius]) or a rounded rectangle.
/// With [press], pressing in it plays Echoes' press (the capsule grows with its buttons and
/// lights at the pointer); the press doesn't take the tap from the buttons.
class GlassSurface extends StatefulWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius,
    this.tint = 0.4,
    this.press = true,
    this.blur = 10,
    this.color,
  });

  final Widget child;

  /// Corner radius; null = a capsule (half the height).
  final double? radius;

  /// The tint's strength over the blurred backdrop.
  final double tint;
  final bool press;

  /// The backdrop blur's sigma.
  final double blur;

  /// The tint's colour (null: the glass's own grey). Apple's prominent glass (a Done ✓)
  /// is tinted with the accent.
  final Color? color;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_frame);

  /// The frame's time (seconds since the ticker started), so every frame of the press is
  /// placed where it's shown.
  double _now = 0;
  double? _down, _up;
  Offset _glow = Offset.zero;

  /// The capsule's size when the press began.
  Size? _size;

  void _frame(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;
    final d = _down;
    if (d == null || pressDone(d, _up, _now)) {
      _ticker.stop();
      setState(() => _down = _up = null);
      return;
    }
    setState(() {});
  }

  bool get _animates =>
      widget.press && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  void _pointerDown(PointerDownEvent e) {
    if (!_animates) return;
    if (!_ticker.isActive) {
      _now = 0;
      _ticker.start();
    }
    _down = _now;
    _up = null;
    _glow = e.localPosition;
    _size = context.size;
    setState(() {});
  }

  void _pointerMove(PointerMoveEvent e) {
    if (_down != null && _up == null) _glow = e.localPosition;
  }

  void _pointerUp() {
    if (_down != null && _up == null) _up = _now;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final d = _down;
    final look = d == null ? null : pressLook(d, _up, _now);
    final px = 1 / MediaQuery.devicePixelRatioOf(context);
    // the shadow, the backdrop blurred, the tint and a press's light, the buttons, the rim
    Widget glass = CustomPaint(
      painter: _ShadowPainter(light: light, radius: widget.radius),
      // (a tinted glass, the prominent ✓, keeps only its own lit rim)
      foregroundPainter: light && widget.color == null
          ? _EdgesPainter(radius: widget.radius, px: px)
          : null,
      child: _BlurBehind(
        radius: widget.radius,
        sigma: widget.blur,
        child: CustomPaint(
          painter: _GlassPainter(
            light: light,
            radius: widget.radius,
            tint: widget.tint,
            color: widget.color,
            press: look,
            glow: _glow,
          ),
          foregroundPainter: _RimPainter(
            light: light,
            radius: widget.radius,
            prominent: widget.color != null,
          ),
          child: widget.child,
        ),
      ),
    );
    // (always in a Transform, the identity at rest: the same widgets pressed or not, so the
    // button under the pointer keeps its tap)
    var sx = 1.0, sy = 1.0;
    final size = _size;
    if (look != null && size != null && size.width > 0 && size.height > 0) {
      final g = pressGrow(look.grow, px);
      sx = (size.width + 2 * g.dx) / size.width;
      sy = (size.height + 2 * g.dy) / size.height;
    }
    glass = Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(sx, sy, 1),
      child: glass,
    );
    if (!widget.press) return glass;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _pointerDown,
      onPointerMove: _pointerMove,
      onPointerUp: (_) => _pointerUp(),
      onPointerCancel: (_) => _pointerUp(),
      child: glass,
    );
  }
}

double _radiusFor(double? radius, Size size) =>
    math.min(radius ?? size.height / 2, math.min(size.width, size.height) / 2);

/// The backdrop, blurred, within the glass's shape; then [child] over it.
class _BlurBehind extends StatelessWidget {
  const _BlurBehind({required this.radius, required this.sigma, required this.child});
  final double? radius;
  final double sigma;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: _GlassClip(radius),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    ),
  );
}

class _GlassClip extends CustomClipper<Path> {
  const _GlassClip(this.radius);
  final double? radius;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(_radiusFor(radius, size)),
      ),
    );

  @override
  bool shouldReclip(_GlassClip old) => old.radius != radius;
}

class _ShadowPainter extends CustomPainter {
  _ShadowPainter({required this.light, required this.radius});
  final bool light;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final rad = _radiusFor(radius, size);
    if (light) paintUnderShadow(canvas, r, rad);
    paintGlassShadow(canvas, r, rad, light);
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.light != light || old.radius != radius;
}

/// Over the blurred backdrop, under the buttons: the tint and a press's light.
class _GlassPainter extends CustomPainter {
  _GlassPainter({
    required this.light,
    required this.radius,
    required this.tint,
    required this.press,
    required this.glow,
    this.color,
  });
  final bool light;
  final double? radius;
  final double tint;
  final Color? color;
  final PressLook? press;
  final Offset glow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final rad = _radiusFor(radius, size);
    final c = color;
    if (c == null) {
      paintGlassTint(canvas, r, rad, light, tint);
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(rad)),
        Paint()..color = c.withValues(alpha: tint),
      );
      // prominent glass's sheen: lighter at the top, easing out by the middle
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(rad)),
        Paint()
          ..shader = ui.Gradient.linear(
            r.topCenter,
            r.center,
            [
              const Color(0x2EFFFFFF),
              const Color(0x00FFFFFF),
            ],
          ),
      );
    }
    final p = press;
    if (p != null) {
      paintPressLight(canvas, r, rad, glow, p, lightAmp(size.width, light));
    }
  }

  @override
  bool shouldRepaint(_GlassPainter old) =>
      old.light != light ||
      old.radius != radius ||
      old.tint != tint ||
      old.color != color ||
      old.press != press ||
      old.glow != glow;
}

class _EdgesPainter extends CustomPainter {
  _EdgesPainter({required this.radius, required this.px});
  final double? radius;
  final double px;

  @override
  void paint(Canvas canvas, Size size) => paintLightEdges(
    canvas,
    Offset.zero & size,
    _radiusFor(radius, size),
    px,
  );

  @override
  bool shouldRepaint(_EdgesPainter old) =>
      old.radius != radius || old.px != px;
}

class _RimPainter extends CustomPainter {
  _RimPainter({
    required this.light,
    required this.radius,
    this.prominent = false,
  });
  final bool light;
  final double? radius;
  final bool prominent;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final rad = _radiusFor(radius, size);
    if (prominent) paintProminentRim(canvas, r, rad);
    paintGlassRim(canvas, r, rad, light);
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.light != light || old.radius != radius || old.prominent != prominent;
}

/// Echoes' button pill: Logic's 32 × 28 pt rounded pill centred in a button's 40 pt cell (a
/// button of another size keeps 4 pt free each side and at most 28 pt of height).
class GlassPillBorder extends OutlinedBorder {
  const GlassPillBorder({super.side});

  Rect _pill(Rect rect) {
    final w = math.max(rect.width - 8, math.min(rect.width, 24.0));
    final h = math.min(math.max(rect.height - 4, math.min(rect.height, 20.0)), 28.0);
    return Rect.fromCenter(center: rect.center, width: w, height: h);
  }

  Path _path(Rect rect) {
    final p = _pill(rect);
    return Path()
      ..addRRect(RRect.fromRectAndRadius(p, Radius.circular(p.height / 2)));
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    final p = _pill(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(p, Radius.circular(p.height / 2)),
      side.toPaint(),
    );
  }

  @override
  ShapeBorder scale(double t) => GlassPillBorder(side: side.scale(t));

  @override
  OutlinedBorder copyWith({BorderSide? side}) =>
      GlassPillBorder(side: side ?? this.side);
}

/// A floating panel's background (Pads, the drummer, the tuner): the theme's raised surface
/// with an outline, or under Glass Effect a pane of glass (the page blurred behind it under
/// the 72 % tint, Echoes' rim). Full screen it's a plain surface.
class PanelSurface extends StatelessWidget {
  const PanelSurface({super.key, required this.fullscreen, required this.child});
  final bool fullscreen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = inkR(fullscreen ? 0 : 18);
    if (StyleExtras.of(context).glass && !fullscreen && !einkActive) {
      return GlassSurface(
        radius: radius,
        tint: 0.72,
        press: false,
        blur: 20,
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
    }
    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: inkE(fullscreen ? 0 : 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: fullscreen
            ? BorderSide.none
            : BorderSide(color: scheme.outline, width: inkW(1.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
