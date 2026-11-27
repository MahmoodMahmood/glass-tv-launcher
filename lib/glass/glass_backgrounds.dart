/*
 * Glass theme: the background slideshow.
 *
 * The home screen (and the screensaver) can rotate through several
 * backgrounds. Each one is a still photo, optionally with a looping video
 * that plays on top of it (a photo brought to life: leaves moving, clouds
 * drifting), plus its own effects (falling snow, sparkling ornaments).
 *
 * Backgrounds come from GLASS_BACKGROUNDS at build time (see GlassConfig).
 * One shared controller owns the slideshow timer and the single video
 * player, so the home screen and the screensaver show the same thing and
 * never decode the video twice.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import 'glass_config.dart';

class GlassBackground {
  /// Asset path of the still photo (also the poster shown under the video).
  final String image;

  /// Pre-blurred copy for the glass panels (960×540, blur σ≈20). Null = the
  /// panels blur live, which costs more.
  final String? blurred;

  /// Optional looping video (H.264 .mp4) played over the photo. Its first
  /// frame should match the photo so the switch is invisible.
  final String? video;

  final bool snow;
  final bool glints;

  /// Where the panels sit: false = clock and prayers on the left, weather and
  /// apps on the right; true = the mirror image. Pick whichever keeps the
  /// people in the photo clear; the panels glide over when the slide changes.
  final bool mirrored;

  /// Accent for highlights, the greeting and focus glows, picked to match the
  /// photo. Null = the theme's gold.
  final Color? accent;

  const GlassBackground({
    required this.image,
    this.blurred,
    this.video,
    this.snow = false,
    this.glints = false,
    this.mirrored = false,
    this.accent,
  });

  /// `image|blurred|video|effects|layout|accent;…` with effects joined by `+`
  /// (or `,`): `snow`, `glints`; layout `left` (default) or `right` (where the
  /// clock and prayers go); accent an RGB hex colour like `FF8FBF`. Empty
  /// fields are skipped.
  static List<GlassBackground> parse(String raw) {
    final list = <GlassBackground>[];
    for (final entry in raw.split(';')) {
      final f = entry.split('|').map((s) => s.trim()).toList();
      String? at(int i) => i < f.length && f[i].isNotEmpty ? f[i] : null;
      final image = at(0);
      if (image == null) continue;
      final fx = (at(3) ?? '').split(RegExp('[,+]')).map((s) => s.trim()).toSet();
      list.add(GlassBackground(
        image: image,
        blurred: at(1),
        video: at(2),
        snow: fx.contains('snow'),
        glints: fx.contains('glints'),
        mirrored: at(4) == 'right',
        accent: _hex(at(5)),
      ));
    }
    return list;
  }

  static Color? _hex(String? v) {
    final hex = v?.replaceFirst('#', '');
    if (hex == null || hex.length != 6) return null;
    final n = int.tryParse(hex, radix: 16);
    return n == null ? null : Color(0xFF000000 | n);
  }

  static List<GlassBackground> fromConfig() {
    final list = parse(GlassConfig.backgrounds);
    if (list.isNotEmpty) return list;
    return [
      GlassBackground(
        image: GlassConfig.wallpaper,
        blurred: GlassConfig.wallpaperBlurred,
        snow: true,
        glints: GlassConfig.photoGlints,
      ),
    ];
  }
}

/// How often the slideshow moves to the next background. 0 = never.
class GlassSlideshowSettings {
  static const _key = 'glass_slideshow_minutes';
  static const options = [5, 10, 15, 30, 60, 0];
  static const _default = 5;

  static final ValueNotifier<int> minutes = ValueNotifier(_default);

  static Future<void> load() async =>
      minutes.value = (await SharedPreferences.getInstance()).getInt(_key) ?? _default;

  static Future<void> set(int v) async {
    minutes.value = v;
    await (await SharedPreferences.getInstance()).setInt(_key, v);
  }

  static String label(int v) => v == 0
      ? 'Off'
      : v == 60
          ? 'Every hour'
          : 'Every $v min';
}

/// The background currently on screen, ready to paint.
class GlassBackdrop {
  final int index;
  final GlassBackground spec;
  final ui.Image? sharp;
  final ui.Image? blurred;
  final VideoPlayerController? video;
  const GlassBackdrop(this.index, this.spec, this.sharp, this.blurred, this.video);
}

class GlassBackdrops extends ChangeNotifier with WidgetsBindingObserver {
  GlassBackdrops._();
  static final GlassBackdrops instance = GlassBackdrops._();

  /// Lets the scene ask whether motion is allowed (the settings toggle).
  static ValueListenable<bool>? animate;

  final List<GlassBackground> all = GlassBackground.fromConfig();

  GlassBackdrop? _current;
  GlassBackdrop? get current => _current;

  final Map<String, ui.Image?> _images = {};
  int _users = 0;
  bool _started = false;
  bool _resumed = true;
  int _seq = 0;
  Timer? _timer;
  bool _switching = false;

  /// When the current background appeared. The slideshow counts from here,
  /// so the screensaver starting, a button press or a trip to another app
  /// doesn't reset the countdown.
  DateTime? _shownAt;

  bool get _active => _users > 0 && _resumed;
  bool get _motion => _active && (animate?.value ?? true);

  void attach() {
    _users++;
    if (!_started) {
      _started = true;
      WidgetsBinding.instance.addObserver(this);
      animate?.addListener(_sync);
      GlassSlideshowSettings.minutes.addListener(_schedule);
      GlassSlideshowSettings.load();
      _show(0);
    }
    _sync();
  }

  void detach() {
    _users--;
    _sync();
  }

  /// Skip to the next background now (Settings → "Next background").
  void next() {
    if (all.length < 2 || _switching) return;
    _show(((_current?.index ?? 0) + 1) % all.length);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    final v = _current?.video;
    if (v != null && v.value.isInitialized) {
      if (_motion && !v.value.isPlaying) {
        v.play();
      } else if (!_motion && v.value.isPlaying) {
        v.pause();
      }
    }
    _schedule();
  }

  /// (Re)arms the timer for whatever is left of the current background's
  /// time. Only runs while a scene is visible and the app is in front; if
  /// the time ran out meanwhile, the next background follows shortly after.
  void _schedule() {
    _timer?.cancel();
    _timer = null;
    final m = GlassSlideshowSettings.minutes.value;
    final shownAt = _shownAt;
    if (m <= 0 || all.length < 2 || !_active || shownAt == null || _switching) return;
    var wait = shownAt.add(Duration(minutes: m)).difference(DateTime.now());
    if (wait < const Duration(seconds: 2)) wait = const Duration(seconds: 2);
    _timer = Timer(wait, next);
  }

  Future<void> _show(int i) async {
    final token = ++_seq;
    // While the next photo/video loads, don't let anything (e.g. the
    // screensaver starting) schedule a second switch.
    _switching = true;
    _timer?.cancel();
    _timer = null;
    try {
      await _load(i, token);
    } finally {
      if (token == _seq) _switching = false;
    }
    _schedule();
  }

  Future<void> _load(int i, int token) async {
    final spec = all[i];
    final sharp = await _image(spec.image);
    final blurred = spec.blurred == null ? null : await _image(spec.blurred!);
    VideoPlayerController? video;
    if (spec.video != null) {
      video = VideoPlayerController.asset(
        spec.video!,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      try {
        await video.initialize();
        await video.setVolume(0);
        await video.setLooping(true);
      } catch (e, s) {
        developer.log('Background video failed', error: e, stackTrace: s);
        await video.dispose();
        video = null;
      }
    }
    if (token != _seq) {
      await video?.dispose();
      return;
    }
    final old = _current?.video;
    _current = GlassBackdrop(i, spec, sharp, blurred, video);
    _shownAt = DateTime.now();
    notifyListeners();
    _sync();
    // The old video stays on screen while it fades out.
    if (old != null) Future.delayed(const Duration(seconds: 3), old.dispose);
  }

  Future<ui.Image?> _image(String asset) async {
    if (_images.containsKey(asset)) return _images[asset];
    final img = await resolveImage(AssetImage(asset));
    _images[asset] = img;
    return img;
  }

  static Future<ui.Image?> resolveImage(ImageProvider provider) {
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
}
