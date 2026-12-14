import 'package:flutter/material.dart';

/// Full-width amber strip at the bottom of a card: "Refill soon · 3 days left".
class RefillStrip extends StatelessWidget {
  const RefillStrip({super.key, required this.label});
  final String label;

  static const _amber = Color(0xFFB45309); // amber-700: readable on white

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? const Color(0xFFFBBF24) : _amber;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        // Opaque, so it looks the same on the green of a taken card.
        color: Color.alphaBlend(
          fg.withValues(alpha: dark ? 0.14 : 0.10),
          Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.inventory_2_rounded, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}
