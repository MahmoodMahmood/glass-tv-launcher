/*
 * Glass theme: the top "hero" area with clock, greeting and weather widgets.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import 'glass.dart';
import 'glass_weather_service.dart';

class GlassHero extends StatelessWidget {
  const GlassHero({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 4, 40, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: const [
          Expanded(child: GlassClock()),
          SizedBox(width: 24),
          SizedBox(width: 290, child: GlassWeatherCard()),
        ],
      ),
    );
  }
}

/// Ticks once a minute, on the minute.
class _MinuteTicker extends StatefulWidget {
  final Widget Function(BuildContext, DateTime) builder;
  const _MinuteTicker({required this.builder});

  @override
  State<_MinuteTicker> createState() => _MinuteTickerState();
}

class _MinuteTickerState extends State<_MinuteTicker> {
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day, now.hour, now.minute + 1);
    _timer = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

/// "As-salamu alaykum" in Ruq'ah calligraphy (Aref Ruqaa, OFL), tinted with
/// the background's accent (gold by default).
class _Salam extends StatelessWidget {
  const _Salam();

  @override
  Widget build(BuildContext context) {
    // Read here (not in the shader callback) so the greeting re-tints when
    // the slideshow changes the accent.
    final gradient = [Glass.accentLight(context), Glass.accent(context), Glass.accentDark(context)];
    const style = TextStyle(
      fontFamily: 'ArefRuqaa',
      fontSize: 46,
      height: 1.25,
      color: Colors.white,
    );
    return Stack(
      children: [
        // Soft shadow under the gold so it reads on bright skies.
        Text('السلام عليكم',
            textDirection: TextDirection.rtl,
            style: style.copyWith(
              foreground: null,
              color: Colors.transparent,
              shadows: const [Shadow(color: Color(0x88000000), blurRadius: 16, offset: Offset(0, 3))],
            )),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
            stops: [0.0, 0.55, 1.0],
          ).createShader(rect),
          child: const Text('السلام عليكم', textDirection: TextDirection.rtl, style: style),
        ),
      ],
    );
  }
}

class GlassClock extends StatelessWidget {
  const GlassClock({super.key});

  @override
  Widget build(BuildContext context) {
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    return RepaintBoundary(
      child: _MinuteTicker(
        builder: (context, now) {
          final time = DateFormat(use24h ? 'HH:mm' : 'h:mm').format(now);
          final ampm = use24h ? '' : DateFormat('a').format(now).toLowerCase();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Salam(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    time,
                    style: const TextStyle(
                      fontSize: 92,
                      height: 1.0,
                      fontWeight: FontWeight.w200,
                      letterSpacing: -3,
                      color: Colors.white,
                      shadows: Glass.textShadow,
                    ),
                  ),
                  if (ampm.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Text(
                      ampm,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w300,
                        color: Color(0xDDFFFFFF),
                        shadows: Glass.textShadow,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                DateFormat('EEEE, MMMM d').format(now),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w400,
                  color: Color(0xEEFFFFFF),
                  shadows: Glass.textShadow,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class GlassWeatherCard extends StatelessWidget {
  /// Smaller card for tight corners: current conditions + 4 days, no sun row.
  final bool compact;
  const GlassWeatherCard({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Consumer<GlassWeatherService>(
      builder: (context, service, _) {
        final w = service.weather;
        Widget content;
        if (!service.hasCity) {
          content = const _CardMessage(
            icon: Icons.wb_twilight_rounded,
            title: 'Weather',
            body: 'Add your city in Settings → Interface → Weather',
          );
        } else if (w == null) {
          content = _CardMessage(
            icon: Icons.cloud_sync_outlined,
            title: service.city,
            body: service.error ?? 'Loading weather…',
          );
        } else {
          content = compact ? _CompactWeather(w) : _WeatherContent(w);
        }
        return GlassPanel(
          radius: compact ? 22 : 28,
          padding: compact ? const EdgeInsets.fromLTRB(14, 10, 14, 10) : const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: AnimatedSwitcher(duration: const Duration(milliseconds: 400), child: content),
        );
      },
    );
  }
}

class _CardMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _CardMessage({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 34, color: Glass.accent(context)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
              const SizedBox(height: 4),
              Text(body, style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF), height: 1.3)),
            ],
          ),
        ),
      ],
    );
  }
}

class _WeatherContent extends StatelessWidget {
  final GlassWeather w;
  const _WeatherContent(this.w);

  @override
  Widget build(BuildContext context) {
    final hm = DateFormat(MediaQuery.of(context).alwaysUse24HourFormat ? 'HH:mm' : 'h:mm a');
    return Column(
      key: ValueKey(w.place + w.temp.toString()),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(w.icon, size: 40, color: Glass.accent(context)),
            const SizedBox(width: 12),
            Text('${w.temp}°',
                style: const TextStyle(fontSize: 44, height: 1, fontWeight: FontWeight.w300, color: Colors.white)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.condition,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
                  Text(w.place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Color(0xBBFFFFFF))),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(height: 1, color: Colors.white.withOpacity(0.14)),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final d in w.days.take(4))
              Column(
                children: [
                  Text(DateFormat('EEE').format(d.date),
                      style: const TextStyle(fontSize: 11, color: Color(0xBBFFFFFF), letterSpacing: 1)),
                  const SizedBox(height: 4),
                  Icon(GlassWeatherService.iconFor(d.code, true), size: 18, color: Colors.white),
                  const SizedBox(height: 4),
                  Text('${d.high}°',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                  Text('${d.low}°', style: const TextStyle(fontSize: 11, color: Color(0x99FFFFFF))),
                ],
              ),
          ],
        ),
        if (w.sunrise != null && w.sunset != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.wb_twilight_rounded, size: 14, color: Glass.accent(context)),
              const SizedBox(width: 6),
              Text(hm.format(w.sunrise!), style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF))),
              const Spacer(),
              Icon(Icons.nights_stay_rounded, size: 14, color: Glass.accent(context)),
              const SizedBox(width: 6),
              Text(hm.format(w.sunset!), style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF))),
              const Spacer(),
              Icon(Icons.water_drop_outlined, size: 14, color: Glass.accent(context)),
              const SizedBox(width: 4),
              Text('${w.humidity}%', style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF))),
            ],
          ),
        ],
      ],
    );
  }
}

class _CompactWeather extends StatelessWidget {
  final GlassWeather w;
  const _CompactWeather(this.w);

  @override
  Widget build(BuildContext context) {
    return Column(
      key: ValueKey('c${w.place}${w.temp}'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(w.icon, size: 28, color: Glass.accent(context)),
            const SizedBox(width: 8),
            Text('${w.temp}°',
                style: const TextStyle(fontSize: 34, height: 1, fontWeight: FontWeight.w300, color: Colors.white)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.condition,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                  Text('${w.place} · ${w.high}° / ${w.low}°',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: Color(0xBBFFFFFF))),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(height: 1, color: Colors.white.withOpacity(0.14)),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final d in w.days.take(4))
              Column(
                children: [
                  Text(DateFormat('EEE').format(d.date),
                      style: const TextStyle(fontSize: 10, color: Color(0xBBFFFFFF), letterSpacing: 0.8)),
                  const SizedBox(height: 3),
                  Icon(GlassWeatherService.iconFor(d.code, true), size: 15, color: Colors.white),
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: '${d.high}°',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white)),
                      TextSpan(text: ' ${d.low}°', style: const TextStyle(color: Color(0x99FFFFFF))),
                    ]),
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
