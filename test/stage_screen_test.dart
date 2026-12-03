import 'package:bilingual_projector/browser.dart';
import 'package:bilingual_projector/projection.dart';
import 'package:bilingual_projector/screens/stage_screen.dart';
import 'package:bilingual_projector/state.dart';
import 'package:bilingual_projector/widgets/chord_sheet.dart';
import 'package:bilingual_projector/widgets/projection_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('stage view on this screen: shows the stage view while the '
      'projector keeps the lyrics, and moves the lyrics on', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KeyValueStore.memory.clear();
    PresenterModel.saveDelay = Duration.zero;
    final m = PresenterModel();
    await m.load();
    m.projection.stageLayout = StageLayout.modern;
    expect(m.slides.length, greaterThanOrEqualTo(3));

    await tester.pumpWidget(MaterialApp(home: StageScreen(model: m)));
    // The stage view, though the projector stays on the lyrics.
    expect(find.text('Up next'), findsOneWidget);
    expect(m.projection.view, ProjectionView.lyrics);
    // The X and blackout, in their own bar above the stage view.
    final x = tester.getRect(find.byTooltip('Leave the stage view'));
    expect(find.byTooltip('Blackout the projector'), findsOneWidget);
    expect(
      x.bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(ProjectorDisplay)).top),
    );

    final start = m.selection.value;
    await tester.tapAt(const Offset(1000, 400));
    await tester.pump();
    expect(m.selection.value, start + 1);
    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    expect(m.selection.value, start);
    // A page-turner pedal too.
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(m.selection.value, start + 1);
    await tester.pumpAndSettle();
  });

  testWidgets('classic stage view on this screen: tap a part to select it, '
      'X to leave', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    KeyValueStore.memory.clear();
    PresenterModel.saveDelay = Duration.zero;
    final m = PresenterModel();
    await m.load();
    m.projection.stageLayout = StageLayout.classic;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => StageScreen.show(context, m),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(StageScreen), findsOneWidget);
    m.selection.value = 0;
    await tester.pump();
    // A tap low on the sheet (a later part) selects that part.
    final sheet = tester.getRect(find.byType(ChordSheet));
    await tester.tapAt(Offset(sheet.center.dx, sheet.top + sheet.height * 0.6));
    await tester.pumpAndSettle();
    expect(m.selection.value, greaterThan(0));
    await tester.tap(find.byTooltip('Leave the stage view'));
    await tester.pumpAndSettle();
    expect(find.byType(StageScreen), findsNothing);
  });
}
