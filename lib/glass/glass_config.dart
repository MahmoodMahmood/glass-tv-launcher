/*
 * Glass theme: build-time configuration.
 *
 * Location, mosque and wallpaper are passed at build time with
 * --dart-define (build_tv.sh reads them from a private, gitignored
 * glass.local.env). Nothing personal lives in the source.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

class GlassConfig {
  GlassConfig._();

  /// Default weather city, e.g. "Springfield, Illinois". Can be changed in
  /// Settings → Interface → Weather. Empty = ask the user.
  static const String city = String.fromEnvironment('GLASS_CITY');

  /// Where to calculate prayer times. Leave empty to hide the prayer panel.
  static const String _lat = String.fromEnvironment('GLASS_LAT');
  static const String _lng = String.fromEnvironment('GLASS_LNG');
  static double? get latitude => double.tryParse(_lat);
  static double? get longitude => double.tryParse(_lng);
  static bool get hasPrayerLocation => latitude != null && longitude != null;

  /// Optional: a mosque web page that embeds today's Masjidal times
  /// (`{"key":"fajr",...,"begins":"06:15 AM","jamaah":"06:35 AM"}`).
  /// Gives the mosque's own athan + iqama times.
  static const String mosqueUrl = String.fromEnvironment('GLASS_MOSQUE_URL');

  /// Short mosque name for the panel header; also picks that mosque's
  /// Jumu'ah entry when the page lists several.
  static const String mosqueTag = String.fromEnvironment('GLASS_MOSQUE_TAG');

  /// Short place name for the panel header, e.g. "SPRINGFIELD".
  static const String placeLabel = String.fromEnvironment('GLASS_PLACE_LABEL');

  /// Bundled wallpaper (asset path) and its pre-blurred copy for the glass
  /// panels (960×540, Gaussian blur σ≈20).
  static const String wallpaper =
      String.fromEnvironment('GLASS_WALLPAPER', defaultValue: 'assets/wallpapers/warm_landscape.jpg');
  static const String wallpaperBlurred =
      String.fromEnvironment('GLASS_WALLPAPER_BLUR', defaultValue: 'assets/wallpapers/warm_landscape_blur.jpg');

  /// Sparkle the ornaments listed in Glass.glints (positions belong to one
  /// particular photo, so off unless that photo is in use).
  static const bool photoGlints = bool.fromEnvironment('GLASS_PHOTO_GLINTS');

  /// Several backgrounds for a slideshow, replacing GLASS_WALLPAPER*:
  /// `image|blurred|video|effects|layout|accent;…`
  /// video (a looping .mp4 over the photo), effects (`snow`, `glints`),
  /// layout (`left` or `right`: which side the clock and prayers go) and
  /// accent (RGB hex, e.g. `FF8FBF`) are optional; join effects with `+`.
  /// Example:
  /// `assets/wallpapers/winter.jpg|assets/wallpapers/winter_blur.jpg||snow+glints;`
  /// `assets/wallpapers/park.jpg|assets/wallpapers/park_blur.jpg|assets/wallpapers/park.mp4||right|8EC5FF`
  static const String backgrounds = String.fromEnvironment('GLASS_BACKGROUNDS');
}
