// A page of the Glass Effect pieces in light and dark, for checking them in the real web
// renderer: flutter build web -t tool/glass_preview_main.dart -o build/glass_preview
import 'package:bilingual_projector/bramble_icons.dart';
import 'package:bilingual_projector/themes.dart';
import 'package:bilingual_projector/widgets/dialog_buttons.dart';
import 'package:bilingual_projector/widgets/glass.dart';
import 'package:flutter/material.dart';

void main() => runApp(const _Preview());

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Column(
      children: [
        Expanded(child: _row(Brightness.light)),
        Expanded(child: _row(Brightness.dark)),
      ],
    ),
  );

  Widget _row(Brightness b) {
    final t = buildTheme(
      themeById(defaultThemeId),
      b,
      style: UiStyle.glass,
      fontFamily: 'Sfera',
    );
    return Theme(
      data: t,
      child: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return Material(
            color: scheme.surfaceContainerLowest,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      SizedBox(
                        width: 220,
                        child: GlassSurface(
                          press: false,
                          tint: 0.72,
                          child: const Material(
                            type: MaterialType.transparency,
                            child: SizedBox(
                              height: 40,
                              child: Row(
                                children: [
                                  SizedBox(width: 10),
                                  Icon(BrambleIcons.magnifyingGlass, size: 20),
                                  SizedBox(width: 8),
                                  Text('Search'),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      GlassSurface(
                        child: Material(
                          type: MaterialType.transparency,
                          child: IconButton(
                            onPressed: () {},
                            icon: const Icon(BrambleIcons.penNib),
                          ),
                        ),
                      ),
                      GlassSurface(
                        child: Material(
                          type: MaterialType.transparency,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              spacing: 2,
                              children: [
                                for (final i in [
                                  BrambleIcons.export,
                                  BrambleIcons.penNib,
                                  BrambleIcons.squaresFour,
                                ])
                                  IconButton(
                                    isSelected: i == BrambleIcons.squaresFour,
                                    onPressed: () {},
                                    icon: Icon(i),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: t.dialogTheme.backgroundColor,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        DialogCancelButton(onPressed: () {}),
                        DialogDoneButton(onPressed: () {}),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
