# Glass TV Launcher

A frosted-glass home screen for Android TV / Fire TV, built on
[LTvLauncher](https://github.com/leanbitlab-org/LtvLauncher) (itself a fork
of [FLauncher](https://gitlab.com/flauncher/flauncher)). No ads, no
sponsored rows, fully open source. Everything from upstream still works;
see [README-LTvLauncher.md](README-LTvLauncher.md).

## What the Glass theme adds

- **Your photo as the backdrop**, with glass panels placed around the
  people in it, so nobody gets covered.
- **A living background**: gentle snowfall with depth, plus optional
  sparkles on shiny spots in the photo.
- **Background slideshow**: rotate through several photos (every 5 min to
  1 hour). A background can also be a looping video of the photo brought to
  life (leaves moving, grass waving); see
  [`tools/backgrounds`](tools/backgrounds/README.md) for a way to make one
  that keeps the people exactly as photographed.
- **Panels that follow the photo**: each background picks which side the
  clock and prayers sit on, and the panels glide across when the slide
  changes, crossfading with the picture. Each background can also set its
  own accent colour (highlighted prayer, greeting, focus glow), which fades
  along with the photo.
- **Salam in Ruq'ah calligraphy** (Aref Ruqaa, OFL), large clock and date.
- **Prayer times**: all five, with the most relevant one highlighted (the
  next prayer, or the previous one for the first 20% of the gap). Calculated
  on-device (ISNA), or taken from your mosque's page (athan + iqama) when it
  embeds Masjidal times. Jumu'ah on Fridays.
- **Ayah of the day**: the same verse as Quran.com's "Verse of the Day",
  rendered in the King Fahd Complex Madinah Mushaf page font (QCF V2), just
  as quran.com shows it, with the Saheeh International translation in the
  screensaver. The calendar, verse and page font are fetched from
  quran.com / api.quran.com at runtime and cached on the TV; nothing from
  Quran.com is bundled in this repo. Can be turned off in Settings.
- **Weather** from [Open-Meteo](https://open-meteo.com) (free, no key):
  now, today's high/low and 4 days ahead. °C or °F.
- **Screensaver**: after a few idle minutes on the home screen, it fades to
  a clean version of the page (no tiles). Any button wakes it. Fire OS 8.1+
  doesn't let apps replace Amazon's Ambient screensaver, so it's built into
  the launcher instead.
- Custom "leaf" tile shape, warm focus glow, one-column app rail.

Settings → Interface has toggles for the animated wallpaper, the screensaver
delay (2–30 min or off), the slideshow interval, "Next background", the
ayah of the day, and the weather city/unit.

## Set it up with Claude Code (guided)

[`.claude/commands/setup-tv.md`](.claude/commands/setup-tv.md) is an
interactive prompt that walks you through the whole thing: ADB setup,
choosing which apps to keep or remove, debloating (with an undo script),
installing this launcher, and making it yours with your photo, city, local
mosque and screensaver. Clone this repo, run `claude` inside it and type
`/setup-tv`, or paste the file into any Claude Code session.

## Building

Needs Flutter 3.24.x and Java 21.

```bash
cp glass.local.env.example glass.local.env   # optional: your city, location, mosque, photo
./build_tv.sh
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

`glass.local.env` and your photos stay out of git. Without it you get the
bundled warm landscape, and the prayer panel stays hidden until a location
is set. The release build installs next to the stock LTvLauncher as
`com.leanbitlab.ltvL.glass`. Signing reads `storeFile`, `storePassword`,
`keyAlias` and `keyPassword` from `android/local.properties`.

The panel positions in `lib/flauncher.dart` (`_glassLayout`) and the sparkle
spots in `lib/glass/glass.dart` (`Glass.glints`) are tuned for a 960×540
logical TV screen and one particular photo; adjust them for yours.

### Fire TV tips

- Fire OS won't let you pick a third-party launcher. A "Home button"
  accessibility helper (e.g. Home on Fire) can redirect Home to it.
- The screensaver runs until the TV's own sleep timer. If the TV turns the
  screen off before the screensaver starts, raise the screen-off timeout:
  `adb shell settings put system screen_off_timeout 1260000`.

## License

GPL-3.0, same as upstream ([LICENSE](LICENSE)). The Aref Ruqaa font is under
the SIL Open Font License ([assets/fonts/OFL-ArefRuqaa.txt](assets/fonts/OFL-ArefRuqaa.txt)).
