import 'package:bilingual_projector/themes.dart';
import 'package:bilingual_projector/widgets/dialog_buttons.dart';
import 'package:bilingual_projector/widgets/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Every dialog's ✓ is the theme's accent, its ✕ the neutral tint: the
  // same in every style and colour theme, light and dark.
  for (final style in UiStyle.values.where((s) => s != UiStyle.glass)) {
    testWidgets('✓ accent, ✕ neutral (${style.name})', (tester) async {
      for (final t in appThemes) {
        for (final b in Brightness.values) {
          final theme = buildTheme(t, b, style: style);
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Row(
                  children: [
                    DialogCancelButton(onPressed: () {}),
                    DialogDoneButton(onPressed: () {}),
                  ],
                ),
              ),
            ),
          );
          // (past the theme change's fade)
          await tester.pumpAndSettle();
          Color fillOf(Type t) => tester
              .widget<Material>(
                find
                    .descendant(
                      of: find.byType(t),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .color!;
          final scheme = theme.colorScheme;
          final why = '${t.id} ${b.name}';
          expect(fillOf(DialogDoneButton), scheme.primary, reason: why);
          expect(
            fillOf(DialogCancelButton),
            scheme.surfaceContainerHighest,
            reason: why,
          );
        }
      }
    });
  }

  // Glass Effect: Apple's round glass buttons, ✓ prominent (the accent glass,
  // a white check), ✕ plain glass.
  testWidgets('glass: round ✕ of plain glass, ✓ of the accent', (tester) async {
    for (final b in Brightness.values) {
      final theme = buildTheme(
        themeById(defaultThemeId),
        b,
        style: UiStyle.glass,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Row(
              children: [
                DialogCancelButton(onPressed: () {}),
                DialogDoneButton(onPressed: () {}),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      GlassSurface glassOf(Type t) => tester.widget<GlassSurface>(
        find.descendant(of: find.byType(t), matching: find.byType(GlassSurface)),
      );
      expect(glassOf(DialogDoneButton).color, theme.colorScheme.primary);
      expect(glassOf(DialogCancelButton).color, isNull);
      final size = tester.getSize(find.byType(DialogDoneButton));
      expect(size.width, size.height, reason: 'round');
      final check = tester.widget<Icon>(
        find.descendant(
          of: find.byType(DialogDoneButton),
          matching: find.byType(Icon),
        ),
      );
      final colour = IconTheme.of(
        tester.element(find.byWidget(check)),
      ).color;
      expect(colour, theme.colorScheme.onPrimary);
    }
  });
}
