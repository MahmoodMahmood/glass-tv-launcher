/*
 * Glass theme: the screensaver.
 *
 * Fire OS 8.1+ doesn't let other apps replace Amazon's Ambient screensaver,
 * so the launcher shows its own: after a few idle minutes on the home
 * screen, the page fades into a clean full-screen version of itself
 * (photo + snow, salam, clock, prayer times, weather; no tiles or status
 * bar). Any button brings the home screen back, without triggering anything.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'glass_hero.dart';
import 'glass_prayer_strip.dart';
import 'glass_scene.dart';

/// Minutes of no button presses on the home screen before the screensaver
/// starts. 0 = off.
class GlassScreensaverSettings {
  static const _key = 'glass_screensaver_minutes';
  static const options = [2, 5, 10, 15, 30, 0];

  static final ValueNotifier<int> minutes = ValueNotifier(5);

  static Future<void> load() async =>
      minutes.value = (await SharedPreferences.getInstance()).getInt(_key) ?? 5;

  static Future<void> set(int v) async {
    minutes.value = v;
    await (await SharedPreferences.getInstance()).setInt(_key, v);
  }

  static String label(int v) => v == 0 ? 'Off' : 'After $v min';
}

/// Watches the remote while the home screen is showing and starts the
/// screensaver once it's been idle long enough.
class GlassIdleWatcher extends StatefulWidget {
  final Widget child;
  const GlassIdleWatcher({super.key, required this.child});

  @override
  State<GlassIdleWatcher> createState() => _GlassIdleWatcherState();
}

class _GlassIdleWatcherState extends State<GlassIdleWatcher> with WidgetsBindingObserver {
  Timer? _timer;
  bool _showing = false;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    GlassScreensaverSettings.minutes.addListener(_restart);
    GlassScreensaverSettings.load();
    _restart();
  }

  bool _onKey(KeyEvent event) {
    if (!_showing) _restart();
    return false; // never swallow keys meant for the launcher
  }

  void _restart() {
    _timer?.cancel();
    final m = GlassScreensaverSettings.minutes.value;
    if (m <= 0 || !_resumed) return;
    _timer = Timer(Duration(minutes: m), _start);
  }

  void _start() {
    if (!mounted || _showing || !_resumed) return;
    // Only from the home screen itself, not over settings or dialogs.
    if (ModalRoute.of(context)?.isCurrent != true) {
      _restart();
      return;
    }
    _showing = true;
    Navigator.of(context)
        .push(PageRouteBuilder<void>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 1200),
          reverseTransitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (_, __, ___) => const GlassScreensaver(),
          transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
        ))
        .then((_) {
      _showing = false;
      _restart();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (!_resumed && _showing) {
      // Home pressed / another app came up: drop the screensaver.
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    GlassScreensaverSettings.minutes.removeListener(_restart);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The screensaver page: the home screen minus the parts you'd click.
class GlassScreensaver extends StatelessWidget {
  const GlassScreensaver({super.key});

  // Same spots as the home screen (which sits under a 36 px status bar).
  static const double _top = 36;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      // Any button just wakes back to the home screen.
      onKeyEvent: (node, event) {
        if (event is KeyUpEvent) Navigator.of(context).maybePop();
        return KeyEventResult.handled;
      },
      // Material gives the text its normal style (as the home screen's
      // Scaffold does); without it Flutter shows debug underlines.
      child: const Material(
        color: Colors.black,
        child: GlassScene(
          child: Stack(
            fit: StackFit.expand,
            children: [
              GlassWallpaperLayers(),
              Positioned(
                left: 20,
                top: _top,
                width: 288,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [GlassClock(), SizedBox(height: 8), GlassPrayerList()],
                ),
              ),
              Positioned(right: 14, top: _top, width: 222, child: GlassWeatherCard(compact: true)),
            ],
          ),
        ),
      ),
    );
  }
}
