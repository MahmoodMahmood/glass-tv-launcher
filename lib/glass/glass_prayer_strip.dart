/*
 * Glass theme: today's five prayers (athan + mosque iqama) as a glass panel.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import 'glass.dart';
import 'glass_config.dart';
import 'glass_prayer_service.dart';

/// "MOSQUE · PLACE" (or whichever of the two is configured).
String _sourceLabel(GlassPrayerService service) => [
      if (service.fromMosque && GlassConfig.mosqueTag.isNotEmpty) GlassConfig.mosqueTag.toUpperCase(),
      if (GlassConfig.placeLabel.isNotEmpty) GlassConfig.placeLabel.toUpperCase(),
    ].join(' · ');

class GlassPrayerStrip extends StatelessWidget {
  const GlassPrayerStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final fmt = DateFormat(use24h ? 'HH:mm' : 'h:mm');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Consumer<GlassPrayerService>(
        builder: (context, service, _) {
          final highlighted = service.highlightedKey();
          final isFriday = DateTime.now().weekday == DateTime.friday;
          return GlassPanel(
            radius: 22,
            tint: 0.12,
            padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
            child: Row(
              children: [
                SizedBox(
                  width: 128,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('أوقات الصلاة',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(fontFamily: 'ArefRuqaa', fontSize: 20, height: 1.1, color: Glass.accent(context))),
                      const SizedBox(height: 2),
                      Text(
                        _sourceLabel(service),
                        style: Glass.labelStyle.copyWith(fontSize: 9, letterSpacing: 1.6),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        service.status(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                for (final p in service.salah)
                  Expanded(
                    child: _PrayerCell(
                      prayer: p,
                      fmt: fmt,
                      highlighted: p.key == highlighted,
                      jummah: (isFriday && p.key == 'dhuhr') ? service.jummah : const [],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PrayerCell extends StatelessWidget {
  final Prayer prayer;
  final DateFormat fmt;
  final bool highlighted;
  final List<(String, String)> jummah;

  const _PrayerCell({required this.prayer, required this.fmt, required this.highlighted, required this.jummah});

  String _short(String t) => t.replaceFirst(RegExp(r'^0'), '').replaceAll(RegExp(r'\s?[AP]M$'), '');

  @override
  Widget build(BuildContext context) {
    final isJummah = jummah.isNotEmpty;
    final mainColor = highlighted ? Colors.white : const Color(0xE6FFFFFF);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: ShapeDecoration(
        shape: RoundedRectangleBorder(borderRadius: Glass.leaf(16, 6)),
        gradient: highlighted
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Glass.accent(context).withOpacity(0.55), Glass.accentDeep(context).withOpacity(0.35)],
              )
            : null,
        shadows: highlighted
            ? [BoxShadow(color: Glass.accent(context).withOpacity(0.35), blurRadius: 18, spreadRadius: -2)]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                isJummah ? 'Jumu‘ah' : prayer.name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: highlighted ? Colors.white : Glass.accent(context),
                ),
              ),
              const SizedBox(width: 6),
              Text(isJummah ? 'الجمعة' : prayer.arabic,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: 'ArefRuqaa',
                    fontSize: 13,
                    height: 1.0,
                    color: highlighted ? Colors.white : const Color(0xB3FFFFFF),
                  )),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            isJummah ? _short(jummah.first.$2) : fmt.format(prayer.athan),
            style: TextStyle(
              fontSize: 22,
              height: 1.1,
              fontWeight: highlighted ? FontWeight.w500 : FontWeight.w300,
              color: mainColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            isJummah
                ? (jummah.length > 1 ? '2nd ${_short(jummah[1].$2)}' : '')
                : (prayer.iqama != null ? 'Iqama ${fmt.format(prayer.iqama!)}' : 'Athan'),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: highlighted ? Colors.white : const Color(0xB3FFFFFF),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Vertical version for the side column: one row per prayer.
class GlassPrayerList extends StatelessWidget {
  const GlassPrayerList({super.key});

  @override
  Widget build(BuildContext context) {
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final fmt = DateFormat(use24h ? 'HH:mm' : 'h:mm');
    return Consumer<GlassPrayerService>(
      builder: (context, service, _) {
        if (service.salah.isEmpty) return const SizedBox.shrink(); // no location configured
        final highlighted = service.highlightedKey();
        final isFriday = DateTime.now().weekday == DateTime.friday;
        return GlassPanel(
          radius: 22,
          tint: 0.12,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('أوقات الصلاة',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(fontFamily: 'ArefRuqaa', fontSize: 20, height: 1.1, color: Glass.accent(context))),
                      Text(_sourceLabel(service),
                          style: Glass.labelStyle.copyWith(fontSize: 8.5, letterSpacing: 1.4)),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: Text(service.status(),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final p in service.salah)
                _PrayerRow(
                  prayer: p,
                  fmt: fmt,
                  highlighted: p.key == highlighted,
                  jummah: (isFriday && p.key == 'dhuhr') ? service.jummah : const [],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PrayerRow extends StatelessWidget {
  final Prayer prayer;
  final DateFormat fmt;
  final bool highlighted;
  final List<(String, String)> jummah;
  const _PrayerRow({required this.prayer, required this.fmt, required this.highlighted, required this.jummah});

  String _short(String t) => t.replaceFirst(RegExp(r'^0'), '').replaceAll(RegExp(r'\s?[AP]M$'), '');

  @override
  Widget build(BuildContext context) {
    final isJummah = jummah.isNotEmpty;
    final dim = highlighted ? Colors.white : const Color(0xB3FFFFFF);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.symmetric(vertical: 1.5),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: ShapeDecoration(
        shape: RoundedRectangleBorder(borderRadius: Glass.leaf(14, 5)),
        gradient: highlighted
            ? LinearGradient(colors: [Glass.accent(context).withOpacity(0.55), Glass.accentDeep(context).withOpacity(0.30)])
            : null,
        shadows: highlighted ? [BoxShadow(color: Glass.accent(context).withOpacity(0.30), blurRadius: 16, spreadRadius: -2)] : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(isJummah ? 'Jumu‘ah' : prayer.name,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: highlighted ? Colors.white : Glass.accent(context))),
          ),
          SizedBox(
            width: 46,
            child: Text(isJummah ? 'الجمعة' : prayer.arabic,
                textDirection: TextDirection.rtl,
                style: TextStyle(fontFamily: 'ArefRuqaa', fontSize: 14, height: 1.0, color: dim)),
          ),
          const Spacer(),
          Text(isJummah ? _short(jummah.first.$2) : fmt.format(prayer.athan),
              style: TextStyle(
                fontSize: 18,
                fontWeight: highlighted ? FontWeight.w600 : FontWeight.w300,
                color: Colors.white,
                fontFeatures: const [FontFeature.tabularFigures()],
              )),
          const SizedBox(width: 8),
          SizedBox(
            width: 66,
            child: Text(
              isJummah
                  ? (jummah.length > 1 ? '2nd ${_short(jummah[1].$2)}' : '')
                  : (prayer.iqama != null ? 'Iqama ${fmt.format(prayer.iqama!)}' : ''),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: dim,
                  fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ],
      ),
    );
  }
}
