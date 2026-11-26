/*
 * Glass theme: built-in weather from Open-Meteo (free, no account, no key).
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

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'glass_config.dart';

class GlassWeather {
  final String place;
  final int temp;
  final int high;
  final int low;
  final int code;
  final bool isDay;
  final int humidity;
  final DateTime? sunrise;
  final DateTime? sunset;
  final String unit;
  final List<GlassForecastDay> days;

  const GlassWeather({
    required this.place,
    required this.temp,
    required this.high,
    required this.low,
    required this.code,
    required this.isDay,
    required this.humidity,
    required this.sunrise,
    required this.sunset,
    required this.unit,
    required this.days,
  });

  String get condition => GlassWeatherService.describe(code);
  IconData get icon => GlassWeatherService.iconFor(code, isDay);
}

class GlassForecastDay {
  final DateTime date;
  final int high;
  final int low;
  final int code;
  const GlassForecastDay(this.date, this.high, this.low, this.code);
}

/// Fetches current conditions for a city the user typed in Settings.
/// Only the city name (for geocoding) and its coordinates leave the TV.
class GlassWeatherService extends ChangeNotifier with WidgetsBindingObserver {
  static const _cityKey = 'glass_weather_city';
  static const _unitKey = 'glass_weather_unit';

  final SharedPreferences _prefs;
  Timer? _timer;
  GlassWeather? _weather;
  String _city;
  String _unit;
  bool _loading = false;
  String? _error;

  GlassWeatherService(this._prefs)
      : _city = _prefs.getString(_cityKey) ?? GlassConfig.city,
        _unit = _prefs.getString(_unitKey) ?? 'celsius' {
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      WidgetsBinding.instance.addObserver(this);
      refresh();
      _timer = Timer.periodic(const Duration(minutes: 30), (_) => refresh());
    }
  }

  GlassWeather? get weather => _weather;
  String get city => _city;
  String get unit => _unit;
  bool get loading => _loading;
  String? get error => _error;
  bool get hasCity => _city.trim().isNotEmpty;

  Future<void> setCity(String city) async {
    _city = city.trim();
    await _prefs.setString(_cityKey, _city);
    _weather = null;
    notifyListeners();
    await refresh();
  }

  Future<void> setUnit(String unit) async {
    _unit = unit;
    await _prefs.setString(_unitKey, unit);
    await refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final age = _weather == null ? null : DateTime.now().difference(_fetchedAt ?? DateTime(2000));
      if (age == null || age > const Duration(minutes: 20)) refresh();
    }
  }

  DateTime? _fetchedAt;

  Future<void> refresh() async {
    if (!hasCity || _loading) return;
    _loading = true;
    try {
      // "Springfield, Illinois" -> look up "Springfield", prefer the Illinois match.
      final parts = _city.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
      final name = parts.first;
      final region = parts.length > 1 ? parts.sublist(1).join(' ').toLowerCase() : null;
      final geo = await _getJson(Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': name,
        'count': region == null ? '1' : '20',
        'language': 'en',
        'format': 'json',
      }));
      final results = ((geo['results'] as List?) ?? const []).cast<Map<String, dynamic>>();
      if (results.isEmpty) {
        _error = 'City not found';
        _weather = null;
        return;
      }
      bool matches(Map<String, dynamic> r) {
        if (region == null) return true;
        for (final key in ['admin1', 'admin2', 'country', 'country_code']) {
          final v = (r[key] as String?)?.toLowerCase();
          if (v != null && v.isNotEmpty && (region.contains(v) || v.startsWith(region))) return true;
        }
        return false;
      }
      final place = results.firstWhere(matches, orElse: () => results.first);
      final lat = (place['latitude'] as num).toDouble();
      final lon = (place['longitude'] as num).toDouble();

      final data = await _getJson(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': lat.toStringAsFixed(3),
        'longitude': lon.toStringAsFixed(3),
        'current': 'temperature_2m,weather_code,is_day,relative_humidity_2m',
        'daily': 'temperature_2m_max,temperature_2m_min,weather_code,sunrise,sunset',
        'forecast_days': '5',
        'timezone': 'auto',
        'temperature_unit': _unit,
      }));

      final current = data['current'] as Map<String, dynamic>;
      final daily = data['daily'] as Map<String, dynamic>;
      int at(String k, int i) => ((daily[k] as List)[i] as num).round();
      final dates = (daily['time'] as List).cast<String>();

      _weather = GlassWeather(
        place: place['name'] as String? ?? _city,
        temp: (current['temperature_2m'] as num).round(),
        code: (current['weather_code'] as num).toInt(),
        isDay: (current['is_day'] as num?)?.toInt() != 0,
        humidity: (current['relative_humidity_2m'] as num?)?.round() ?? 0,
        high: at('temperature_2m_max', 0),
        low: at('temperature_2m_min', 0),
        sunrise: DateTime.tryParse((daily['sunrise'] as List).first as String),
        sunset: DateTime.tryParse((daily['sunset'] as List).first as String),
        unit: _unit == 'fahrenheit' ? '°F' : '°C',
        days: [
          for (var i = 1; i < dates.length; i++)
            GlassForecastDay(DateTime.parse(dates[i]), at('temperature_2m_max', i),
                at('temperature_2m_min', i), at('weather_code', i)),
        ],
      );
      _fetchedAt = DateTime.now();
      _error = null;
    } catch (e, s) {
      developer.log('Glass weather fetch failed', error: e, stackTrace: s);
      _error = 'Weather unavailable';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  static Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: uri);
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  /// WMO weather interpretation codes.
  static String describe(int code) {
    if (code == 0) return 'Clear';
    if (code == 1) return 'Mostly clear';
    if (code == 2) return 'Partly cloudy';
    if (code == 3) return 'Cloudy';
    if (code == 45 || code == 48) return 'Fog';
    if (code >= 51 && code <= 57) return 'Drizzle';
    if (code >= 61 && code <= 67) return 'Rain';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code >= 80 && code <= 82) return 'Showers';
    if (code == 85 || code == 86) return 'Snow showers';
    if (code >= 95) return 'Thunderstorm';
    return 'Weather';
  }

  static IconData iconFor(int code, bool isDay) {
    if (code == 0 || code == 1) return isDay ? Icons.wb_sunny_rounded : Icons.nightlight_round;
    if (code == 2) return isDay ? Icons.wb_cloudy_outlined : Icons.nights_stay_outlined;
    if (code == 3) return Icons.cloud_rounded;
    if (code == 45 || code == 48) return Icons.foggy;
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return Icons.water_drop_rounded;
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) return Icons.ac_unit_rounded;
    if (code >= 95) return Icons.thunderstorm_rounded;
    return Icons.wb_cloudy_outlined;
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }
}
