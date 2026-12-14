import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../theme/day_part.dart';
import 'brand_backdrop.dart';

/// The layout every main tab shares: the brand header scrolls with the
/// content, and once it is gone a solid strip keeps the status bar readable.
class BrandPage extends StatefulWidget {
  const BrandPage({super.key, required this.header, required this.slivers, required this.part});

  /// Built with the side padding that centres content on wide screens.
  final Widget Function(double side) header;
  final List<Widget> Function(double side) slivers;
  final DayPart part;

  @override
  State<BrandPage> createState() => _BrandPageState();
}

class _BrandPageState extends State<BrandPage> {
  final _scroll = ScrollController();

  /// True once the header has scrolled out from under the status bar.
  final _scrolled = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _scrolled.value = _scroll.offset > 140);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final topInset = MediaQuery.paddingOf(context).top;

    final content = Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Centre the content at 720dp on tablets / landscape.
          final side = math.max(16.0, (constraints.maxWidth - 720) / 2);
          return Stack(
            children: [
              CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverToBoxAdapter(child: widget.header(side)),
                  ...widget.slivers(side),
                ],
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: topInset,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _scrolled,
                  builder: (context, scrolled, _) => IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: scrolled ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: ColoredBox(color: surface),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    // White status-bar icons over the header, dark ones once it is gone.
    return ValueListenableBuilder<bool>(
      valueListenable: _scrolled,
      builder: (context, scrolled, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: scrolled ? Theme.of(context).appBarTheme.systemOverlayStyle! : AppTheme.onBrandOverlay,
        child: child!,
      ),
      child: AppBackdrop(part: widget.part, child: content),
    );
  }
}

/// A simple header for [BrandPage]: a title with one line underneath.
class BrandTitle extends StatelessWidget {
  const BrandTitle({
    super.key,
    required this.title,
    required this.subtitle,
    required this.part,
    required this.side,
  });

  final String title;
  final String subtitle;
  final DayPart part;
  final double side;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return BrandHeaderBackground(
      part: part,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(side + 4, 16, side + 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: text.headlineMedium?.copyWith(color: Colors.white)),
              ),
              const SizedBox(height: 4),
              // Clear of the sun or moon on the right.
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: 0.72,
                child: Text(
                  subtitle,
                  style: text.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A white card with an optional title, used across the tabs.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, required this.child, this.padding});

  final String? title;
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        boxShadow: AppTheme.cardShadow(theme.brightness),
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Semantics(header: true, child: Text(title!, style: theme.textTheme.titleLarge)),
                const SizedBox(height: 12),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}
