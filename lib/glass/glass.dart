/*
 * Glass theme for FLauncher / LTvLauncher.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:ui';

import 'package:flutter/material.dart';

import 'glass_config.dart';
import 'glass_scene.dart';

/// Shared look for the "glass" theme.
class Glass {
  Glass._();

  static const String themeId = 'glass';

  /// Warm highlight that suits a golden-hour wallpaper.
  static const Color warm = Color(0xFFFFC37A);
  static const Color warmDeep = Color(0xFFFF8A4C);

  /// Bundled wallpaper used when the user hasn't picked one (see GlassConfig).
  static const String defaultWallpaper = GlassConfig.wallpaper;
  static const String defaultWallpaperBlurred = GlassConfig.wallpaperBlurred;

  /// The current background's accent (fades with the slideshow). Falls back
  /// to [warm] outside a scene or when the background doesn't set one.
  static Color accent(BuildContext context) => GlassAccentScope.maybeOf(context) ?? warm;

  /// A deeper, slightly warmer shade of [accent] for gradients.
  static Color accentDeep(BuildContext context) {
    final a = accent(context);
    if (a == warm) return warmDeep;
    final h = HSLColor.fromColor(a);
    return h.withHue((h.hue - 11) % 360).withLightness((h.lightness - 0.09).clamp(0.0, 1.0)).toColor();
  }

  /// Light and dark ends of the greeting's gradient.
  static Color accentLight(BuildContext context) {
    final a = accent(context);
    if (a == warm) return const Color(0xFFFFF1C9);
    final h = HSLColor.fromColor(a);
    return h.withLightness((h.lightness + 0.17).clamp(0.0, 0.95)).withSaturation((h.saturation - 0.1).clamp(0.0, 1.0)).toColor();
  }

  static Color accentDark(BuildContext context) {
    final a = accent(context);
    if (a == warm) return const Color(0xFFE59A4A);
    final h = HSLColor.fromColor(a);
    return h.withHue((h.hue - 6) % 360).withLightness((h.lightness - 0.13).clamp(0.0, 1.0)).toColor();
  }

  /// Shiny spots in the bundled photo that catch the light now and then
  /// (fractions of the screen). Used when GlassConfig.photoGlints is on;
  /// adjust them for your own photo.
  static const List<GlassGlint> glints = [
    GlassGlint(Offset(0.247, 0.051), size: 12, period: 9.0, phase: 0.0),
    GlassGlint(Offset(0.583, 0.056), size: 12, period: 11.0, phase: 2.1),
    GlassGlint(Offset(0.484, 0.171), size: 10, period: 13.0, phase: 4.0),
    GlassGlint(Offset(0.656, 0.032), size: 8, period: 7.5, phase: 1.2),
    GlassGlint(Offset(0.583, 0.301), size: 8, period: 10.0, phase: 5.3),
  ];

  /// Shade laid over the pre-blurred photo inside panels, so white text
  /// stays readable over the bright parts of the picture.
  static const Color panelShade = Color(0x3D000000);

  /// Signature "leaf" shape: generous curves on the top-left and bottom-right,
  /// tighter ones on the other two corners, like a polished pebble of glass.
  static BorderRadius leaf(double big, [double? small]) {
    final s = small ?? big * 0.4;
    return BorderRadius.only(
      topLeft: Radius.circular(big),
      bottomRight: Radius.circular(big),
      topRight: Radius.circular(s),
      bottomLeft: Radius.circular(s),
    );
  }

  static ShapeBorder tileShape({double radius = 20, double? small, BorderSide side = BorderSide.none}) =>
      RoundedRectangleBorder(borderRadius: leaf(radius, small), side: side);

  static const TextStyle labelStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 2.2,
    color: Color(0xCCFFFFFF),
  );

  static const List<Shadow> textShadow = [
    Shadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 2)),
  ];
}

/// A point in the photo that sparkles briefly every [period] seconds.
class GlassGlint {
  final Offset at;
  final double size;
  final double period;
  final double phase;
  const GlassGlint(this.at, {this.size = 10, this.period = 9, this.phase = 0});
}

/// A frosted-glass panel: blurs what is behind it, tints it, and adds a thin
/// light edge plus a soft top-left sheen.
///
/// Use sparingly: every instance is a backdrop blur. Tiles use [GlassFill]
/// (no blur) so focus animations stay smooth on TV hardware.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;
  final double tint;

  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 28,
    this.blur = 22,
    this.tint = 0.14,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: Glass.leaf(radius, radius * 0.45));
    final scene = GlassScene.of(context);
    if (scene != null && scene.hasBlurred) {
      // Cheap path: the pre-blurred copy of the photo, aligned to the screen.
      return RepaintBoundary(
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape),
          child: Stack(
            children: [
              Positioned.fill(child: GlassBlurredBackdrop(data: scene)),
              const Positioned.fill(child: ColoredBox(color: Glass.panelShade)),
              GlassFill(
                shape: shape,
                tint: tint,
                child: Padding(padding: padding, child: child),
              ),
            ],
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: GlassFill(
            shape: shape,
            tint: tint,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// The glass "material" without the blur: a translucent gradient fill,
/// a light rim, and a diagonal sheen.
class GlassFill extends StatelessWidget {
  final Widget? child;
  final ShapeBorder shape;
  final double tint;
  final double rimOpacity;

  const GlassFill({
    super.key,
    this.child,
    required this.shape,
    this.tint = 0.14,
    this.rimOpacity = 0.28,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(tint + 0.08),
            Colors.white.withOpacity(tint * 0.45),
          ],
        ),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: _withSide(shape, BorderSide(color: Colors.white.withOpacity(rimOpacity), width: 1)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: const Alignment(0.2, 0.2),
            colors: [Colors.white.withOpacity(0.10), Colors.white.withOpacity(0.0)],
          ),
        ),
        child: child,
      ),
    );
  }

  static ShapeBorder _withSide(ShapeBorder shape, BorderSide side) {
    if (shape is ContinuousRectangleBorder) {
      return ContinuousRectangleBorder(borderRadius: shape.borderRadius, side: side);
    }
    if (shape is RoundedRectangleBorder) {
      return RoundedRectangleBorder(borderRadius: shape.borderRadius, side: side);
    }
    return shape;
  }
}

/// Carries the current background's accent colour down the tree.
class GlassAccentScope extends InheritedWidget {
  final Color color;
  const GlassAccentScope({super.key, required this.color, required super.child});

  static Color? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassAccentScope>()?.color;

  @override
  bool updateShouldNotify(GlassAccentScope old) => old.color != color;
}
