import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediremind/core/theme/app_theme.dart';
import 'package:mediremind/core/theme/day_part.dart';
import 'package:mediremind/core/widgets/brand_backdrop.dart';

void main() {
  test('the parts of the day match the sections on Today', () {
    DayPart at(int h) => DayPart.of(DateTime(2026, 12, 2, h));
    expect([for (final h in [5, 11]) at(h)], everyElement(DayPart.morning));
    expect([for (final h in [12, 16]) at(h)], everyElement(DayPart.afternoon));
    expect([for (final h in [17, 20]) at(h)], everyElement(DayPart.evening));
    expect([for (final h in [21, 23, 0, 4]) at(h)], everyElement(DayPart.night));
  });

  double contrast(Color a, Color b) {
    final (la, lb) = (a.computeLuminance(), b.computeLuminance());
    return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
  }

  for (final brightness in Brightness.values) {
    for (final part in DayPart.values) {
      testWidgets('header text is readable: ${part.name}, ${brightness.name}', (tester) async {
        // The size of the Today header on a small phone, where the sun is
        // closest to the text, and on a tablet.
        for (final size in const [Size(360, 300), Size(800, 300)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final key = GlobalKey();
          await tester.pumpWidget(MaterialApp(
            theme: brightness == Brightness.light ? AppTheme.light : AppTheme.dark,
            home: RepaintBoundary(
              key: key,
              child: BrandHeaderBackground(part: part, child: const SizedBox.expand()),
            ),
          ));
          await tester.pumpAndSettle();
          final pixels = await tester.runAsync(() async {
            final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await boundary.toImage();
            return image.toByteData(format: ui.ImageByteFormat.rawRgba);
          });

          // Date and greeting on the sky itself, then the progress card.
          // Text stays above the card's bottom padding.
          final cardTop = size.height * 0.40;
          final lastRow = size.height - kBrandSceneHeight - 8 - 22;
          var checked = 0;
          var hard = 0;
          for (var y = 8; y < lastRow; y += 2) {
            for (var x = 16; x < size.width - 16; x += 2) {
              final i = (y * size.width.toInt() + x) * 4;
              final sky = Color.fromARGB(255, pixels!.getUint8(i), pixels.getUint8(i + 1), pixels.getUint8(i + 2));
              // As drawn on Today.
              final onCard = y >= cardTop;
              final ground = onCard ? Color.alphaBlend(AppTheme.onBrandGlass, sky) : sky;
              final text = Color.alphaBlend(Colors.white.withValues(alpha: 0.9), ground);
              checked++;
              if (contrast(text, ground) < 4.5) hard++; // WCAG AA
            }
          }
          // A few pixels may be a star.
          expect(hard / checked, lessThan(0.01), reason: 'at $size');
        }
      });
    }
  }
}
