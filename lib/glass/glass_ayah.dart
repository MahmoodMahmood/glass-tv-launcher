/*
 * Glass theme: Quran.com's ayah of the day.
 *
 * Quran.com picks its "Verse of the Day" from a calendar built into its web
 * app (one verse per date; quran.com switches at midnight UTC, the TV at
 * local midnight). We read that same calendar from quran.com at
 * runtime (refreshed weekly), fetch the verse from the public Quran.com API,
 * and render it exactly as quran.com does: with the King Fahd Complex
 * Madinah Mushaf page font (QCF V2) for the page the verse is on, downloaded
 * once and cached on the device. Nothing from Quran.com is bundled here.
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
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'glass.dart';

class GlassAyah {
  final String key; // "39:20"
  final String surah; // "Az-Zumar"
  final String glyphs; // QCF V2 glyph codes, one per word
  final String fontFamily; // the page font, loaded at runtime
  final String translation;
  const GlassAyah(this.key, this.surah, this.glyphs, this.fontFamily, this.translation);

  /// One glyph per word (QCF fonts have no space character, so words are
  /// laid out individually with our own gap, like quran.com does).
  List<String> get words => glyphs.split(' ');
}

/// Show or hide the ayah card (Settings → Interface).
class GlassAyahSettings {
  static const _key = 'glass_ayah_enabled';
  static final ValueNotifier<bool> enabled = ValueNotifier(true);
  static Future<void> load() async =>
      enabled.value = (await SharedPreferences.getInstance()).getBool(_key) ?? true;
  static Future<void> set(bool v) async {
    enabled.value = v;
    await (await SharedPreferences.getInstance()).setBool(_key, v);
  }
}

class GlassAyahService extends ChangeNotifier {
  GlassAyahService._();
  static final GlassAyahService instance = GlassAyahService._();

  static const _scheduleKey = 'glass_ayah_schedule';
  static const _scheduleAtKey = 'glass_ayah_schedule_at';

  /// Saheeh International (Quran.com's default English, The Clear Quran,
  /// isn't served by the public API).
  static const translationId = 20;
  static const translationName = 'Saheeh International';

  GlassAyah? _ayah;
  GlassAyah? get ayah => _ayah;

  String? _forDate;
  bool _busy = false;
  Timer? _timer;
  final Set<String> _fonts = {};

  Timer? _midnight;

  void start() {
    if (_timer != null) return;
    GlassAyahSettings.load();
    _refresh();
    // Retries after failures (no network at boot, etc.).
    _timer = Timer.periodic(const Duration(minutes: 20), (_) => _refresh());
    _armMidnight();
  }

  /// The new verse appears right at local midnight.
  void _armMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1, 0, 0, 5);
    _midnight = Timer(next.difference(now), () {
      _refresh();
      _armMidnight();
    });
  }

  /// Today's date on the TV's clock, as a calendar day (the calendar's dates
  /// are plain days; quran.com reads them in UTC, we read them locally).
  static DateTime _today() {
    final n = DateTime.now();
    return DateTime.utc(n.year, n.month, n.day);
  }

  Future<void> _refresh() async {
    final today = _today();
    final tag = today.toIso8601String();
    if (_busy || (_forDate == tag && _ayah != null)) return;
    _busy = true;
    try {
      final key = await _verseKeyFor(today);
      final v = (await _getJson(Uri.https('api.quran.com', '/api/v4/verses/by_key/$key', {
        'fields': 'code_v2,page_number',
        'translations': '$translationId',
      })))['verse'] as Map<String, dynamic>;
      final page = v['page_number'] as int;
      final glyphs = (v['code_v2'] as String).trim().replaceAll(RegExp(r'\s+'), ' ');
      final translations = (v['translations'] as List?) ?? const [];
      final translation = translations.isEmpty ? '' : _plain(translations.first['text'] as String);
      final chapter = int.parse(key.split(':').first);
      final c = (await _getJson(Uri.https('api.quran.com', '/api/v4/chapters/$chapter')))['chapter'];
      final family = await _pageFont(page);
      _ayah = GlassAyah(key, c['name_simple'] as String, glyphs, family, translation);
      _forDate = tag;
      notifyListeners();
    } catch (e, s) {
      developer.log('Ayah of the day failed', error: e, stackTrace: s);
    } finally {
      _busy = false;
    }
  }

  /// Quran.com's rule: the entry for today, else the latest one before it
  /// (or the first one if today is before the calendar starts).
  static String? pickVerseKey(List<(DateTime, String)> schedule, DateTime today) {
    (DateTime, String)? prev;
    for (final e in schedule) {
      if (e.$1 == today) return e.$2;
      if (e.$1.isAfter(today)) return (prev ?? e).$2;
      prev = e;
    }
    return prev?.$2;
  }

  Future<String> _verseKeyFor(DateTime today) async {
    try {
      final key = pickVerseKey(await _schedule(), today);
      if (key != null) return key;
    } catch (e) {
      developer.log('Ayah calendar unavailable', error: e);
    }
    // Fallback: one random verse for the day (not Quran.com's pick).
    final v = (await _getJson(Uri.https('api.quran.com', '/api/v4/verses/random')))['verse'];
    return v['verse_key'] as String;
  }

  Future<List<(DateTime, String)>> _schedule() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_scheduleKey);
    final at = prefs.getInt(_scheduleAtKey) ?? 0;
    final fresh = DateTime.now().millisecondsSinceEpoch - at < const Duration(days: 7).inMilliseconds;
    if (cached != null && fresh) return parseSchedule(cached);
    try {
      final raw = await _scrapeSchedule();
      await prefs.setString(_scheduleKey, raw);
      await prefs.setInt(_scheduleAtKey, DateTime.now().millisecondsSinceEpoch);
      return parseSchedule(raw);
    } catch (_) {
      if (cached != null) return parseSchedule(cached);
      rethrow;
    }
  }

  /// `[{"date":"27/11/2026","verseKey":"39:20"},…]`, sorted by date.
  static List<(DateTime, String)> parseSchedule(String raw) {
    final list = <(DateTime, String)>[];
    for (final e in jsonDecode(raw) as List) {
      final d = (e['date'] as String).split('/').map(int.parse).toList();
      list.add((DateTime.utc(d[2], d[1], d[0]), e['verseKey'] as String));
    }
    list.sort((a, b) => a.$1.compareTo(b.$1));
    return list;
  }

  /// Finds the calendar inside quran.com's homepage scripts.
  static Future<String> _scrapeSchedule() async {
    final home = await _getText(Uri.https('quran.com', '/'));
    final chunks = RegExp(r'/_next/static/chunks/[^"\x27\s]+?\.js')
        .allMatches(home)
        .map((m) => m.group(0)!)
        .toSet()
        .toList()
      ..sort((a, b) => (b.contains('pages/index') ? 1 : 0) - (a.contains('pages/index') ? 1 : 0));
    final pattern = RegExp(r'''JSON\.parse\('(\[\{"date":"\d\d/\d\d/\d{4}","verseKey":.*?\])'\)''');
    for (final c in chunks.take(40)) {
      final js = await _getText(Uri.https('quran.com', c));
      final m = pattern.firstMatch(js);
      if (m != null) {
        parseSchedule(m.group(1)!); // validate
        return m.group(1)!;
      }
    }
    throw StateError('Verse-of-the-day calendar not found on quran.com');
  }

  /// The Madinah Mushaf font for one page (QCF V2), cached on the device.
  Future<String> _pageFont(int page) async {
    final family = 'QCF2_P$page';
    if (_fonts.contains(family)) return family;
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/quran_fonts');
    await dir.create(recursive: true);
    final file = File('${dir.path}/p$page.ttf');
    if (!await file.exists() || await file.length() < 10000) {
      final bytes = await _getBytes(Uri.https('verses.quran.com', '/fonts/quran/hafs/v2/ttf/p$page.ttf'));
      await file.writeAsBytes(bytes, flush: true);
    }
    final loader = FontLoader(family)..addFont(file.readAsBytes().then(ByteData.sublistView));
    await loader.load();
    _fonts.add(family);
    // Keep the cache small: drop page fonts unused for a month.
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path != file.path && DateTime.now().difference(f.lastModifiedSync()).inDays > 30) {
        try {
          f.deleteSync();
        } catch (_) {}
      }
    }
    return family;
  }

  static String _plain(String html) =>
      html.replaceAll(RegExp(r'<sup[^>]*>.*?</sup>'), '').replaceAll(RegExp(r'<[^>]+>'), '').trim();

  static Future<HttpClientResponse> _open(HttpClient client, Uri uri) async {
    final req = await client.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, 'GlassTVLauncher');
    final res = await req.close().timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: uri);
    return res;
  }

  static Future<String> _getText(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      return await (await _open(client, uri)).transform(utf8.decoder).join();
    } finally {
      client.close();
    }
  }

  static Future<Map<String, dynamic>> _getJson(Uri uri) async => jsonDecode(await _getText(uri)) as Map<String, dynamic>;

  static Future<Uint8List> _getBytes(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final b = BytesBuilder(copy: false);
      await for (final chunk in await _open(client, uri)) {
        b.add(chunk);
      }
      return b.takeBytes();
    } finally {
      client.close();
    }
  }
}

/// Quran.com's ayah of the day on a glass card, in the Mushaf's own font.
/// [compact] (home screen) leaves out the translation.
class GlassAyahCard extends StatefulWidget {
  final bool compact;
  const GlassAyahCard({super.key, this.compact = false});

  @override
  State<GlassAyahCard> createState() => _GlassAyahCardState();
}

class _GlassAyahCardState extends State<GlassAyahCard> {
  final _service = GlassAyahService.instance;

  static TextStyle _style(GlassAyah a, double size) => TextStyle(
        fontFamily: a.fontFamily,
        fontSize: size,
        height: 1.6,
        color: Colors.white,
        shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8)],
      );

  /// Gap between words, as a fraction of the font size (about what a
  /// printed Mushaf uses).
  static const _gap = 0.18;

  /// The largest size (in half-point steps) at which the whole verse fits in
  /// [maxLines] lines of [width], wrapping word by word like the Wrap does.
  static TextStyle _fit(GlassAyah a, double width, int maxLines, double max, double min) {
    for (var size = max; size > min; size -= 0.5) {
      final style = _style(a, size);
      final gap = size * _gap;
      var lines = 1;
      var x = 0.0;
      for (final w in a.words) {
        final tp = TextPainter(text: TextSpan(text: w, style: style), textDirection: TextDirection.rtl)..layout();
        final ww = tp.width;
        tp.dispose();
        if (x > 0 && x + gap + ww > width) {
          lines++;
          x = ww;
        } else {
          x += (x > 0 ? gap : 0) + ww;
        }
      }
      if (lines <= maxLines) return style;
    }
    return _style(a, min);
  }

  @override
  void initState() {
    super.initState();
    _service.start();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_service, GlassAyahSettings.enabled]),
      builder: (context, _) {
        final a = _service.ayah;
        if (a == null || !GlassAyahSettings.enabled.value) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 5),
          child: GlassPanel(
            radius: 16,
            tint: 0.12,
            padding: const EdgeInsets.fromLTRB(11, 5, 11, 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('${a.surah} ${a.key}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Glass.labelStyle.copyWith(fontSize: 8, letterSpacing: 1.0)),
                    ),
                    Text('آية اليوم',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(fontFamily: 'ArefRuqaa', fontSize: 13, height: 1.1, color: Glass.accent(context))),
                  ],
                ),
                const SizedBox(height: 2),
                LayoutBuilder(builder: (context, box) {
                  // Never cut a verse short: shrink until all of it fits.
                  // Sized for a big TV at living-room distance: small but clear.
                  final maxLines = widget.compact ? 4 : 6;
                  final style = _fit(a, box.maxWidth, maxLines, widget.compact ? 15 : 17, 10);
                  return Wrap(
                    textDirection: TextDirection.rtl,
                    alignment: WrapAlignment.center,
                    spacing: style.fontSize! * _gap,
                    children: [
                      for (final w in a.words) Text(w, textDirection: TextDirection.rtl, style: style),
                    ],
                  );
                }),
                if (!widget.compact && a.translation.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    a.translation,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9, height: 1.3, color: Color(0xDDFFFFFF)),
                  ),
                  const SizedBox(height: 2),
                  Text('${GlassAyahService.translationName} · quran.com',
                      style: Glass.labelStyle.copyWith(fontSize: 7, letterSpacing: 0.8)),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
