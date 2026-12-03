import 'dart:io';
import 'dart:ui' as ui;

import 'package:bilingual_projector/bramble_icons.dart';
import 'package:bilingual_projector/eink.dart';
import 'package:bilingual_projector/themes.dart';
import 'package:bilingual_projector/widgets/hihat_icon.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_drummer.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeDrummer d, {
  ThemeData? theme,
  bool selected = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? buildTheme(themeById(defaultThemeId), Brightness.light),
      home: Scaffold(
        body: Center(
          child: IconButton(
            isSelected: selected,
            onPressed: () {},
            icon: HiHatIcon(drummer: d),
          ),
        ),
      ),
    ),
  );
}

double _lift(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<HiHatPainter>()
    .single
    .lift
    .value;

/// A beat at the fake's 92 BPM.
const _beat = Duration(microseconds: 652174);

void main() {
  testWidgets('closed and still while stopped', (tester) async {
    final d = FakeDrummer();
    await _pump(tester, d);
    d.tick();
    await tester.pump(_beat ~/ 2);
    expect(_lift(tester), 0);
    // (nothing left running)
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('opens between beats and shuts on each beat while playing', (
    tester,
  ) async {
    final d = FakeDrummer()..start();
    await _pump(tester, d);
    await tester.pump();
    d.tick();
    await tester.pump();
    expect(_lift(tester), closeTo(0, 0.02));
    await tester.pump(_beat ~/ 4);
    final quarter = _lift(tester);
    expect(quarter, closeTo(0.5, 0.05));
    await tester.pump(_beat ~/ 4);
    expect(_lift(tester), closeTo(1, 0.02));
    await tester.pump(_beat ~/ 2);
    expect(_lift(tester), closeTo(0, 0.02));
    // The next beat: up again, smoothly (no jump).
    d.tick();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_lift(tester), lessThan(0.02));
    // Stopping closes it and stops the clock.
    d.stop();
    await tester.pump();
    expect(_lift(tester), 0);
    await tester.pump(_beat);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('stopped: closed at rest, held open while hovered', (
    tester,
  ) async {
    final d = FakeDrummer();
    await _pump(tester, d);
    expect(_lift(tester), 0);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1, 1));
    await mouse.moveTo(tester.getCenter(find.byType(HiHatIcon)));
    await tester.pumpAndSettle();
    final open = _lift(tester);
    expect(open, greaterThan(0.6));
    // stays open, no bouncing
    await tester.pump(const Duration(seconds: 2));
    expect(_lift(tester), open);
    expect(tester.binding.hasScheduledFrame, isFalse);
    // off: closes
    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(_lift(tester), 0);
    await mouse.removePointer();
  });

  testWidgets('moves with reduced motion on too (it shows the beat)', (
    tester,
  ) async {
    final d = FakeDrummer()..start();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: IconButton(onPressed: () {}, icon: HiHatIcon(drummer: d)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    d.tick();
    await tester.pump();
    await tester.pump(_beat ~/ 2);
    expect(_lift(tester), greaterThan(0.9));
    d.stop();
    await tester.pump();
  });

  testWidgets('still on e-ink', (tester) async {
    setEink(true);
    final d = FakeDrummer()..start();
    await _pump(
      tester,
      d,
      theme: einkTheme(buildTheme(themeById(defaultThemeId), Brightness.light)),
    );
    d.tick();
    await tester.pump(_beat ~/ 2);
    expect(_lift(tester), 0);
    setEink(false);
  });

  // A strip of frames (HIHAT_SHOTS=<file.png> flutter test …): one beat in
  // eight steps, beside toolbar icons, in a few themes, plain and selected.
  final shots = Platform.environment['HIHAT_SHOTS'];
  testWidgets('frames', skip: shots == null, (tester) async {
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
    tester.view.physicalSize = const Size(14 * 56.0, 6 * 56.0);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rows = [
      ('default', Brightness.light, false),
      ('default', Brightness.light, true),
      ('ocean', Brightness.dark, false),
      ('ocean', Brightness.dark, true),
      ('sunset', Brightness.light, true),
      ('midnight', Brightness.dark, true),
    ];
    final drummers = [
      for (var i = 0; i < rows.length; i++)
        [for (var f = 0; f < 9; f++) FakeDrummer()..start()],
    ];
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('strip'),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              for (var r = 0; r < rows.length; r++)
                Theme(
                  data: buildTheme(themeById(rows[r].$1), rows[r].$2),
                  child: Builder(
                    builder: (context) => Material(
                      color: Theme.of(context).colorScheme.surfaceContainer,
                      child: Row(
                        children: [
                          for (final icon in [
                            BrambleIcons.eye,
                            BrambleIcons.waves,
                            BrambleIcons.power,
                            null,
                          ])
                            SizedBox.square(
                              dimension: 56,
                              child: icon == null
                                  ? null
                                  : IconButton(
                                      isSelected: rows[r].$3,
                                      onPressed: () {},
                                      icon: Icon(icon),
                                    ),
                            ),
                          for (final d in drummers[r])
                            SizedBox.square(
                              dimension: 56,
                              child: IconButton(
                                isSelected: rows[r].$3,
                                onPressed: () {},
                                icon: HiHatIcon(drummer: d),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    // Each column a step later in the beat: tick them in turn.
    for (var f = 0; f < 9; f++) {
      for (final row in drummers) {
        row[8 - f].tick();
      }
      await tester.pump(f < 8 ? _beat ~/ 8 : Duration.zero);
    }
    final ro = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('strip')),
    );
    await tester.runAsync(() async {
      final img = await ro.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File(shots!).writeAsBytesSync(png!.buffer.asUint8List());
    });
    for (final row in drummers) {
      for (final d in row) {
        d.stop();
      }
    }
    await tester.pump();
  });
}
