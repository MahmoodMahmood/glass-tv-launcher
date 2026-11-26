import 'dart:io';

import 'package:flauncher/glass/glass_prayer_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('calculated times are in order and Dhuhr sits at solar noon', () {
    final day = DateTime(2026, 3, 20);
    final tz = DateTime(day.year, day.month, day.day, 12).timeZoneOffset.inMinutes / 60.0;
    // A point on this machine's time-zone meridian, so solar noon ≈ 12:00 local.
    final t = GlassPrayerService.calculate(day, latitude: 40, longitude: tz * 15);
    final order = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'];
    for (var i = 1; i < order.length; i++) {
      expect(t[order[i]]!.isAfter(t[order[i - 1]]!), isTrue, reason: '${order[i - 1]} < ${order[i]}');
    }
    final noon = DateTime(day.year, day.month, day.day, 12);
    expect(t['dhuhr']!.difference(noon).inMinutes.abs(), lessThanOrEqualTo(17)); // equation of time
    // Around the equinox, day length ≈ 12 h.
    expect((t['maghrib']!.difference(t['sunrise']!).inMinutes - 12 * 60).abs(), lessThanOrEqualTo(20));
  });

  test('parses Masjidal times embedded in a mosque page', () {
    final html = File('test/glass/masjidal_sample.html').readAsStringSync();
    final rows = GlassPrayerService.parseMasjidal(html);
    final fajr = rows.firstWhere((r) => r['key'] == 'fajr');
    expect(fajr['begins'], '05:40 AM');
    expect(fajr['jamaah'], '06:00 AM');
    expect(rows.where((r) => r['name'] == 'Jummah').length, 2);

    expect(GlassPrayerService.jummahFrom(rows, 'ABC'), [('Jumu‘ah 1', '12:30 PM'), ('Jumu‘ah 2', '01:45 PM')]);
    expect(GlassPrayerService.jummahFrom(rows, 'XYZ').first.$2, '01:00 PM');
    expect(GlassPrayerService.jummahFrom(rows, '').first.$2, '12:30 PM'); // first listed
  });

  test('highlights previous prayer for first 20% of the gap, else next', () {
    final d = DateTime(2026, 3, 20);
    DateTime at(int h, int m) => DateTime(d.year, d.month, d.day, h, m);
    final salah = [
      Prayer('fajr', 'Fajr', '', at(5, 40), null),
      Prayer('dhuhr', 'Dhuhr', '', at(12, 10), null),
      Prayer('asr', 'Asr', '', at(15, 5), null),
      Prayer('maghrib', 'Maghrib', '', at(17, 20), null),
      Prayer('isha', 'Isha', '', at(18, 40), null),
    ];
    String? h(int hh, int mm) => GlassPrayerService.pickHighlight(salah, at(hh, mm));
    expect(h(17, 25), 'maghrib'); // 5 min into an 80 min gap
    expect(h(17, 45), 'isha'); // 25 min in: past 20%
    expect(h(3, 0), 'fajr');
    expect(h(19, 0), 'isha'); // just after Isha
    expect(h(23, 0), 'fajr'); // late night → tomorrow's Fajr
  });
}
