/*
 * Glass theme: today's athan and iqama times.
 *
 * Athan: the mosque's published "begins" times when a mosque page is
 * configured (GlassConfig.mosqueUrl), otherwise calculated on-device for
 * GlassConfig.latitude/longitude (ISNA: Fajr/Isha 15°, standard Asr), so
 * the widget still works offline.
 * Iqama: parsed from the mosque page, which embeds today's Masjidal times
 * (begins + jama'ah).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'glass_config.dart';

class Prayer {
  final String key;
  final String name;
  final String arabic;
  final DateTime athan;
  final DateTime? iqama;
  const Prayer(this.key, this.name, this.arabic, this.athan, this.iqama);
}

class GlassPrayerService extends ChangeNotifier with WidgetsBindingObserver {
  static const String _cacheKey = 'glass_mosque_times';

  static const _names = {
    'fajr': ('Fajr', 'الفجر'),
    'sunrise': ('Sunrise', 'الشروق'),
    'dhuhr': ('Dhuhr', 'الظهر'),
    'asr': ('Asr', 'العصر'),
    'maghrib': ('Maghrib', 'المغرب'),
    'isha': ('Isha', 'العشاء'),
  };

  final SharedPreferences _prefs;
  Timer? _ticker;
  DateTime _day = DateTime.now();
  List<Prayer> _prayers = const [];
  List<(String, String)> _jummah = const []; // (label, time)
  bool _fromMosque = false;

  GlassPrayerService(this._prefs) {
    _rebuild();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      WidgetsBinding.instance.addObserver(this);
      _fetchMosque();
      // Tick every 30s so "next prayer" and the countdown stay current.
      _ticker = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
    }
  }

  List<Prayer> get prayers => _prayers;
  List<(String, String)> get jummah => _jummah;
  bool get fromMosque => _fromMosque;

  /// The five daily prayers (no sunrise).
  List<Prayer> get salah => _prayers.where((p) => p.key != 'sunrise').toList();

  /// The prayer to highlight: normally the next one, but the previous one
  /// stays highlighted for the first 20% of the gap between the two athans
  /// (so e.g. Maghrib stays lit while people are still praying it).
  String? highlightedKey([DateTime? at]) => pickHighlight(salah, at ?? DateTime.now());

  static String? pickHighlight(List<Prayer> s, DateTime now) {
    if (s.isEmpty) return null;
    // Find previous and next athan around `now`, wrapping across midnight.
    Prayer? prev;
    Prayer? nxt;
    for (final p in s) {
      if (!p.athan.isAfter(now)) {
        prev = p;
      } else {
        nxt = p;
        break;
      }
    }
    final prevTime = prev?.athan ?? s.last.athan.subtract(const Duration(days: 1)); // yesterday's Isha
    final nextTime = nxt?.athan ?? s.first.athan.add(const Duration(days: 1)); // tomorrow's Fajr
    final prevKey = prev?.key ?? s.last.key;
    final nextKey = nxt?.key ?? s.first.key;
    final gap = nextTime.difference(prevTime).inSeconds;
    final elapsed = now.difference(prevTime).inSeconds;
    return (gap > 0 && elapsed < gap * 0.2) ? prevKey : nextKey;
  }

  /// Countdown text for the highlighted prayer, e.g. "Asr in 1h 12m",
  /// "Iqama in 8 min", or "Maghrib · prayed 5:10 PM".
  String status([DateTime? at]) {
    final now = at ?? DateTime.now();
    final key = highlightedKey(now);
    if (key == null) return '';
    final p = salah.firstWhere((p) => p.key == key);
    var athan = p.athan;
    var iqama = p.iqama;
    // After Isha the highlighted Fajr is tomorrow's.
    if (key == salah.first.key && now.isAfter(salah.last.athan)) {
      athan = athan.add(const Duration(days: 1));
      iqama = iqama?.add(const Duration(days: 1));
    }
    String span(Duration d) {
      final m = d.inMinutes + (d.inSeconds % 60 > 0 ? 1 : 0);
      if (m >= 60) return '${m ~/ 60}h ${m % 60}m';
      return '$m min';
    }

    if (athan.isAfter(now)) return '${p.name} in ${span(athan.difference(now))}';
    if (iqama != null && iqama.isAfter(now)) return 'Iqama in ${span(iqama.difference(now))}';
    return '${p.name} time';
  }

  void _tick() {
    final now = DateTime.now();
    if (now.day != _day.day) {
      _day = now;
      _rebuild();
      _fetchMosque();
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  // -------------------------------------------------------------- mosque

  Future<void> _fetchMosque() async {
    if (GlassConfig.mosqueUrl.isEmpty) return;
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final req = await client.getUrl(Uri.parse(GlassConfig.mosqueUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'GlassLauncher/1.0 (Android TV)');
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join();
      client.close();
      if (res.statusCode != 200) return;
      final parsed = parseMasjidal(body);
      if (parsed.isEmpty) return;
      final today = _dateKey(DateTime.now());
      await _prefs.setString(_cacheKey, jsonEncode({'date': today, 'times': parsed}));
      _rebuild();
      notifyListeners();
    } catch (e, s) {
      developer.log('Mosque times fetch failed', error: e, stackTrace: s);
    }
  }

  /// Pulls `{"key":"fajr",...,"begins":"06:15 AM","jamaah":"06:35 AM"}` style
  /// entries out of the page (they sit, JSON-escaped, in the Next.js payload).
  static List<Map<String, String>> parseMasjidal(String html) {
    final text = html.replaceAll(r'\"', '"');
    final entry = RegExp(r'\{"key":"([^"]+)","name":"([^"]+)"(?:,"sublabel":"([^"]*)")?[^{}]*?"begins":"([^"]*)","jamaah":"([^"]*)"');
    final out = <Map<String, String>>[];
    final seen = <String>{};
    for (final m in entry.allMatches(text)) {
      final key = m.group(1)!;
      if (!seen.add(key)) continue;
      out.add({
        'key': key,
        'name': m.group(2)!,
        'sub': m.group(3) ?? '',
        'begins': m.group(4)!,
        'jamaah': m.group(5)!,
      });
    }
    return out;
  }

  // ------------------------------------------------------------ assemble

  void _rebuild() {
    final now = DateTime.now();
    if (!GlassConfig.hasPrayerLocation) {
      _prayers = const [];
      _jummah = const [];
      return;
    }
    final calc = calculate(now, latitude: GlassConfig.latitude!, longitude: GlassConfig.longitude!);
    Map<String, Map<String, dynamic>> mosque = {};
    final cached = _prefs.getString(_cacheKey);
    if (cached != null) {
      try {
        final j = jsonDecode(cached) as Map<String, dynamic>;
        if (j['date'] == _dateKey(now)) {
          for (final t in (j['times'] as List).cast<Map<String, dynamic>>()) {
            mosque[t['key'] as String] = t;
          }
        }
      } catch (_) {}
    }
    _fromMosque = mosque.containsKey('fajr');

    final list = <Prayer>[];
    for (final key in ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha']) {
      final m = mosque[key];
      final athan = _parseTime(m?['begins'] as String?, now) ?? calc[key]!;
      final iqama = _parseTime(m?['jamaah'] as String?, now);
      final (name, arabic) = _names[key]!;
      list.add(Prayer(key, name, arabic, athan, iqama));
    }
    _prayers = list;

    _jummah = jummahFrom(mosque.values, GlassConfig.mosqueTag);
  }

  /// The Jumu'ah times of the mosque tagged [tag] (or the first listed).
  static List<(String, String)> jummahFrom(Iterable<Map<String, dynamic>> rows, String tag) {
    final all = rows
        .where((r) => (r['key'] as String? ?? '').startsWith('jummah') || r['name'] == 'Jummah')
        .toList();
    final t = tag.toLowerCase();
    final mine = all.where((r) =>
        t.isNotEmpty && ((r['sub'] as String? ?? '').toLowerCase() == t || r['key'] == 'jummah-$t'));
    final pick = mine.isNotEmpty ? mine.first : (all.isNotEmpty ? all.first : null);
    if (pick == null) return const [];
    return [
      ('Jumu‘ah 1', pick['begins'] as String? ?? ''),
      ('Jumu‘ah 2', pick['jamaah'] as String? ?? ''),
    ].where((j) => j.$2.isNotEmpty).toList();
  }

  static String _dateKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  static DateTime? _parseTime(String? s, DateTime day) {
    if (s == null) return null;
    final m = RegExp(r'^\s*(\d{1,2}):(\d{2})\s*([AaPp][Mm])?\s*$').firstMatch(s);
    if (m == null) return null;
    var h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    final ap = m.group(3)?.toUpperCase();
    if (ap == 'PM' && h < 12) h += 12;
    if (ap == 'AM' && h == 12) h = 0;
    return DateTime(day.year, day.month, day.day, h, min);
  }

  // --------------------------------------------------------- calculation
  // Based on the PrayTimes.org algorithm (public domain description).

  static Map<String, DateTime> calculate(DateTime day,
      {required double latitude, required double longitude, double fajrAngle = 15, double ishaAngle = 15}) {
    final tz = DateTime(day.year, day.month, day.day, 12).timeZoneOffset.inMinutes / 60.0;
    final jDate = _julian(day.year, day.month, day.day) - longitude / (15 * 24);

    double dtr(double d) => d * math.pi / 180;
    double rtd(double r) => r * 180 / math.pi;
    double fix(double a, double b) {
      a = a - b * (a / b).floor();
      return a < 0 ? a + b : a;
    }

    (double, double) sun(double jd) {
      final d = jd - 2451545.0;
      final g = fix(357.529 + 0.98560028 * d, 360);
      final q = fix(280.459 + 0.98564736 * d, 360);
      final l = fix(q + 1.915 * math.sin(dtr(g)) + 0.020 * math.sin(dtr(2 * g)), 360);
      final e = 23.439 - 0.00000036 * d;
      final ra = fix(rtd(math.atan2(math.cos(dtr(e)) * math.sin(dtr(l)), math.cos(dtr(l)))) / 15, 24);
      final eqt = q / 15 - ra;
      final decl = rtd(math.asin(math.sin(dtr(e)) * math.sin(dtr(l))));
      return (decl, eqt);
    }

    double midDay(double t) => fix(12 - sun(jDate + t).$2, 24);

    double angleTime(double angle, double t, {bool ccw = false}) {
      final decl = sun(jDate + t).$1;
      final noon = midDay(t);
      final x = (-math.sin(dtr(angle)) - math.sin(dtr(decl)) * math.sin(dtr(latitude))) /
          (math.cos(dtr(decl)) * math.cos(dtr(latitude)));
      final tt = rtd(math.acos(x.clamp(-1.0, 1.0))) / 15;
      return noon + (ccw ? -tt : tt);
    }

    double asrTime(double factor, double t) {
      final decl = sun(jDate + t).$1;
      final angle = -rtd(math.atan(1 / (factor + math.tan(dtr((latitude - decl).abs())))));
      return angleTime(angle, t);
    }

    // Two refinement passes starting from rough guesses (hours).
    var t = {'fajr': 5.0, 'sunrise': 6.0, 'dhuhr': 12.0, 'asr': 13.0, 'maghrib': 18.0, 'isha': 18.0};
    for (var i = 0; i < 2; i++) {
      t = {
        'fajr': angleTime(fajrAngle, t['fajr']! / 24, ccw: true),
        'sunrise': angleTime(0.833, t['sunrise']! / 24, ccw: true),
        'dhuhr': midDay(t['dhuhr']! / 24),
        'asr': asrTime(1, t['asr']! / 24),
        'maghrib': angleTime(0.833, t['maghrib']! / 24),
        'isha': angleTime(ishaAngle, t['isha']! / 24),
      };
    }

    return t.map((k, v) {
      final hours = v + tz - longitude / 15;
      final minutes = (hours * 60).round();
      return MapEntry(k, DateTime(day.year, day.month, day.day).add(Duration(minutes: minutes)));
    });
  }

  static double _julian(int year, int month, int day) {
    if (month <= 2) {
      year -= 1;
      month += 12;
    }
    final a = (year / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (year + 4716)).floor() + (30.6001 * (month + 1)).floor() + day + b - 1524.5;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }
}
