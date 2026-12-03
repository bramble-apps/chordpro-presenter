import 'package:bilingual_projector/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ui_test.dart' show pumpApp;

void main() {
  testWidgets('UI size: everything twice as big at 200 %, taps still land', (
    tester,
  ) async {
    final model = await pumpApp(tester);
    // (big enough that 200 % still lays out as a desktop window)
    tester.view.physicalSize = const Size(2800, 1800);
    await tester.pumpAndSettle();
    final menu = tester.getRect(find.byTooltip('Menu').first);
    model.updateSettings((s) => s.uiScale = 2);
    await tester.pumpAndSettle();
    final big = tester.getRect(find.byTooltip('Menu').first);
    expect(big.width, closeTo(menu.width * 2, 0.5));
    expect(big.height, closeTo(menu.height * 2, 0.5));
    // a tap where it's drawn reaches the button
    await tester.tap(find.byTooltip('Hide sidebar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show sidebar'), findsOneWidget);
    // half size
    await tester.tap(find.byTooltip('Show sidebar'));
    model.updateSettings((s) => s.uiScale = 0.5);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byTooltip('Menu').first).width,
      closeTo(menu.width / 2, 0.5),
    );
    model.updateSettings((s) => s.uiScale = 1);
    await tester.pumpAndSettle();
  });

  test('saved, and kept within 50–300 %', () {
    final s = AppSettings()..uiScale = 1.5;
    expect((AppSettings()..updateFrom(s.toJson())).uiScale, 1.5);
    expect((AppSettings()..updateFrom({'uiScale': 9})).uiScale, 3);
    expect((AppSettings()..updateFrom({'uiScale': 0.1})).uiScale, 0.5);
  });
}
