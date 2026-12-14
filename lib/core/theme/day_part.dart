import 'package:flutter/material.dart';

/// The part of the day, which decides the scene behind the app.
/// Hours match the Morning / Afternoon / Evening / Night sections on Today.
enum DayPart {
  morning,
  afternoon,
  evening,
  night;

  factory DayPart.of(DateTime time) => switch (time.hour) {
        < 5 => night,
        < 12 => morning,
        < 17 => afternoon,
        < 21 => evening,
        _ => night,
      };
}

/// The colours of one scene.
///
/// White text sits on [sky], so its colours stay dark enough for it
/// (checked in test/widget/brand_backdrop_test.dart).
class DayPalette {
  const DayPalette._({
    required this.sky,
    required this.glow,
    required this.body,
    required this.hills,
    required this.wave,
    required this.page,
    required this.accent,
  });

  /// Header sky, from the top down to the horizon.
  final List<Color> sky;

  /// Light on the horizon, around the sun or moon.
  final Color glow;

  /// The sun or the moon.
  final Color body;

  /// Hills, far to near.
  final List<Color> hills;

  /// The light wave under the header.
  final Color wave;

  /// Page behind the cards, top to bottom.
  final List<Color> page;

  /// Page decorations.
  final Color accent;

  static DayPalette of(DayPart part, Brightness brightness) =>
      (brightness == Brightness.light ? _light : _dark)[part]!;

  /// Dark mode: the same scenes, dimmed, over a near-black page.
  static final _dark = {for (final MapEntry(:key, :value) in _light.entries) key: _dimmed(value)};

  static DayPalette _dimmed(DayPalette light) {
    Color dim(Color c, double by) => Color.lerp(c, const Color(0xFF06110F), by)!;
    return DayPalette._(
      sky: [for (final c in light.sky) dim(c, 0.42)],
      glow: dim(light.glow, 0.45),
      body: dim(light.body, 0.15),
      hills: [for (final c in light.hills) dim(c, 0.45)],
      wave: dim(light.wave, 0.55),
      page: [
        for (final (i, c) in const [Color(0xFF0F1A18), Color(0xFF0E1514), Color(0xFF0C1314)].indexed)
          Color.lerp(c, light.accent, i == 1 ? 0.02 : 0.06)!,
      ],
      accent: Color.lerp(light.accent, Colors.white, 0.35)!,
    );
  }

  static const _light = {
    DayPart.morning: DayPalette._(
      sky: [Color(0xFF094E58), Color(0xFF0C6563), Color(0xFF1F7568)],
      glow: Color(0xFFFFB56B),
      body: Color(0xFFFFE2A6),
      hills: [Color(0xFF3F9A83), Color(0xFF1F8476), Color(0xFF0C655E)],
      wave: Color(0xFFFFDDB0),
      page: [Color(0xFFEAF7F2), Color(0xFFFBF8F1), Color(0xFFFFF0E0)],
      accent: Color(0xFF0F766E),
    ),
    DayPart.afternoon: DayPalette._(
      sky: [Color(0xFF06526C), Color(0xFF086070), Color(0xFF0D7077)],
      glow: Color(0xFFB6F3EC),
      body: Color(0xFFFFF6CF),
      hills: [Color(0xFF35A096), Color(0xFF178A7E), Color(0xFF0B6B62)],
      wave: Color(0xFFA5F0E3),
      page: [Color(0xFFE6F6F8), Color(0xFFF6FAF8), Color(0xFFEAF8F0)],
      accent: Color(0xFF0E7490),
    ),
    DayPart.evening: DayPalette._(
      sky: [Color(0xFF26386B), Color(0xFF573D75), Color(0xFF934566)],
      glow: Color(0xFFFF9F5A),
      body: Color(0xFFFFD08A),
      hills: [Color(0xFF7A4468), Color(0xFF3F4A70), Color(0xFF17525E)],
      wave: Color(0xFFFFC9B0),
      page: [Color(0xFFF3EFFA), Color(0xFFFBF6F4), Color(0xFFFFEDE4)],
      accent: Color(0xFF86467A),
    ),
    DayPart.night: DayPalette._(
      sky: [Color(0xFF081A33), Color(0xFF0E2F4B), Color(0xFF145058)],
      glow: Color(0xFF7DD3D8),
      body: Color(0xFFFBF3D5),
      hills: [Color(0xFF1C5A63), Color(0xFF123F4F), Color(0xFF0A2C3C)],
      wave: Color(0xFFA9C8EC),
      page: [Color(0xFFE9EFF9), Color(0xFFF5F7FA), Color(0xFFE8F3F3)],
      accent: Color(0xFF3B5B92),
    ),
  };
}
