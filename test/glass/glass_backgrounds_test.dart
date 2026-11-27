import 'package:flauncher/glass/glass_backgrounds.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses slideshow entries with optional video, effects and layout', () {
    final list = GlassBackground.parse(
      'a.jpg|a_blur.jpg||snow+glints|left; b.jpg|b_blur.jpg|b.mp4||right ;c.jpg',
    );
    expect(list, hasLength(3));

    expect(list[0].image, 'a.jpg');
    expect(list[0].blurred, 'a_blur.jpg');
    expect(list[0].video, isNull);
    expect(list[0].snow, isTrue);
    expect(list[0].glints, isTrue);
    expect(list[0].mirrored, isFalse);

    expect(list[1].video, 'b.mp4');
    expect(list[1].snow, isFalse);
    expect(list[1].mirrored, isTrue);

    expect(list[2].image, 'c.jpg');
    expect(list[2].blurred, isNull);
    expect(list[2].video, isNull);
    expect(list[2].mirrored, isFalse);
    expect(list[2].accent, isNull);
  });

  test('reads an optional accent colour', () {
    final list = GlassBackground.parse('a.jpg|||||FF8FBF;b.jpg|||||#8ec5ff;c.jpg|||||nope');
    expect(list[0].accent, const Color(0xFFFF8FBF));
    expect(list[1].accent, const Color(0xFF8EC5FF));
    expect(list[2].accent, isNull);
  });

  test('skips empty entries and accepts comma-separated effects', () {
    final list = GlassBackground.parse(';;x.jpg|||snow,glints;');
    expect(list, hasLength(1));
    expect(list.single.snow, isTrue);
    expect(list.single.glints, isTrue);
  });
}
