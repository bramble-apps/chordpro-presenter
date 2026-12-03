import 'dart:io';
import 'dart:ui' as ui;

import 'package:bilingual_projector/bramble_icons.dart';
import 'package:bilingual_projector/themes.dart';
import 'package:bilingual_projector/widgets/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeData _glass(Brightness b) =>
    buildTheme(themeById(defaultThemeId), b, style: UiStyle.glass);

Widget _bar({required VoidCallback onTap, bool selected = false}) => Center(
  child: GlassSurface(
    key: const ValueKey('bar'),
    child: Material(
      type: MaterialType.transparency,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: const ValueKey('a'),
            onPressed: onTap,
            icon: const Icon(BrambleIcons.eye),
          ),
          IconButton(
            isSelected: selected,
            onPressed: () {},
            icon: const Icon(BrambleIcons.waves),
          ),
        ],
      ),
    ),
  ),
);

/// The capsule's press transform, null at rest (the identity).
Matrix4? _transform(WidgetTester tester) {
  final m = tester
      .widget<Transform>(
        find
            .descendant(
              of: find.byKey(const ValueKey('bar')),
              matching: find.byType(Transform),
            )
            .first,
      )
      .transform;
  return m.isIdentity() ? null : m;
}

void main() {
  test('the style is offered and floats its toolbars', () {
    expect(UiStyle.glass.label, 'Glass Effect');
    final t = _glass(Brightness.dark);
    final x = t.extension<StyleExtras>()!;
    expect(x.glass, isTrue);
    expect(x.headerBar, isFalse);
    expect(x.toolbarShape, isA<StadiumBorder>());
    // other styles stay solid
    expect(
      buildTheme(themeById(defaultThemeId), Brightness.dark)
          .extension<StyleExtras>()!
          .glass,
      isFalse,
    );
  });

  test('press curve: grows at once, settles, dips under on release, then rests', () {
    final held = pressLook(0, null, 0.1);
    expect(held.grow, closeTo(1, 1e-9));
    expect(held.light, closeTo(1, 1e-9));
    expect(held.front, isNull);
    expect(pressLook(0, null, 0.0).grow, greaterThan(0.15));
    // let go at 0.3: back within ~20 ms, a little under its size, the wave moving out
    final after = pressLook(0, 0.3, 0.33);
    expect(after.grow, lessThan(0));
    expect(after.front, closeTo(24, 0.5));
    final rest = pressLook(0, 0.3, 0.7);
    expect(rest.grow.abs(), lessThan(1e-9));
    expect(rest.light, closeTo(0, 1e-9));
    expect(pressDone(0, 0.3, 0.7), isTrue);
    expect(pressDone(0, null, 5), isFalse);
    // a quick tap still shows ~150 ms
    expect(pressLook(0, 0.02, 0.1).grow, closeTo(1, 1e-6));
  });

  test('glow: half by ~25 pt; the release wave leaves the middle dark', () {
    expect(glowAt(0, null), 1);
    expect(glowAt(25, null), closeTo(0.53, 0.05));
    expect(glowAt(75, null), lessThan(0.05));
    expect(glowAt(0, 80), lessThan(glowAt(80, 80)));
  });

  test('pill: 32 × 28 in a 40 pt button', () {
    final p = const GlassPillBorder().getOuterPath(
      const Rect.fromLTWH(0, 0, 40, 40),
    );
    final b = p.getBounds();
    expect(b.width, 32);
    expect(b.height, 28);
  });

  testWidgets('a press grows the capsule, the tap still lands, then it settles', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: _glass(Brightness.dark),
        home: Scaffold(body: _bar(onTap: () => taps++)),
      ),
    );
    expect(_transform(tester), isNull);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('a'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final m = _transform(tester)!;
    final w = tester.getSize(find.byKey(const ValueKey('bar'))).width;
    // +1 pt each end
    expect(m.storage[0], closeTo((w + 2) / w, 1e-3));
    await g.up();
    expect(taps, 1);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_transform(tester), isNull);
    // (nothing left running)
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion: no press animation', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: _glass(Brightness.dark),
          home: Scaffold(body: _bar(onTap: () {})),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('a'))),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(_transform(tester), isNull);
    await g.up();
  });

  // GLASS_SHOTS=<file.png> flutter test test/glass_test.dart: the toolbar over a busy
  // backdrop, light and dark, at rest and mid-press, beside a panel.
  final shots = Platform.environment['GLASS_SHOTS'];
  testWidgets('shots', skip: shots == null, (tester) async {
    await tester.runAsync(() async {
      final l = FontLoader('BrambleIcons')
        ..addFont(
          Future.value(
            ByteData.sublistView(
              File('assets/icons/BrambleIcons.ttf').readAsBytesSync(),
            ),
          ),
        );
      await l.load();
    });
    tester.view.physicalSize = const Size(520, 2 * 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget cell(Brightness b) => Theme(
      data: _glass(b),
      child: Builder(
        builder: (context) => SizedBox(
          height: 200,
          child: Stack(
            children: [
              // a sheet of words and colour under the glass
              Positioned.fill(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  child: Wrap(
                    children: [
                      for (var i = 0; i < 40; i++)
                        Container(
                          margin: const EdgeInsets.all(3),
                          width: 20.0 + (i * 37) % 60,
                          height: 14,
                          color: i % 7 == 0
                              ? Colors.red
                              : (i % 5 == 0
                                    ? Colors.blue
                                    : Theme.of(context).colorScheme.onSurface),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: GlassSurface(
                  child: Material(
                    type: MaterialType.transparency,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        spacing: 2,
                        children: [
                          IconButton(onPressed: () {}, icon: const Icon(BrambleIcons.eye)),
                          IconButton(
                            key: ValueKey('press$b'),
                            onPressed: () {},
                            icon: const Icon(BrambleIcons.waves),
                          ),
                          IconButton(
                            isSelected: true,
                            onPressed: () {},
                            icon: const Icon(BrambleIcons.power),
                          ),
                          IconButton(onPressed: null, icon: const Icon(BrambleIcons.eye)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 70,
                left: 260,
                width: 230,
                height: 110,
                child: PanelSurface(
                  fullscreen: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Pads',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: Column(
              children: [cell(Brightness.light), cell(Brightness.dark)],
            ),
          ),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('press${Brightness.dark}'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final ro = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await tester.runAsync(() async {
      final img = await ro.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File(shots!).writeAsBytesSync(png!.buffer.asUint8List());
    });
    await g.up();
    await tester.pump(const Duration(seconds: 1));
  });
}
