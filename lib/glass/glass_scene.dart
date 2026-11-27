/*
 * Glass theme: the wallpaper scene.
 *
 * The background comes from the slideshow (glass_backgrounds.dart): a photo,
 * optionally with a looping video over it, and its own "weather" layer:
 * soft snow drifting down with a little depth and sway, and ornaments in
 * the photo catching the light now and then.
 *
 * Frosted panels paint a pre-blurred copy of the photo clipped to their
 * shape instead of blurring live every frame, so they cost nothing once
 * drawn. Only the snow layer (or the video) moves.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:video_player/video_player.dart';

import 'glass.dart';
import 'glass_backgrounds.dart';

/// Wraps the home screen; provides the animation clock and the background.
class GlassScene extends StatefulWidget {
  /// A custom wallpaper picked in Settings. Null = the bundled backgrounds.
  final ImageProvider? wallpaper;
  final Widget child;

  const GlassScene({super.key, this.wallpaper, required this.child});

  static GlassSceneData? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GlassSceneScope>()?.data;

  static const _animKey = 'glass_animated_wallpaper';
  static Future<bool> animationEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_animKey) ?? true;
  static Future<void> setAnimationEnabled(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_animKey, v);

  /// Lets the settings toggle reach the live scene.
  static final ValueNotifier<bool> animate = ValueNotifier(true);

  @override
  State<GlassScene> createState() => _GlassSceneState();
}

class GlassSceneData {
  /// Changes whenever a different background is shown (drives crossfades).
  final Object id;
  final ui.Image? sharp;
  final ui.Image? blurred;
  final VideoPlayerController? video;
  final ValueListenable<double> time;
  final bool snow;

  /// 0 = clock and prayers on the left, 1 = mirrored; animates between
  /// slides so the panels glide to their new places.
  final Animation<double> mirror;

  /// Light-catching spots to sparkle (only for the photo they belong to).
  final List<GlassGlint> glints;

  const GlassSceneData({
    required this.id,
    required this.sharp,
    required this.blurred,
    required this.video,
    required this.time,
    required this.snow,
    required this.glints,
    required this.mirror,
  });
  bool get hasBlurred => sharp != null && blurred != null;
}

class _GlassSceneScope extends InheritedWidget {
  final GlassSceneData data;
  const _GlassSceneScope({required this.data, required super.child});

  @override
  bool updateShouldNotify(_GlassSceneScope old) =>
      old.data.id != data.id ||
      old.data.sharp != data.sharp ||
      old.data.blurred != data.blurred ||
      old.data.video != data.video;
}

class _GlassSceneState extends State<GlassScene> with TickerProviderStateMixin, WidgetsBindingObserver {
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _accum = 0;
  bool _resumed = true;

  final _backdrops = GlassBackdrops.instance;

  late final AnimationController _layout =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final Animation<double> _mirror = CurvedAnimation(parent: _layout, curve: Curves.easeInOutCubic);

  // A custom wallpaper picked in Settings (no slideshow, no video).
  ui.Image? _customSharp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    GlassScene.animate.addListener(_syncTicker);
    GlassScene.animationEnabled().then((v) => GlassScene.animate.value = v);
    GlassBackdrops.animate = GlassScene.animate;
    _backdrops.addListener(_onBackdrop);
    _backdrops.attach();
    _layout.value = _layoutTarget; // no glide on first show
    _loadCustom();
    _syncTicker();
  }

  @override
  void didUpdateWidget(GlassScene old) {
    super.didUpdateWidget(old);
    if (old.wallpaper != widget.wallpaper) _loadCustom();
  }

  void _onBackdrop() {
    if (!mounted) return;
    setState(() {});
    _syncTicker();
    _glideLayout();
  }

  double get _layoutTarget => (!_usesCustom && (_backdrops.current?.spec.mirrored ?? false)) ? 1 : 0;

  void _glideLayout() {
    final target = _layoutTarget;
    if (_layout.value == target && !_layout.isAnimating) return;
    if (GlassScene.animate.value) {
      _layout.animateTo(target);
    } else {
      _layout.value = target;
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _accum += dt;
    // ~30 fps is plenty for gentle snowfall and halves the GPU work.
    if (_accum >= 1 / 30) {
      _time.value += _accum;
      _accum = 0;
    }
  }

  bool get _usesCustom => widget.wallpaper != null;

  /// Snow (and glints) are the only things that need the ticker; a video
  /// background animates by itself.
  bool get _needsTicker {
    if (_usesCustom) return true;
    final spec = _backdrops.current?.spec;
    return spec != null && (spec.snow || spec.glints);
  }

  void _syncTicker() {
    final run = GlassScene.animate.value && _resumed && _needsTicker;
    if (run && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  Future<void> _loadCustom() async {
    final custom = widget.wallpaper;
    final sharp = custom == null ? null : await GlassBackdrops.resolveImage(custom);
    if (!mounted) return;
    setState(() => _customSharp = sharp);
    _syncTicker();
    _glideLayout();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GlassScene.animate.removeListener(_syncTicker);
    _backdrops.removeListener(_onBackdrop);
    _backdrops.detach();
    _ticker.dispose();
    _layout.dispose();
    _time.dispose();
    super.dispose();
  }

  GlassSceneData _data() {
    if (_usesCustom) {
      return GlassSceneData(
        id: widget.wallpaper!,
        sharp: _customSharp,
        blurred: null,
        video: null,
        time: _time,
        snow: true,
        glints: const [],
        mirror: _mirror,
      );
    }
    final b = _backdrops.current;
    return GlassSceneData(
      id: b?.index ?? -1,
      sharp: b?.sharp,
      blurred: b?.blurred,
      video: b?.video,
      time: _time,
      snow: b?.spec.snow ?? false,
      glints: (b?.spec.glints ?? false) ? Glass.glints : const [],
      mirror: _mirror,
    );
  }

  Color get _accentTarget => (_usesCustom ? null : _backdrops.current?.spec.accent) ?? Glass.warm;

  @override
  Widget build(BuildContext context) {
    final accent = _accentTarget;
    final theme = Theme.of(context);
    // Focus rings etc. take the accent straight away; the text and glows
    // that use Glass.accent fade with the photo.
    return Theme(
      data: theme.copyWith(colorScheme: theme.colorScheme.copyWith(primary: accent)),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: accent),
        duration: const Duration(milliseconds: 1500),
        curve: Curves.easeInOut,
        builder: (context, color, child) => GlassAccentScope(color: color ?? accent, child: child!),
        child: _GlassSceneScope(data: _data(), child: widget.child),
      ),
    );
  }
}

/// Paints [image] covering [screen] (centre crop), in screen space.
void paintCover(Canvas canvas, Size screen, ui.Image image) {
  final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
  final s = math.max(screen.width / src.width, screen.height / src.height);
  final w = src.width * s, h = src.height * s;
  final dst = Rect.fromLTWH((screen.width - w) / 2, (screen.height - h) / 2, w, h);
  canvas.drawImageRect(image, src, dst, Paint()..filterQuality = FilterQuality.medium);
}

/// The background photo (painted once, then cached by the raster cache),
/// with its looping video on top when it has one. Crossfades when the
/// slideshow moves on.
class GlassAnimatedWallpaper extends StatelessWidget {
  const GlassAnimatedWallpaper({super.key});

  @override
  Widget build(BuildContext context) {
    final data = GlassScene.of(context);
    final Widget child;
    if (data?.sharp == null) {
      child = const ColoredBox(key: ValueKey('empty'), color: Color(0xFF1E2A22));
    } else {
      final video = data!.video;
      child = Stack(
        key: ValueKey(data.id),
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(size: Size.infinite, isComplex: true, painter: _WallpaperPainter(data.sharp!)),
          ),
          if (video != null && video.value.isInitialized) _VideoCover(video),
        ],
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 1500),
      layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
      child: child,
    );
  }
}

/// A video filling the screen like BoxFit.cover.
class _VideoCover extends StatelessWidget {
  final VideoPlayerController controller;
  const _VideoCover(this.controller);

  @override
  Widget build(BuildContext context) {
    final size = controller.value.size;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: size.width, height: size.height, child: VideoPlayer(controller)),
      ),
    );
  }
}

class _WallpaperPainter extends CustomPainter {
  final ui.Image image;
  _WallpaperPainter(this.image);

  @override
  void paint(Canvas canvas, Size size) => paintCover(canvas, size, image);

  @override
  bool shouldRepaint(_WallpaperPainter old) => old.image != image;
}

/// The living layer over the photo: falling snow + ornament glints.
/// Sits between the photo and the UI, so glass panels hide it like real
/// frosted glass would.
class GlassAmbience extends StatefulWidget {
  const GlassAmbience({super.key});

  @override
  State<GlassAmbience> createState() => _GlassAmbienceState();
}

class _GlassAmbienceState extends State<GlassAmbience> {
  ui.Image? _flake;

  @override
  void initState() {
    super.initState();
    _makeFlake().then((img) {
      if (mounted) setState(() => _flake = img);
    });
  }

  /// A soft round snowflake sprite, drawn once and stamped many times.
  static Future<ui.Image> _makeFlake() {
    const d = _Snow.sprite;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const center = Offset(d / 2, d / 2);
    c.drawCircle(
      center,
      d / 2,
      Paint()
        ..shader = ui.Gradient.radial(center, d / 2, const [
          Color(0xFFFFFFFF),
          Color(0xD9FFFFFF),
          Color(0x40FFFFFF),
          Color(0x00FFFFFF),
        ], const [
          0.0,
          0.35,
          0.7,
          1.0
        ]),
    );
    return rec.endRecording().toImage(d.toInt(), d.toInt());
  }

  @override
  Widget build(BuildContext context) {
    final data = GlassScene.of(context);
    if (data == null || _flake == null || (!data.snow && data.glints.isEmpty)) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: GlassScene.animate,
      builder: (context, on, _) => on
          ? RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _AmbiencePainter(_flake!, data.time, data.snow, data.glints),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// One snowflake's fixed personality; its position is a pure function of time.
class _Flake {
  final double x0, y0, size, opacity, speed, sway, swayHz, phase, drift;
  const _Flake(this.x0, this.y0, this.size, this.opacity, this.speed, this.sway, this.swayHz, this.phase, this.drift);
}

class _Snow {
  static const double sprite = 64;
  static final List<_Flake> flakes = _build();

  static List<_Flake> _build() {
    final r = math.Random(1225);
    final list = <_Flake>[];
    // Fine flakes, far to near.
    for (var i = 0; i < 130; i++) {
      final d = r.nextDouble(); // depth: 0 far … 1 near
      list.add(_Flake(
        r.nextDouble(),
        r.nextDouble(),
        2.4 + 4.6 * d * d,
        0.50 + 0.40 * d,
        8 + 26 * d,
        3 + 9 * d,
        0.06 + 0.18 * r.nextDouble(),
        r.nextDouble() * math.pi * 2,
        2 + 5 * d,
      ));
    }
    // A handful of big, out-of-focus flakes drifting close to the lens.
    for (var i = 0; i < 6; i++) {
      list.add(_Flake(
        r.nextDouble(),
        r.nextDouble(),
        14 + 8 * r.nextDouble(),
        0.14 + 0.10 * r.nextDouble(),
        38 + 14 * r.nextDouble(),
        16 + 10 * r.nextDouble(),
        0.05 + 0.06 * r.nextDouble(),
        r.nextDouble() * math.pi * 2,
        6 + 4 * r.nextDouble(),
      ));
    }
    return list;
  }
}

class _AmbiencePainter extends CustomPainter {
  final ui.Image flake;
  final ValueListenable<double> time;
  final bool snow;
  final List<GlassGlint> glints;

  final Float32List _xf = Float32List(_Snow.flakes.length * 4);
  final Float32List _rects = Float32List(_Snow.flakes.length * 4);
  final Int32List _colors = Int32List(_Snow.flakes.length);
  final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  _AmbiencePainter(this.flake, this.time, this.snow, this.glints) : super(repaint: time) {
    for (var i = 0; i < _Snow.flakes.length; i++) {
      _rects[i * 4 + 2] = _Snow.sprite;
      _rects[i * 4 + 3] = _Snow.sprite;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    if (snow) _paintSnow(canvas, size, t);
    for (final g in glints) {
      _paintGlint(canvas, size, g, t);
    }
  }

  void _paintSnow(Canvas canvas, Size size, double t) {
    const margin = 24.0;
    final w = size.width + margin * 2, h = size.height + margin * 2;
    final flakes = _Snow.flakes;
    for (var i = 0; i < flakes.length; i++) {
      final f = flakes[i];
      final y = (f.y0 * h + f.speed * t) % h - margin;
      final x = (f.x0 * w + f.drift * t + f.sway * math.sin(2 * math.pi * f.swayHz * t + f.phase)) % w - margin;
      final scale = f.size / _Snow.sprite;
      final o = i * 4;
      _xf[o] = scale;
      _xf[o + 1] = 0;
      _xf[o + 2] = x - _Snow.sprite / 2 * scale;
      _xf[o + 3] = y - _Snow.sprite / 2 * scale;
      _colors[i] = ((f.opacity * 255).round() << 24) | 0xFFFFFF;
    }
    canvas.drawRawAtlas(flake, _xf, _rects, _colors, BlendMode.modulate, null, _paint);
  }

  /// A brief four-point star glint, like light catching tinsel.
  void _paintGlint(Canvas canvas, Size size, GlassGlint g, double t) {
    final s = math.sin(2 * math.pi * t / g.period + g.phase);
    if (s <= 0.6) return;
    final k = math.pow((s - 0.6) / 0.4, 2).toDouble(); // 0 → 1 → 0, ~20% of the cycle
    final c = Offset(size.width * g.at.dx, size.height * g.at.dy);
    final len = g.size * (0.55 + 0.45 * k);

    canvas.drawCircle(
      c,
      len * 0.9,
      Paint()
        ..shader = ui.Gradient.radial(
            c, len * 0.9, [Colors.white.withOpacity(0.45 * k), Colors.white.withOpacity(0)]),
    );

    final ray = Paint()..color = Colors.white.withOpacity(0.9 * k);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(0.25 * math.sin(t * 0.5 + g.phase));
    for (var i = 0; i < 4; i++) {
      final l = i.isEven ? len : len * 0.7;
      canvas.drawPath(
        Path()
          ..moveTo(0, -l)
          ..lineTo(0.9, 0)
          ..lineTo(0, l)
          ..lineTo(-0.9, 0)
          ..close(),
        ray,
      );
      canvas.rotate(math.pi / 4);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AmbiencePainter old) => old.flake != flake || old.snow != snow || old.glints != glints;
}

/// Paints the pre-blurred wallpaper behind a panel, aligned to the screen.
class GlassBlurredBackdrop extends StatelessWidget {
  final GlassSceneData data;
  const GlassBlurredBackdrop({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 1500),
      layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
      child: Builder(
        key: ValueKey(data.blurred),
        builder: (context) => CustomPaint(
          size: Size.infinite,
          painter: _BackdropPainter(data.blurred!, screen, data.mirror, () {
            final box = context.findRenderObject() as RenderBox?;
            return (box != null && box.attached) ? box.localToGlobal(Offset.zero) : Offset.zero;
          }),
        ),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  final ui.Image image;
  final Size screen;
  final Offset Function() origin;

  /// Repaints while the panels glide, so the blur stays lined up with the
  /// photo behind it.
  _BackdropPainter(this.image, this.screen, Listenable moving, this.origin) : super(repaint: moving);

  @override
  void paint(Canvas canvas, Size size) {
    final o = origin();
    canvas.save();
    canvas.translate(-o.dx, -o.dy);
    paintCover(canvas, screen, image);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.image != image || old.screen != screen;
}

/// The full background: still photo, snow + glints, and a light vignette so
/// the clock on the left and the tiles on the right read well while the
/// middle (the people in the photo) stays untouched. Shared by the home screen and the
/// screensaver so they look identical.
class GlassWallpaperLayers extends StatelessWidget {
  const GlassWallpaperLayers({super.key});

  // Darker behind the clock side, lighter behind the apps side.
  static const _vignette = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0x80000000), Color(0x00000000), Color(0x00000000), Color(0x4D000000)],
    stops: [0.0, 0.32, 0.84, 1.0],
  );
  static const _vignetteMirrored = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0x4D000000), Color(0x00000000), Color(0x00000000), Color(0x80000000)],
    stops: [0.0, 0.16, 0.68, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    final mirror = GlassScene.of(context)?.mirror;
    return Stack(
      fit: StackFit.expand,
      children: [
        const GlassAnimatedWallpaper(key: Key("background_glass")),
        const GlassAmbience(),
        if (mirror == null)
          const DecoratedBox(decoration: BoxDecoration(gradient: _vignette))
        else
          AnimatedBuilder(
            animation: mirror,
            builder: (_, __) => DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient.lerp(_vignette, _vignetteMirrored, mirror.value)),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x33000000), Color(0x00000000)],
              stops: [0.0, 0.25],
            ),
          ),
        ),
      ],
    );
  }
}

/// The two panel columns: clock + prayers, and weather (+ apps on the home
/// screen). They swap sides per background, gliding across when the slide
/// changes. Shared by the home screen and the screensaver.
class GlassSideLayout extends StatelessWidget {
  final Widget primary;
  final Widget weather;

  /// Shown under the weather (the ayah of the day).
  final Widget? below;
  final Widget? apps;
  final double top;

  static const double primaryWidth = 288, secondaryWidth = 222, appsWidth = 114;
  static const double primaryInset = 20, secondaryInset = 14;

  const GlassSideLayout({super.key, required this.primary, required this.weather, this.below, this.apps, this.top = 0});

  @override
  Widget build(BuildContext context) {
    final mirror = GlassScene.of(context)?.mirror ?? const AlwaysStoppedAnimation<double>(0);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      return AnimatedBuilder(
        animation: mirror,
        builder: (context, _) {
          final t = mirror.value;
          final primaryLeft = ui.lerpDouble(primaryInset, w - primaryInset - primaryWidth, t)!;
          final secondaryLeft = ui.lerpDouble(w - secondaryInset - secondaryWidth, secondaryInset, t)!;
          final side = Alignment.lerp(Alignment.topRight, Alignment.topLeft, t)!;
          return Stack(
            children: [
              Positioned(left: primaryLeft, top: top, width: primaryWidth, child: primary),
              Positioned(
                left: secondaryLeft,
                top: top,
                bottom: 0,
                width: secondaryWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    weather,
                    if (below != null) below!,
                    if (apps != null) ...[
                      const SizedBox(height: 4),
                      Expanded(child: Align(alignment: side, child: SizedBox(width: appsWidth, child: apps))),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      );
    });
  }
}
