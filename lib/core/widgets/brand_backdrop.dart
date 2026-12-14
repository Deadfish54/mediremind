import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/day_part.dart';

/// MediRemind's signature backgrounds, drawn in code (no image assets).
/// Both follow the day: sunrise, bright afternoon, sunset and a starry night.
///
/// * [BrandHeaderBackground]: a little landscape. The sky, with the sun or
///   the moon rising behind rolling hills, above a flowing wave edge with a
///   lighter wave layered underneath.
/// * [AppBackdrop]: the page behind the content. A soft gradient in the same
///   mood, with layered waves at the bottom and a faint pattern of capsules,
///   leaves, hearts and drops.
///
/// Everything is static (painted once, cached by a RepaintBoundary) and kept
/// quiet where text sits, so it stays legible and scrolling stays smooth.

/// Height of the landscape at the bottom of [BrandHeaderBackground].
const double kBrandSceneHeight = 72;

/// The part of it taken by the wave edge.
const double _waveHeight = 36;

class BrandHeaderBackground extends StatelessWidget {
  const BrandHeaderBackground({super.key, required this.child, this.part});

  /// Header content. It is padded by [kBrandSceneHeight] at the bottom so
  /// nothing sits on the hills.
  final Widget child;

  /// Defaults to the current part of the day.
  final DayPart? part;

  @override
  Widget build(BuildContext context) {
    final scene = part ?? DayPart.of(DateTime.now());
    final brightness = Theme.of(context).brightness;
    final palette = DayPalette.of(scene, brightness);
    return Stack(
      children: [
        // The lighter wave that peeks out below the landscape.
        Positioned.fill(
          child: CustomPaint(
            painter: _UnderWavePainter(palette: palette, dark: brightness == Brightness.dark),
          ),
        ),
        ClipPath(
          clipper: const _WaveClipper(),
          child: Stack(
            children: [
              // Own layer, so the animated mascot on top does not repaint it.
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _LandscapePainter(part: scene, palette: palette),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: kBrandSceneHeight),
                child: child,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child, this.part});

  final Widget child;

  /// Defaults to the current part of the day.
  final DayPart? part;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PagePainter(
                palette: DayPalette.of(part ?? DayPart.of(DateTime.now()), brightness),
                dark: brightness == Brightness.dark,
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
void _grain(Canvas canvas, Size size, {required int seed, required double density, required Color color}) {
  final rng = math.Random(seed);
  final count = (size.width * size.height / density).clamp(0, 5000).toInt();
  final points = List.generate(
    count,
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

// --- Header ----------------------------------------------------------------------

// The two wave curves stay inside the _waveHeight band: the main edge swings
// between about base+1 and base+18, the light one between base+18 and
// base+30, so the light band always shows beneath.

Path _mainWave(Size size) {
  final w = size.width;
  final base = size.height - _waveHeight;
  return Path()
    ..moveTo(0, 0)
    ..lineTo(w, 0)
    ..lineTo(w, base + 2)
    ..cubicTo(w * 0.72, base + 48, w * 0.38, base - 34, 0, base + 18)
    ..close();
}

Path _underWave(Size size) {
  final w = size.width;
  final base = size.height - _waveHeight;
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
  const _UnderWavePainter({required this.palette, required this.dark});
  final DayPalette palette;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      _underWave(size),
      Paint()..color = palette.wave.withValues(alpha: dark ? 0.45 : 0.75),
    );
    // Soft shadow under the main wave, so the header lifts off the page.
    canvas.drawShadow(_mainWave(size), Colors.black.withValues(alpha: dark ? 0.6 : 0.3), 5, false);
  }

  @override
  bool shouldRepaint(_UnderWavePainter old) => old.palette != palette || old.dark != dark;
}

class _LandscapePainter extends CustomPainter {
  const _LandscapePainter({required this.part, required this.palette});
  final DayPart part;
  final DayPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizon = h - kBrandSceneHeight + 4;
    canvas.clipRect(Offset.zero & size);

    // Sky.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, horizon),
          palette.sky,
          const [0, 0.55, 1],
        ),
    );

    // A breath of light in the top-right corner, away from the text.
    _blob(canvas, Offset(w * 1.02, 0), w * 0.5, Colors.white, part == DayPart.night ? 0.05 : 0.07);

    if (part == DayPart.night) {
      _stars(canvas, w, horizon);
    } else {
      _clouds(canvas, w, h);
    }

    // The sun or the moon, low on the right, with its light on the horizon.
    final r = (w * 0.075).clamp(26.0, 44.0);
    final body = Offset(w * 0.80, horizon + 4);
    _blob(canvas, body, math.min(w * 0.40, 200), palette.glow, part == DayPart.night ? 0.16 : 0.26);
    _blob(canvas, body, r * 1.7, palette.body, 0.22);
    if (part == DayPart.night) {
      _moon(canvas, body, r * 0.9);
    } else {
      canvas.drawCircle(body, r, Paint()..color = palette.body);
    }

    if (part == DayPart.morning || part == DayPart.evening) {
      _birds(canvas, Offset(w * 0.56, horizon - 4));
    }

    _hills(canvas, size);

    _grain(canvas, size, seed: 11, density: 90, color: Colors.white.withValues(alpha: 0.04));
  }

  void _stars(Canvas canvas, double w, double horizon) {
    final rng = math.Random(7);
    for (var i = 0; i < 60; i++) {
      final x = rng.nextDouble();
      final y = rng.nextDouble() * 0.42;
      final bright = rng.nextDouble();
      // Keep clear of the greeting; a stray dot looks like punctuation.
      if (x < 0.64 && y > 0.13) continue;
      final at = Offset(x * w, y * horizon);
      canvas.drawCircle(
        at,
        0.6 + bright * 0.9,
        Paint()..color = Colors.white.withValues(alpha: 0.25 + bright * 0.5),
      );
    }
    // A few that twinkle, kept to the right of the greeting.
    for (final (dx, dy, s) in [(0.70, 0.12, 5.0), (0.63, 0.30, 3.5), (0.96, 0.34, 4.0)]) {
      final c = Offset(w * dx, horizon * dy);
      final path = Path();
      for (var i = 0; i < 8; i++) {
        final p = c + Offset.fromDirection(i * math.pi / 4, i.isEven ? s : s * 0.28);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path..close(), Paint()..color = Colors.white.withValues(alpha: 0.85));
    }
  }

  void _moon(Canvas canvas, Offset c, double r) {
    final full = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    canvas.drawPath(full, Paint()..color = palette.body);
    // Two shallow craters.
    final shade = Paint()..color = Colors.black.withValues(alpha: 0.10);
    canvas.drawCircle(c + Offset(-r * 0.30, -r * 0.35), r * 0.20, shade);
    canvas.drawCircle(c + Offset(r * 0.34, -r * 0.10), r * 0.13, shade);
  }

  void _clouds(Canvas canvas, double w, double h) {
    void cloud(Offset at, double s, double alpha) {
      final path = Path()
        ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(at.dx, at.dy, 86 * s, 18 * s),
          Radius.circular(9 * s),
        ));
      Path add(Path p, double dx, double dy, double r) => Path.combine(
            PathOperation.union,
            p,
            Path()..addOval(Rect.fromCircle(center: at + Offset(dx, dy) * s, radius: r * s)),
          );
      final shape = add(add(add(path, 26, 4, 14), 48, 0, 18), 66, 7, 11);
      canvas.drawPath(shape, Paint()..color = Colors.white.withValues(alpha: alpha));
    }

    final k = part == DayPart.evening ? 0.8 : 1.0;
    cloud(Offset(w * 0.60, h * 0.07), 0.9, 0.10 * k);
    cloud(Offset(w * 0.86, h * 0.34), 1.0, 0.09 * k);
    cloud(Offset(w * -0.06, h * 0.36), 0.8, 0.06 * k);
    if (part == DayPart.afternoon) cloud(Offset(w * 0.40, h * 0.30), 0.6, 0.07);
  }

  void _birds(Canvas canvas, Offset at) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.75);
    for (final (dx, dy, s) in [(0.0, 0.0, 5.0), (17.0, -5.0, 4.0), (-15.0, 5.0, 3.5)]) {
      final c = at + Offset(dx, dy);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - s, c.dy - s * 0.35)
          ..quadraticBezierTo(c.dx - s * 0.4, c.dy - s * 0.75, c.dx, c.dy)
          ..quadraticBezierTo(c.dx + s * 0.4, c.dy - s * 0.75, c.dx + s, c.dy - s * 0.35),
        paint,
      );
    }
  }

  /// The height of hill [i] (0 far … 2 near) at [x].
  double _hillY(int i, double x, Size size) {
    final w = size.width;
    final t = x / w * 2 * math.pi;
    final top = size.height - kBrandSceneHeight;
    return switch (i) {
      0 => top + 18 + 10 * math.sin(t * 0.95 + 0.6) + 4 * math.sin(t * 2.3),
      1 => top + 30 + 9 * math.sin(t * 0.8 + 3.2) + 3 * math.sin(t * 2.1 + 1),
      _ => top + 42 + 8 * math.sin(t * 0.9 + 1.4) + 2 * math.sin(t * 2.6 + 2),
    };
  }

  void _hills(Canvas canvas, Size size) {
    for (final (i, color) in palette.hills.indexed) {
      final path = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width + 6; x += 6) {
        path.lineTo(x, _hillY(i, x, size));
      }
      path
        ..lineTo(size.width + 6, size.height)
        ..close();
      final top = size.height - kBrandSceneHeight;
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, top),
            Offset(0, size.height),
            [Color.lerp(color, palette.glow, 0.16)!, color],
          ),
      );
      if (i == 1) _trees(canvas, size);
    }
  }

  void _trees(Canvas canvas, Size size) {
    final leaf = Paint()..color = palette.hills[2];
    final trunk = Paint()
      ..color = palette.hills[2]
      ..strokeWidth = 1.6;
    for (final (dx, s) in [(0.10, 7.0), (0.145, 9.5), (0.20, 6.0), (0.47, 6.5), (0.505, 8.0)]) {
      final x = size.width * dx;
      final y = _hillY(1, x, size) + 2;
      canvas
        ..drawLine(Offset(x, y), Offset(x, y - s * 1.2), trunk)
        ..drawOval(
          Rect.fromCenter(center: Offset(x, y - s * 1.7), width: s * 1.35, height: s * 1.9),
          leaf,
        );
    }
  }

  @override
  bool shouldRepaint(_LandscapePainter old) => old.part != part || old.palette != palette;
}

// --- Page --------------------------------------------------------------------------

class _PagePainter extends CustomPainter {
  const _PagePainter({required this.palette, required this.dark});
  final DayPalette palette;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), palette.page, const [0, 0.5, 1]),
    );

    // Soft pools of light.
    final k = dark ? 0.45 : 1.0;
    _blob(canvas, Offset(w * 1.05, h * 0.30), w * 0.8, palette.wave, 0.30 * k);
    _blob(canvas, Offset(-w * 0.15, h * 0.58), w * 0.7, palette.accent, 0.08 * k);
    _blob(canvas, Offset(w * 0.75, h * 0.95), w * 0.7, palette.glow, 0.16 * k);

    _motifs(canvas, size);

    // Layered waves along the bottom.
    for (final (i, alpha) in [0.26, 0.32, 0.38].indexed) {
      final y0 = h - 128 + i * 38.0;
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w + 8; x += 8) {
        final t = x / w * 2 * math.pi;
        path.lineTo(x, y0 + 16 * math.sin(t * 0.8 + i * 1.9) + 5 * math.sin(t * 1.9 + i));
      }
      path
        ..lineTo(w + 8, h)
        ..close();
      canvas.drawPath(path, Paint()..color = palette.wave.withValues(alpha: alpha * k));
    }

    _grain(
      canvas,
      size,
      seed: 23,
      density: 160,
      color: (dark ? Colors.white : Colors.black).withValues(alpha: 0.025),
    );
  }

  /// Faint line drawings on a loose grid: capsule, leaf, heart, drop, plus.
  void _motifs(Canvas canvas, Size size) {
    const cell = 92.0;
    final rng = math.Random(5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = palette.accent.withValues(alpha: dark ? 0.07 : 0.085);

    var kind = 0;
    for (var row = 0; row * cell < size.height; row++) {
      for (var col = 0; col * cell - cell / 2 < size.width; col++) {
        final at = Offset(
          (col + (row.isEven ? 0.5 : 0.0)) * cell + (rng.nextDouble() - 0.5) * 26,
          (row + 0.5) * cell + (rng.nextDouble() - 0.5) * 26,
        );
        final angle = (rng.nextDouble() - 0.5) * 1.6;
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(angle);
        _motif(canvas, kind++ % 5, paint);
        canvas.restore();
      }
      kind += 2; // so columns do not line up
    }
  }

  static void _motif(Canvas canvas, int kind, Paint paint) {
    switch (kind) {
      case 0: // capsule
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: 30, height: 13),
              const Radius.circular(6.5),
            ),
            paint,
          )
          ..drawLine(const Offset(0, -6.5), const Offset(0, 6.5), paint);
      case 1: // leaf
        canvas.drawPath(
          Path()
            ..moveTo(-12, 9)
            ..quadraticBezierTo(-12, -9, 12, -10)
            ..quadraticBezierTo(12, 9, -12, 9)
            ..moveTo(-12, 9)
            ..quadraticBezierTo(-2, 2, 5, -4),
          paint,
        );
      case 2: // heart
        canvas.drawPath(
          Path()
            ..moveTo(0, 9)
            ..cubicTo(-16, -2, -9, -13, 0, -5)
            ..cubicTo(9, -13, 16, -2, 0, 9),
          paint,
        );
      case 3: // drop
        canvas.drawPath(
          Path()
            ..moveTo(0, -11)
            ..cubicTo(5, -4, 8, 0, 8, 4)
            ..arcToPoint(const Offset(-8, 4), radius: const Radius.circular(8))
            ..cubicTo(-8, 0, -5, -4, 0, -11),
          paint,
        );
      default: // plus
        canvas
          ..drawLine(const Offset(-7, 0), const Offset(7, 0), paint)
          ..drawLine(const Offset(0, -7), const Offset(0, 7), paint);
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) => old.palette != palette || old.dark != dark;
}
