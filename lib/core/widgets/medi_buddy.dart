import 'dart:math' as math;

import 'package:flutter/material.dart';

/// How Medi feels. Each mood has its own face and animation.
enum BuddyMood {
  /// Friendly idle: bobs and waves hello.
  waving,

  /// All doses done: bounces and smiles wide.
  happy,

  /// A dose was missed: worried brows, small sway.
  worried,

  /// Night with nothing left: eyes closed, slow breathing, "z".
  sleepy,
}

/// Medi, MediRemind's mascot: a little capsule with a face, drawn in code
/// (no image assets) and animated. Respects the system "reduce motion"
/// setting by showing a still pose.
class MediBuddy extends StatefulWidget {
  const MediBuddy({super.key, this.mood = BuddyMood.waving, this.size = 96});

  final BuddyMood mood;
  final double size;

  @override
  State<MediBuddy> createState() => _MediBuddyState();
}

class _MediBuddyState extends State<MediBuddy> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _c.stop();
      _c.value = 0.25;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return ExcludeSemantics(
      child: SizedBox(
        width: s,
        height: s,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final wave = math.sin(t * 2 * math.pi);

            double dy = 0;
            double angle = 0;
            double squash = 1;
            switch (widget.mood) {
              case BuddyMood.waving:
                dy = wave * s * 0.025;
              case BuddyMood.happy:
                final hop = (math.sin(t * 4 * math.pi)).abs();
                dy = -hop * s * 0.08;
                squash = 1 - (1 - hop) * 0.05;
              case BuddyMood.worried:
                angle = wave * 0.05;
              case BuddyMood.sleepy:
                squash = 1 + wave * 0.02;
            }

            // Blink briefly once per loop (never while sleepy: eyes are closed).
            final blinking = t > 0.90 && t < 0.94;

            return Transform.translate(
              offset: Offset(0, dy),
              child: Transform.rotate(
                angle: angle,
                child: Transform.scale(
                  scaleX: 1 / squash,
                  scaleY: squash,
                  alignment: Alignment.bottomCenter,
                  child: CustomPaint(
                    size: Size.square(s),
                    painter: _BuddyPainter(
                      mood: widget.mood,
                      blinking: blinking,
                      armSwing: widget.mood == BuddyMood.waving
                          ? math.sin(t * 4 * math.pi)
                          : widget.mood == BuddyMood.happy
                              ? 1
                              : 0,
                      zPhase: t,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BuddyPainter extends CustomPainter {
  _BuddyPainter({
    required this.mood,
    required this.blinking,
    required this.armSwing,
    required this.zPhase,
  });

  final BuddyMood mood;
  final bool blinking;
  final double armSwing; // -1..1
  final double zPhase; // 0..1

  static const _cap = Color(0xFF14B8A6); // teal top half
  static const _capDark = Color(0xFF0F766E);
  static const _body = Color(0xFFFFF7EC); // cream bottom half
  static const _ink = Color(0xFF173B37);
  static const _cheek = Color(0xFFF7A1B5);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s / 2;
    final bodyW = s * 0.56;
    final bodyH = s * 0.80;
    final top = s * 0.10;
    final left = cx - bodyW / 2;
    final right = cx + bodyW / 2;
    final bodyRect = Rect.fromLTWH(left, top, bodyW, bodyH);
    final body = RRect.fromRectAndRadius(bodyRect, Radius.circular(bodyW / 2));
    final stroke = s * 0.032;

    final ink = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    // Soft shadow on the ground.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, top + bodyH + s * 0.05), width: bodyW * 0.9, height: s * 0.06),
      Paint()..color = Colors.black.withValues(alpha: 0.10),
    );

    // Arms (drawn first so the body overlaps their roots).
    final armY = top + bodyH * 0.62;
    final armLen = s * 0.13;
    // Left arm rests down-and-out.
    canvas.drawLine(
      Offset(left + stroke, armY),
      Offset(left - armLen * 0.75, armY + armLen * 0.55),
      ink,
    );
    // Right arm: waves (or cheers when happy).
    final raise = mood == BuddyMood.happy ? -1.1 : -0.55 + armSwing * 0.45;
    canvas.drawLine(
      Offset(right - stroke, armY),
      Offset(right + armLen * math.cos(raise), armY + armLen * math.sin(raise) * 1.4),
      ink,
    );
    if (mood == BuddyMood.happy) {
      // Left arm cheers too.
      canvas.drawLine(
        Offset(left + stroke, armY),
        Offset(left - armLen * math.cos(raise), armY + armLen * math.sin(raise) * 1.4),
        ink,
      );
    }

    // Body: cream base, teal cap on top half, glossy highlight.
    canvas.save();
    canvas.clipRRect(body);
    canvas.drawRect(bodyRect, Paint()..color = _body);
    final split = top + bodyH * 0.44;
    canvas.drawRect(
      Rect.fromLTRB(left, top, right, split),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_cap, _capDark],
        ).createShader(Rect.fromLTRB(left, top, right, split)),
    );
    canvas.drawLine(Offset(left, split), Offset(right, split), ink..strokeWidth = stroke * 0.8);
    ink.strokeWidth = stroke;
    // Highlight.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left + bodyW * 0.16, top + bodyH * 0.07, bodyW * 0.14, bodyH * 0.24),
        Radius.circular(bodyW * 0.07),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );
    canvas.restore();
    canvas.drawRRect(body, ink);

    // Face.
    final eyeY = top + bodyH * 0.62;
    final eyeDx = bodyW * 0.19;
    final eyeClosed = blinking || mood == BuddyMood.sleepy;
    final fill = Paint()..color = _ink;

    for (final sign in [-1.0, 1.0]) {
      final ex = cx + sign * eyeDx;
      if (eyeClosed) {
        // Closed eye: gentle downward arc.
        final p = Path()
          ..moveTo(ex - s * 0.04, eyeY)
          ..quadraticBezierTo(ex, eyeY + s * 0.03, ex + s * 0.04, eyeY);
        canvas.drawPath(p, ink);
      } else if (mood == BuddyMood.happy) {
        // Happy eye: upside-down U.
        final p = Path()
          ..moveTo(ex - s * 0.04, eyeY + s * 0.01)
          ..quadraticBezierTo(ex, eyeY - s * 0.045, ex + s * 0.04, eyeY + s * 0.01);
        canvas.drawPath(p, ink);
      } else {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(ex, eyeY), width: s * 0.065, height: s * 0.09),
          fill,
        );
        canvas.drawCircle(
          Offset(ex + s * 0.012, eyeY - s * 0.018),
          s * 0.012,
          Paint()..color = Colors.white,
        );
      }

      // Worried brows slant up toward the middle.
      if (mood == BuddyMood.worried) {
        canvas.drawLine(
          Offset(ex - sign * s * 0.045, eyeY - s * 0.075),
          Offset(ex + sign * s * 0.03, eyeY - s * 0.095),
          ink,
        );
      }

      // Rosy cheeks.
      canvas.drawCircle(
        Offset(cx + sign * bodyW * 0.33, eyeY + s * 0.055),
        s * 0.038,
        Paint()..color = _cheek.withValues(alpha: 0.85),
      );
    }

    // Mouth.
    final mouthY = eyeY + s * 0.075;
    switch (mood) {
      case BuddyMood.waving:
        final p = Path()
          ..moveTo(cx - s * 0.045, mouthY)
          ..quadraticBezierTo(cx, mouthY + s * 0.04, cx + s * 0.045, mouthY);
        canvas.drawPath(p, ink);
      case BuddyMood.happy:
        final p = Path()
          ..moveTo(cx - s * 0.06, mouthY - s * 0.005)
          ..quadraticBezierTo(cx, mouthY + s * 0.075, cx + s * 0.06, mouthY - s * 0.005)
          ..close();
        canvas.drawPath(p, fill);
      case BuddyMood.worried:
        final p = Path()
          ..moveTo(cx - s * 0.04, mouthY + s * 0.02)
          ..quadraticBezierTo(cx, mouthY - s * 0.015, cx + s * 0.04, mouthY + s * 0.02);
        canvas.drawPath(p, ink);
      case BuddyMood.sleepy:
        canvas.drawCircle(Offset(cx, mouthY + s * 0.01), s * 0.016, fill);
    }

    // Floating "z" while sleeping.
    if (mood == BuddyMood.sleepy) {
      final rise = zPhase;
      final tp = TextPainter(
        text: TextSpan(
          text: 'z',
          style: TextStyle(
            color: _capDark.withValues(alpha: 1 - rise),
            fontSize: s * (0.12 + rise * 0.08),
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(right + s * 0.02 + rise * s * 0.06, top - rise * s * 0.08));
    }
  }

  @override
  bool shouldRepaint(_BuddyPainter old) =>
      old.mood != mood ||
      old.blinking != blinking ||
      old.armSwing != armSwing ||
      old.zPhase != zPhase;
}

/// Medi with a speech bubble next to it.
class BuddySays extends StatelessWidget {
  const BuddySays({
    super.key,
    required this.message,
    this.mood = BuddyMood.waving,
    this.size = 72,
  });

  final String message;
  final BuddyMood mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        MediBuddy(mood: mood, size: size),
        const SizedBox(width: 6),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.brightness == Brightness.dark ? scheme.surfaceContainerHigh : Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              message,
              style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
