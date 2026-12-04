import 'dart:io';
import 'dart:ui' as ui;

import 'package:bilingual_projector/bramble_icons.dart';
import 'package:bilingual_projector/drummer/api.dart';
import 'package:bilingual_projector/eink.dart';
import 'package:bilingual_projector/themes.dart';
import 'package:bilingual_projector/widgets/drum_piece_icon.dart';
import 'package:bilingual_projector/widgets/drummer_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_drummer.dart';
import 'padding_check.dart';

/// The panel at its floating size in a window of [window].
Future<FakeDrummer> pumpPanel(
  WidgetTester tester, {
  Size window = const Size(800, 700),
  FakeDrummer? drummer,
  VoidCallback? onClose,
  ThemeData? theme,
  TargetPlatform platform = TargetPlatform.linux,
}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final d = drummer ?? FakeDrummer();
  final t = (theme ?? buildTheme(themeById(defaultThemeId), Brightness.light))
      .copyWith(platform: platform);
  // (menus name no font; in tests that is the box font, so screenshots
  // name Roboto, loaded for them)
  final menuStyle = t.menuButtonTheme.style ?? const ButtonStyle();
  final menus = t.copyWith(
    menuButtonTheme: MenuButtonThemeData(
      style: menuStyle.copyWith(
        textStyle: WidgetStatePropertyAll(
          (menuStyle.textStyle?.resolve({}) ?? const TextStyle()).copyWith(
            fontFamily: 'Roboto',
          ),
        ),
      ),
    ),
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: menus,
        home: Scaffold(
          body: LayoutBuilder(
            builder: (context, box) => Center(
              child: SizedBox(
                key: const ValueKey('panel'),
                // (as the operator screen sizes it)
                width: DrummerPanel.size.width.clamp(0, box.maxWidth - 32),
                height: DrummerPanel.size.height.clamp(0, box.maxHeight - 32),
                child: DrummerPanel(
                  drummer: d,
                  onClose: onClose ?? () {},
                  onFullscreen: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return d;
}

Finder _piece(DrumPiece p) => find.ancestor(
  of: find.byWidgetPredicate((w) => w is DrumPieceIcon && w.piece == p),
  matching: find.byType(InkWell),
);

void main() {
  testWidgets('style and kit pop-ups: groups, no kit names in styles, '
      'the style’s kit marked', (tester) async {
    final d = await pumpPanel(tester);
    expect(find.text('Pop Rock'), findsOneWidget);
    expect(find.text('SoCal'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Style: Pop Rock'));
    await tester.pumpAndSettle();
    expect(find.text('Acoustic'), findsOneWidget);
    expect(find.text('Electronic'), findsOneWidget);
    expect(find.text('Hip Hop'), findsOneWidget);
    // (no kit names in the style list: SoCal only in the field behind)
    expect(find.text('SoCal'), findsOneWidget);
    await tester.tap(find.text('Hip Hop'));
    await tester.pumpAndSettle();
    expect(d.settings.styleId, 'hip-hop');
    // The style picks its kit (none chosen by hand yet).
    expect(d.settings.kitId, '808');
    expect(find.text('808'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Kit: 808'));
    await tester.pumpAndSettle();
    expect(find.text('Style’s kit'), findsOneWidget);
    expect(find.text('After Party'), findsOneWidget);
    await tester.tap(find.text('Bluebird'));
    await tester.pumpAndSettle();
    expect(d.settings.kitId, 'bluebird');
    expect(d.settings.kitChosen, isTrue);
  });

  testWidgets('settings: switch timing, time, snare, the song’s parts', (
    tester,
  ) async {
    final d = await pumpPanel(tester, window: const Size(800, 1000));
    await tester.tap(find.byTooltip('Drummer settings'));
    await tester.pumpAndSettle();
    expect(find.text('On the next beat'), findsOneWidget);
    expect(find.text('Couplet 1'), findsWidgets);
    expect(find.text('Guessed'), findsOneWidget);
    expect(find.text('By its name'), findsNWidgets(4));

    await tester.tap(find.text('On the next beat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('At the phrase end').last);
    await tester.pumpAndSettle();
    expect(d.settings.switchBars, 4);

    // The tag (guessed) part: play it as a bridge.
    await tester.ensureVisible(find.text('Outro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Outro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bridge').last);
    await tester.pumpAndSettle();
    expect(d.settings.sectionOverrides, {4: DrumSection.bridge});
    expect(find.text('Set by you'), findsOneWidget);
    await tester.tap(find.text('Undo my parts'));
    await tester.pumpAndSettle();
    expect(d.settings.sectionOverrides, isEmpty);
  });

  testWidgets('tabs: Groove pad, then the Details sliders', (tester) async {
    final d = await pumpPanel(tester);
    expect(find.byKey(const ValueKey('groove-pad')), findsOneWidget);
    expect(find.text('Loud'), findsOneWidget);
    expect(find.text('Complex'), findsOneWidget);
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('groove-pad')), findsNothing);
    for (final s in ['Loud', 'Busy', 'Fills', 'Swing', 'Ghosts', 'Reverb']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.byType(Slider), findsNWidgets(7)); // (and volume)
    // Reverb is set through update, like the others
    final reverb = tester.getRect(
      find.descendant(
        of: find.ancestor(of: find.text('Reverb'), matching: find.byType(Column)).first,
        matching: find.byType(Slider),
      ),
    );
    await tester.tapAt(Offset(reverb.center.dx, reverb.top + reverb.height * 0.1));
    await tester.pumpAndSettle();
    expect(d.settings.reverb, greaterThan(0.6));
    await tester.tap(find.text('Groove'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('groove-pad')), findsOneWidget);
  });

  testWidgets('dragging on the Groove pad sets complexity and loudness', (
    tester,
  ) async {
    final d = await pumpPanel(tester);
    final pad = tester.getRect(find.byKey(const ValueKey('groove-pad')));
    // Top right: loud and complex.
    final g = await tester.startGesture(pad.center);
    await g.moveTo(pad.topRight + const Offset(-2, 2));
    await g.up();
    await tester.pump();
    expect(d.settings.complexity, greaterThan(0.95));
    expect(d.settings.loudness, greaterThan(0.95));
    // A tap bottom left: soft and simple.
    await tester.tapAt(pad.bottomLeft + const Offset(4, -4));
    await tester.pump();
    expect(d.settings.complexity, lessThan(0.05));
    expect(d.settings.loudness, lessThan(0.05));
  });

  testWidgets('Half time, Normal and Double time on the panel itself', (
    tester,
  ) async {
    final d = await pumpPanel(tester, window: const Size(800, 1000));
    expect(d.settings.timeFeel, DrumTimeFeel.normal);
    await tester.tap(find.text('Half time'));
    await tester.pump();
    expect(d.settings.timeFeel, DrumTimeFeel.half);
    await tester.tap(find.text('Double time'));
    await tester.pump();
    expect(d.settings.timeFeel, DrumTimeFeel.double);
    // (no longer in the settings dialog)
    await tester.tap(find.byTooltip('Drummer settings'));
    await tester.pumpAndSettle();
    expect(find.text('Time'), findsNothing);
  });

  testWidgets('tempo: slower and faster, and back to the song’s', (
    tester,
  ) async {
    final d = await pumpPanel(tester, window: const Size(800, 1000));
    expect(find.byTooltip('Back to the song’s tempo (92 BPM)'), findsNothing);
    await tester.tap(find.byTooltip('Faster'));
    await tester.pump();
    expect(d.bpm, 93);
    expect(find.text('93 BPM'), findsOneWidget);
    await tester.tap(find.byTooltip('Back to the song’s tempo (92 BPM)'));
    await tester.pump();
    expect(d.bpm, 92);
    expect(find.byTooltip('Back to the song’s tempo (92 BPM)'), findsNothing);
  });

  testWidgets('kit pieces mute and unmute', (tester) async {
    final d = await pumpPanel(tester);
    expect(find.byTooltip('Percussion (muted)'), findsOneWidget);
    expect(find.byTooltip('Kick'), findsOneWidget);
    await tester.tap(_piece(DrumPiece.kick));
    await tester.pump();
    expect(d.settings.muted, contains(DrumPiece.kick));
    expect(find.byTooltip('Kick (muted)'), findsOneWidget);
    await tester.tap(_piece(DrumPiece.percussion));
    await tester.pump();
    expect(d.settings.muted, {DrumPiece.kick});
  });

  testWidgets('the parts strip selects a part; status follows', (tester) async {
    final d = await pumpPanel(tester);
    expect(find.text('Ready: tap a part to start'), findsOneWidget);
    expect(find.textContaining('Saved with'), findsNothing);
    await tester.tap(find.text('Couplet 1'));
    await tester.pump();
    expect(d.selected, [1]);
    expect(find.text('Playing the verse groove'), findsOneWidget);
    // (the strip scrolls to the part playing)
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chorus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chorus'));
    await tester.pump();
    expect(d.selected, [1, 2]);
    expect(find.text('Fill, then chorus on the next bar'), findsOneWidget);
    d.show(state: DrummerState.windingDown, bars: 2);
    await tester.pump();
    expect(find.text('Winding down, stops in 2 bars'), findsOneWidget);
  });

  testWidgets('chips: Fill now, Crash on entry, Count-in; volume', (
    tester,
  ) async {
    final d = await pumpPanel(tester);
    // (no fill while stopped)
    await tester.tap(find.text('Fill now'));
    expect(d.fills, 0);
    d.start();
    await tester.pump();
    await tester.tap(find.text('Fill now'));
    expect(d.fills, 1);
    await tester.tap(find.text('Crash on entry'));
    await tester.tap(find.text('Count-in'));
    expect(d.settings.crashOnEntry, isFalse);
    expect(d.settings.countIn, isTrue);
    expect(find.text('92 BPM'), findsOneWidget);
  });

  testWidgets('power starts and stops; closing keeps it playing', (
    tester,
  ) async {
    var closed = false;
    final d = await pumpPanel(tester, onClose: () => closed = true);
    await tester.tap(find.byTooltip('Start the drummer'));
    await tester.pump();
    expect(d.playing, isTrue);
    await tester.tap(find.byTooltip('Close drummer (keeps playing)'));
    await tester.pump();
    expect(closed, isTrue);
    expect(d.playing, isTrue);
    await tester.tap(find.byTooltip('Stop the drummer'));
    await tester.pump();
    expect(d.playing, isFalse);
  });

  testWidgets('beats pulse the pad while playing (no errors, settles)', (
    tester,
  ) async {
    final d = await pumpPanel(tester);
    d.start();
    for (var i = 0; i < 6; i++) {
      d.tick();
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(d.bar, 1);
  });

  testWidgets('fits a Fold cover screen and never grows on a tablet', (
    tester,
  ) async {
    // (the cover screen's window: 344 wide)
    await pumpPanel(tester, window: const Size(344, 740));
    expect(tester.takeException(), isNull);
    var r = tester.getRect(find.byKey(const ValueKey('panel')));
    // (the Pads panel's width, less the window's margins: 344 − 2 × 16)
    expect(r.width, 312);
    expect(r.left, greaterThanOrEqualTo(16));
    // A short window: scales down inside, nothing overflows.
    await pumpPanel(tester, window: const Size(344, 420));
    expect(tester.takeException(), isNull);
    // A tablet: still its own size.
    await pumpPanel(tester, window: const Size(1280, 1000));
    r = tester.getRect(find.byKey(const ValueKey('panel')));
    expect(r.size, DrummerPanel.size);
  });

  for (final platform in [TargetPlatform.linux, TargetPlatform.android]) {
    testWidgets('even padding: title bar and inside ($platform)', (
      tester,
    ) async {
      await pumpPanel(tester, platform: platform);
      final frame = find.byKey(const ValueKey('panel'));
      final close = find.widgetWithIcon(IconButton, BrambleIcons.x);
      // The grip, the close button's circle: as far from the top as from
      // the sides.
      expectEvenPadding(
        tester,
        frame: frame,
        left: find.byIcon(BrambleIcons.dotsSixVertical),
        top: close,
        right: close,
        reason: 'title bar',
      );
      // The inside: the Style field and the settings button.
      final g = paddingGaps(
        tester,
        frame: frame,
        left: find.bySemanticsLabel('Style: Pop Rock'),
        top: close,
        right: find.widgetWithIcon(IconButton, BrambleIcons.slidersHorizontal),
      );
      expect(g.left, closeTo(g.top, 0.5), reason: '$g');
      expect(g.right, closeTo(g.top, 0.5), reason: '$g');
    });
  }

  testWidgets('e-ink: square, flat, works', (tester) async {
    setEink(true);
    final base = buildTheme(themeById(defaultThemeId), Brightness.light);
    final d = await pumpPanel(tester, theme: einkTheme(base));
    await tester.tap(find.text('Couplet 1'));
    await tester.tap(find.bySemanticsLabel('Style: Pop Rock'));
    await tester.pumpAndSettle();
    // (the list is long: scroll to it)
    await tester.ensureVisible(find.text('Trap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trap'));
    await tester.pumpAndSettle();
    expect(d.settings.styleId, 'trap');
    await tester.tap(find.byTooltip('Drummer settings'));
    await tester.pumpAndSettle();
    expect(find.text('Automatic'), findsOneWidget);
    setEink(false);
  });

  // Screenshots of every theme (DRUM_SHOTS=<folder> flutter test …).
  final shots = Platform.environment['DRUM_SHOTS'];
  testWidgets('screenshots', skip: shots == null, (tester) async {
    await _loadFonts(tester);
    // (real shadows, not the test's flat stand-in)
    debugDisableShadows = false;
    Directory(shots!).createSync(recursive: true);
    for (final dark in [false, true]) {
      await _sheet(tester, '$shots/themes-${dark ? 'dark' : 'light'}.png', [
        for (final t in appThemes)
          _Cell(
            t.name,
            buildTheme(t, dark ? Brightness.dark : Brightness.light),
          ),
      ]);
    }
    await _sheet(tester, '$shots/states.png', [
      _Cell(
        'OLED',
        buildTheme(themeById(defaultThemeId), Brightness.dark, oled: true),
        state: 'playing',
      ),
      _Cell(
        'OLED Midnight',
        buildTheme(themeById('midnight'), Brightness.dark, oled: true),
        state: 'queued',
      ),
      _Cell(
        'Adwaita',
        buildTheme(
          themeById(defaultThemeId),
          Brightness.light,
          style: UiStyle.adwaita,
        ),
        state: 'winding',
      ),
      _Cell(
        'Breeze dark',
        buildTheme(
          themeById(defaultThemeId),
          Brightness.dark,
          style: UiStyle.breeze,
        ),
        state: 'details',
      ),
      _Cell(
        'Yaru',
        buildTheme(
          themeById(defaultThemeId),
          Brightness.light,
          style: UiStyle.yaru,
        ),
        state: 'stopped',
      ),
    ]);
    setEink(true);
    await _sheet(tester, '$shots/eink.png', [
      _Cell(
        'E-ink',
        einkTheme(buildTheme(themeById(defaultThemeId), Brightness.light)),
        state: 'playing',
      ),
      _Cell(
        'E-ink details',
        einkTheme(buildTheme(themeById(defaultThemeId), Brightness.light)),
        state: 'details',
      ),
    ]);
    setEink(false);
    // The pop-up and the settings, over the panel.
    for (final (name, open) in [
      ('style-menu', 'Style: Pop Rock'),
      ('kit-menu', 'Kit: SoCal'),
      ('settings', 'Drummer settings'),
    ]) {
      final d = FakeDrummer()..show(state: DrummerState.playing, playing: 1);
      await pumpPanel(tester, window: const Size(420, 660), drummer: d);
      if (open.contains(':')) {
        await tester.tap(find.bySemanticsLabel(open));
      } else {
        await tester.tap(find.byTooltip(open));
      }
      await tester.pumpAndSettle();
      await _save(
        tester,
        find.byKey(const ValueKey('root')),
        '$shots/$name.png',
      );
    }
    debugDisableShadows = true;
  });
}

class _Cell {
  final String name;
  final ThemeData theme;
  final String state;
  const _Cell(this.name, this.theme, {this.state = 'playing'});
}

FakeDrummer _drummerFor(String state) {
  final d = FakeDrummer();
  switch (state) {
    case 'playing' || 'details':
      d.show(state: DrummerState.playing, playing: 1, beat: 2, bar: 1);
    case 'queued':
      d.show(
        state: DrummerState.playing,
        playing: 1,
        queued: 2,
        bars: 1,
        beat: 3,
        bar: 3,
      );
    case 'winding':
      d.show(state: DrummerState.windingDown, playing: 2, bars: 2, beat: 1);
  }
  return d;
}

/// Panels side by side, each in its theme and on its background, with the
/// theme's name over it.
Future<void> _sheet(WidgetTester tester, String path, List<_Cell> cells) async {
  const cell = Size(396, 624);
  final cols = cells.length < 7 ? cells.length : 7;
  final rows = (cells.length / cols).ceil();
  tester.view.physicalSize = Size(cell.width * cols, cell.height * rows);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(
        key: const ValueKey('sheet'),
        child: Wrap(
          children: [
            for (final c in cells)
              Theme(
                data: c.theme,
                child: Builder(
                  builder: (context) => Material(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: SizedBox.fromSize(
                      size: cell,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(
                              c.name,
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ),
                          SizedBox.fromSize(
                            size: DrummerPanel.size,
                            child: DrummerPanel(
                              key: ValueKey(c.name),
                              drummer: _drummerFor(c.state),
                              onClose: () {},
                              onFullscreen: () {},
                            ),
                          ),
                        ],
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
  await tester.pumpAndSettle();
  for (final c in cells.where((c) => c.state == 'details')) {
    await tester.tap(
      find.descendant(
        of: find.byKey(ValueKey(c.name)),
        matching: find.text('Details'),
      ),
    );
  }
  await tester.pumpAndSettle();
  await _save(tester, find.byKey(const ValueKey('sheet')), path);
}

Future<void> _save(WidgetTester tester, Finder f, String path) async {
  final ro = tester.renderObject(f);
  final boundary = ro is RenderRepaintBoundary
      ? ro
      : tester.renderObject<RenderRepaintBoundary>(
          find.descendant(of: f, matching: find.byType(RepaintBoundary)).first,
        );
  await tester.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _loadFonts(WidgetTester tester) async {
  await tester.runAsync(() async {
    Future<void> load(String family, List<String> files) async {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(
          Future.value(ByteData.sublistView(File(f).readAsBytesSync())),
        );
      }
      await l.load();
    }

    await load('BrambleIcons', ['assets/icons/BrambleIcons.ttf']);
    // (and as the tester's fallback, for styles that name no family)
    for (final family in ['Roboto', 'FlutterTest']) {
      await load(family, [
        for (final w in ['Regular', 'Medium', 'Bold'])
          '${Platform.environment['HOME']}/development/flutter/bin/cache/artifacts/material_fonts/Roboto-$w.ttf',
      ]);
    }
    for (final family in [
      'Cantarell',
      'Ubuntu',
      'Noto Sans',
      'Inter',
      'Sfera',
    ]) {
      final files = Directory('assets/fonts')
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where(
            (p) =>
                p.toLowerCase().contains(
                  family.toLowerCase().replaceAll(' ', ''),
                ) &&
                p.endsWith('.ttf') &&
                !p.contains('Italic'),
          )
          .toList();
      if (files.isNotEmpty) await load(family, files);
    }
  });

  test('narrow screens: the panel gets shorter as its inside scales down', () {
    expect(DrummerPanel.heightFor(DrummerPanel.size.width), DrummerPanel.size.height);
    expect(DrummerPanel.heightFor(500), DrummerPanel.size.height);
    final w = DrummerPanel.size.width * 0.8;
    final body = DrummerPanel.bodySize;
    final k = (w - (DrummerPanel.size.width - body.width)) / body.width;
    // (header and margins stay; the inside's height shrinks as its width)
    expect(
      DrummerPanel.heightFor(w),
      closeTo(DrummerPanel.size.height - body.height + body.height * k, 1e-9),
    );
    expect(DrummerPanel.heightFor(w), lessThan(DrummerPanel.size.height));
  });
}
