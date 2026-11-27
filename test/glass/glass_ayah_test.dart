import 'package:flauncher/glass/glass_ayah.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Same shape as the calendar in quran.com's homepage script.
  const raw = '[{"date":"02/01/2026","verseKey":"2:2"},'
      '{"date":"01/01/2026","verseKey":"1:2"},'
      '{"date":"05/01/2026","verseKey":"2:21"}]';

  test('parses and sorts the verse-of-the-day calendar', () {
    final s = GlassAyahService.parseSchedule(raw);
    expect(s.map((e) => e.$2), ['1:2', '2:2', '2:21']);
    expect(s.first.$1, DateTime.utc(2026, 1, 1));
  });

  test('picks like quran.com: exact day, else the latest earlier one', () {
    final s = GlassAyahService.parseSchedule(raw);
    expect(GlassAyahService.pickVerseKey(s, DateTime.utc(2026, 1, 2)), '2:2');
    expect(GlassAyahService.pickVerseKey(s, DateTime.utc(2026, 1, 4)), '2:2');
    expect(GlassAyahService.pickVerseKey(s, DateTime.utc(2026, 1, 9)), '2:21');
    expect(GlassAyahService.pickVerseKey(s, DateTime.utc(2025, 12, 31)), '1:2');
    expect(GlassAyahService.pickVerseKey(const [], DateTime.utc(2026, 1, 1)), isNull);
  });
}
