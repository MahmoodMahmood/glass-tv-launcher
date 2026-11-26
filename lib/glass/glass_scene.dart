/*
 * Glass theme: the wallpaper scene.
 *
 * The photo itself stays perfectly still. On top of it, a light "weather"
 * layer brings it to life: soft snow drifting down with a little depth and
 * sway, and the silver ornaments in the photo catching the light now and then.
 *
 * Frosted panels paint a pre-blurred copy of the (still) photo clipped to
 * their shape instead of blurring live every frame, so they cost nothing
 * once drawn. Only the snow layer repaints, at ~30 fps.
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

import 'glass.dart';
import 'glass_config.dart';

/// Wraps the home screen; provides the animation clock and wallpaper images.
class GlassScene extends StatefulWidget {
  /// A custom wallpaper picked in Settings. Null = the bundled photo.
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
  final ui.Image? sharp;
  final ui.Image? blurred;
  final ValueListenable<double> time;

  /// True for the bundled photo, whose ornament positions we know.
  final bool bundled;
  const GlassSceneData(this.sharp, this.blurred, this.time, this.bundled);
  bool get hasBlurred => sharp != null && blurred != null;
}

class _GlassSceneScope extends InheritedWidget {
  final GlassSceneData data;
  const _GlassSceneScope({required this.data, required super.child});

  @override
  bool updateShouldNotify(_GlassSceneScope old) =>
      old.data.sharp != data.sharp || old.data.blurred != data.blurred || old.data.bundled != data.bundled;
}

class _GlassSceneState extends State<GlassScene> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _accum = 0;
  ui.Image? _sharp;
  ui.Image? _blurred;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    GlassScene.animate.addListener(_syncTicker);
    GlassScene.animationEnabled().then((v) => GlassScene.animate.value = v);
    _load();
    _syncTicker();
  }

  @override
  void didUpdateWidget(GlassScene old) {
    super.didUpdateWidget(old);
    if (old.wallpaper != widget.wallpaper) _load();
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

  void _syncTicker() {
    final run = GlassScene.animate.value && _resumed;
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

  Future<void> _load() async {
    final custom = widget.wallpaper;
    final sharp = await _resolve(custom ?? const AssetImage(Glass.defaultWallpaper));
    // Only the bundled wallpaper ships with a matching pre-blurred copy.
    final blurred = custom == null ? await _resolve(const AssetImage(Glass.defaultWallpaperBlurred)) : null;
    if (!mounted) return;
    setState(() {
      _sharp = sharp;
      _blurred = blurred;
    });
  }

  Future<ui.Image?> _resolve(ImageProvider provider) {
    final completer = Completer<ui.Image?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image);
        stream.removeListener(listener);
      },
      onError: (_, __) {
        if (!completer.isCompleted) completer.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GlassScene.animate.removeListener(_syncTicker);
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _GlassSceneScope(
        data: GlassSceneData(_sharp, _blurred, _time, widget.wallpaper == null),
        child: widget.child,
      );
}

/// Paints [image] covering [screen] (centre crop), in screen space.
void paintCover(Canvas canvas, Size screen, ui.Image image) {
  final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
  final s = math.max(screen.width / src.width, screen.height / src.height);
  final w = src.width * s, h = src.height * s;
  final dst = Rect.fromLTWH((screen.width - w) / 2, (screen.height - h) / 2, w, h);
  canvas.drawImageRect(image, src, dst, Paint()..filterQuality = FilterQuality.medium);
}

/// The still photo. Painted once, then cached by the raster cache.
class GlassAnimatedWallpaper extends StatelessWidget {
  const GlassAnimatedWallpaper({super.key});

  @override
  Widget build(BuildContext context) {
    final data = GlassScene.of(context);
    if (data?.sharp == null) return const ColoredBox(color: Color(0xFF1E2A22));
    return RepaintBoundary(
      child: CustomPaint(size: Size.infinite, isComplex: true, painter: _WallpaperPainter(data!.sharp!)),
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
    if (data == null || _flake == null) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: GlassScene.animate,
      builder: (context, on, _) => on
          ? RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _AmbiencePainter(_flake!, data.time, data.bundled && GlassConfig.photoGlints ? Glass.glints : const []),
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
  final List<GlassGlint> glints;

  final Float32List _xf = Float32List(_Snow.flakes.length * 4);
  final Float32List _rects = Float32List(_Snow.flakes.length * 4);
  final Int32List _colors = Int32List(_Snow.flakes.length);
  final Paint _paint = Paint()..filterQuality = FilterQuality.low;

  _AmbiencePainter(this.flake, this.time, this.glints) : super(repaint: time) {
    for (var i = 0; i < _Snow.flakes.length; i++) {
      _rects[i * 4 + 2] = _Snow.sprite;
      _rects[i * 4 + 3] = _Snow.sprite;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    _paintSnow(canvas, size, t);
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
  bool shouldRepaint(_AmbiencePainter old) => old.flake != flake || old.glints != glints;
}

/// Paints the pre-blurred wallpaper behind a panel, aligned to the screen.
class GlassBlurredBackdrop extends StatelessWidget {
  final GlassSceneData data;
  const GlassBlurredBackdrop({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return CustomPaint(
      size: Size.infinite,
      painter: _BackdropPainter(data.blurred!, screen, () {
        final box = context.findRenderObject() as RenderBox?;
        return (box != null && box.attached) ? box.localToGlobal(Offset.zero) : Offset.zero;
      }),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  final ui.Image image;
  final Size screen;
  final Offset Function() origin;
  _BackdropPainter(this.image, this.screen, this.origin);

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

  @override
  Widget build(BuildContext context) {
    return const Stack(
      fit: StackFit.expand,
      children: [
        GlassAnimatedWallpaper(key: Key("background_glass")),
        GlassAmbience(),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0x80000000), Color(0x00000000), Color(0x00000000), Color(0x4D000000)],
              stops: [0.0, 0.32, 0.84, 1.0],
            ),
          ),
        ),
        DecoratedBox(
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
