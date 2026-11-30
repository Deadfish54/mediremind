import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// MediRemind's signature backgrounds, drawn in code (no image assets).
///
/// * [BrandHeaderBackground]: the teal hero header. A deep-to-bright teal
///   gradient lit by an "aurora" of mint, cyan and a warm sunrise glow,
///   with fading pulse rings from the top-right corner (a reminder going
///   off), a fine grain, and a flowing wave edge with a lighter mint wave
///   layered underneath.
/// * [AppBackdrop]: the page behind the content. A soft mint, sky and peach
///   gradient with faint flowing contour lines and a paper-like grain.
///
/// Everything is low-contrast and static (painted once, cached by a
/// RepaintBoundary), so text stays legible and scrolling stays smooth.

/// Height of the wave band at the bottom of [BrandHeaderBackground].
const double kBrandWaveHeight = 36;

class BrandHeaderBackground extends StatelessWidget {
  const BrandHeaderBackground({super.key, required this.child});

  /// Header content. It is padded by [kBrandWaveHeight] at the bottom so
  /// nothing sits on the wave.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Stack(
      children: [
        // The lighter mint wave that peeks out below the teal one.
        Positioned.fill(
          child: CustomPaint(painter: _UnderWavePainter(dark: dark)),
        ),
        ClipPath(
          clipper: const _WaveClipper(),
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: brandGradient(scheme)),
            child: Stack(
              children: [
                // Own layer, so the animated mascot on top does not repaint it.
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _HeaderDecorPainter(dark: dark)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: kBrandWaveHeight),
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child, this.color});

  final Widget child;

  /// Base colour; defaults to the theme surface.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PageBackdropPainter(
                base: color ?? scheme.surface,
                dark: scheme.brightness == Brightness.dark,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

// --- Shared helpers ------------------------------------------------------------

/// A soft light blob: a radial gradient with an eased falloff.
void _blob(Canvas canvas, Offset center, double radius, Color color, double alpha) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  final paint = Paint()
    ..shader = RadialGradient(
      colors: [
        color.withValues(alpha: alpha),
        color.withValues(alpha: alpha * 0.45),
        color.withValues(alpha: 0),
      ],
      stops: const [0, 0.45, 1],
    ).createShader(rect);
  canvas.drawCircle(center, radius, paint);
}

/// Fine film grain: deterministic, so it never shimmers between repaints.
void _grain(Canvas canvas, Size size, {required int seed, required double density, required List<Color> colors}) {
  final rng = math.Random(seed);
  final count = (size.width * size.height / density).clamp(0, 6000).toInt();
  for (final color in colors) {
    final points = List.generate(
      count ~/ colors.length,
      (_) => Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
    );
    canvas.drawPoints(
      ui.PointMode.points,
      points,
      Paint()
        ..color = color
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round,
    );
  }
}

// --- Header ----------------------------------------------------------------------

// The two wave curves stay inside the kBrandWaveHeight band: the teal edge
// swings between about base+1 and base+18, the mint one between base+18
// and base+30, so the mint band always shows beneath the teal.

Path _mainWave(Size size) {
  final w = size.width;
  final base = size.height - kBrandWaveHeight;
  return Path()
    ..moveTo(0, 0)
    ..lineTo(w, 0)
    ..lineTo(w, base + 2)
    ..cubicTo(w * 0.72, base + 48, w * 0.38, base - 34, 0, base + 18)
    ..close();
}

Path _underWave(Size size) {
  final w = size.width;
  final base = size.height - kBrandWaveHeight;
  return Path()
    ..moveTo(0, 0)
    ..lineTo(w, 0)
    ..lineTo(w, base + 20)
    ..cubicTo(w * 0.66, base + 50, w * 0.30, base - 6, 0, base + 30)
    ..close();
}

class _WaveClipper extends CustomClipper<Path> {
  const _WaveClipper();

  @override
  Path getClip(Size size) => _mainWave(size);

  @override
  bool shouldReclip(_WaveClipper oldClipper) => false;
}

class _UnderWavePainter extends CustomPainter {
  const _UnderWavePainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // Mint wave, brighter on the left, melting into teal on the right.
    final a = dark ? 0.30 : 0.42;
    canvas.drawPath(
      _underWave(size),
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFF99F6E4).withValues(alpha: a),
            AppTheme.tealLight.withValues(alpha: a * 0.75),
          ],
        ).createShader(Offset.zero & size),
    );
    // Soft shadow under the teal wave, so the header lifts off the page.
    canvas.drawShadow(_mainWave(size), Colors.black.withValues(alpha: dark ? 0.6 : 0.35), 5, false);
  }

  @override
  bool shouldRepaint(_UnderWavePainter old) => old.dark != dark;
}

class _HeaderDecorPainter extends CustomPainter {
  const _HeaderDecorPainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final k = dark ? 0.6 : 1.0; // everything a little quieter at night

    // Aurora: mint from the top-right, cyan from the bottom-left, a pale
    // green bloom in the middle and a warm sunrise glow bottom-right.
    _blob(canvas, Offset(w * 0.88, h * 0.02), w * 0.60, const Color(0xFF5EEAD4), 0.34 * k);
    _blob(canvas, Offset(w * 0.06, h * 0.95), w * 0.55, const Color(0xFF22D3EE), 0.22 * k);
    _blob(canvas, Offset(w * 0.50, h * 0.45), w * 0.38, const Color(0xFFA7F3D0), 0.10 * k);
    _blob(canvas, Offset(w * 1.00, h * 0.98), w * 0.34, const Color(0xFFFBBF24), 0.14 * k);

    // A faint diagonal sheen, like light across glass.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.22, 0.40, 0.58],
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.07 * k),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );

    // Pulse rings radiating from just outside the top-right corner,
    // fading as they travel outwards.
    const origin = Offset(24, -24);
    final center = Offset(w, 0) + origin;
    const rings = [(110.0, 0.11), (168.0, 0.075), (230.0, 0.045)];
    for (final (radius, alpha) in rings) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = Colors.white.withValues(alpha: alpha * k),
      );
    }

    // Fine grain for a printed, premium finish.
    _grain(canvas, size, seed: 11, density: 60, colors: [
      Colors.white.withValues(alpha: 0.06 * k),
      Colors.black.withValues(alpha: 0.05 * k),
    ]);
  }

  @override
  bool shouldRepaint(_HeaderDecorPainter old) => old.dark != dark;
}

// --- Page --------------------------------------------------------------------------

class _PageBackdropPainter extends CustomPainter {
  const _PageBackdropPainter({required this.base, required this.dark});
  final Color base;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = base);

    // Soft mesh of light: mint top-right, sky on the left, peach bottom-right.
    _blob(canvas, Offset(w * 1.00, h * 0.28), w * 0.95, AppTheme.tealLight, dark ? 0.10 : 0.13);
    _blob(canvas, Offset(-w * 0.15, h * 0.60), w * 0.85, const Color(0xFF38BDF8), dark ? 0.05 : 0.07);
    _blob(canvas, Offset(w * 0.90, h * 1.02), w * 0.85, const Color(0xFFFDBA74), dark ? 0.04 : 0.12);

    // Flowing contour lines, like a calm topographic map, in the lower part
    // of the page where they show between and below the cards.
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = (dark ? const Color(0xFF5EEAD4) : AppTheme.teal).withValues(alpha: dark ? 0.06 : 0.07);
    final wavelength = w * 1.15;
    for (var i = 0; i < 8; i++) {
      final y0 = h * (0.34 + i * 0.085);
      final phase = i * 0.55;
      final amp = 14.0 + i * 2.2;
      final path = Path()..moveTo(-10, y0);
      for (var x = -10.0; x <= w + 10; x += 6) {
        final y = y0 +
            amp * math.sin(2 * math.pi * x / wavelength + phase) +
            amp * 0.35 * math.sin(2 * math.pi * x / (wavelength * 0.42) + phase * 1.7);
        path.lineTo(x, y);
      }
      canvas.drawPath(path, line);
    }

    // Paper-like grain.
    _grain(canvas, size, seed: 23, density: 140, colors: [
      (dark ? Colors.white : Colors.black).withValues(alpha: dark ? 0.035 : 0.03),
    ]);
  }

  @override
  bool shouldRepaint(_PageBackdropPainter old) => old.base != base || old.dark != dark;
}
