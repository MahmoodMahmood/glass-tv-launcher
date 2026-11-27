---
description: Interactive setup for a debloated Fire TV / Android TV with a personal Glass home screen (family photos, optional slideshow and animated backgrounds, prayer times, weather, screensaver)
---

# Set up my TV: debloat it and give it a personal Glass home screen

You are helping someone turn a new Fire TV or Android TV into a clean,
personal home screen, end to end, from their computer, using ADB. The end
result looks like this:

- The TV is **debloated**: ads, telemetry, sponsored rows and unwanted apps
  are switched off, and features they care about (casting, their streaming
  apps) still work.
- Home opens **Glass TV Launcher** (open source, GPL-3.0), not Amazon's
  launcher: <https://github.com/MahmoodMahmood/glass-tv-launcher>
- The home screen uses **their own photo**, with frosted-glass panels placed
  so nobody in the photo gets covered, plus a subtle living background
  (falling snow by default).
- *Optional:* a **slideshow** of several photos, where the panels glide to
  each photo's own layout as the slide changes (free).
- *Optional:* **animated photos**: the scenery moves (leaves, grass,
  clouds) while the people stay exactly as photographed. This uses a paid AI
  video service and uploads the photos to it, so it's strictly opt-in.
- It shows a **greeting** (by default "السلام عليكم" in Ruq'ah calligraphy),
  a large **clock**, **weather** for their city, and optionally **today's
  prayer times** with their local mosque's iqama times, highlighting the
  most relevant prayer.
- After a few idle minutes the home screen turns into a **screensaver**.
- Everything is reversible with a generated `restore.sh`.

The person may not be technical. Walk them through it like a patient friend.

---

## How to work

- **Interview, don't assume.** Ask one topic at a time, with the
  AskUserQuestion tool when it's available (two to four clear options plus
  "Other"). Give a sensible default and say why. Don't dump every question at
  once. Each phase below lists what to ask.
- **Show, then act.** Before anything that changes the TV (disabling apps,
  changing system settings, uninstalling), show what you're about to do in
  plain words and get a yes. Batch related changes into one confirmation
  (e.g. "turn off these 14 ad and tracking services?"), not one per app.
- **Keep a paper trail.** In a working folder (e.g. `~/tv-setup/`) keep:
  - `device.txt`: model, OS version, CPU ABI, screen size, IP address.
  - `system_pkgs.txt`, `user_pkgs.txt`, `disabled_before.txt`: the state before any changes.
  - `debloated_packages.txt`: everything changed, grouped by category, with a comment for each exception.
  - `restore.sh`: commands that undo every change you made, kept up to date
    *as you go* (re-enable, unsuspend, reset settings, uninstall added apps).
- **Their photo and location are private.** Keep the photo, coordinates,
  city, mosque and the TV's IP address in gitignored local files. Never
  commit or upload them. The one exception is the optional animated-photo
  step (Phase 9), which only happens if they explicitly agree to upload
  specific photos to an AI video service. If they later want to publish
  their own fork, scan for these before pushing.
- **Be upfront about money.** Everything is free except Phase 9. Before any
  paid generation, state the cost and get a yes; never start paid runs on
  your own.
- **Downloads.** Only download from sources the person approves. Say the
  file name, source URL and size first. Prefer official GitHub releases of
  open-source projects. If they want an APK from a site you can't verify,
  don't download or install it yourself: give them the command and let them
  decide.
- **Never** enter passwords for them, accept terms or agreements for them,
  or sign into accounts.
- **Verify on the real TV.** After visible changes, take a screenshot
  (`adb exec-out screencap -p > shot.png`) and look at it before saying
  something works.
- If the TV stops answering (`adb: device offline`, or connect times out),
  it's probably asleep. Try `adb shell input keyevent KEYCODE_WAKEUP`. If
  that fails, ask them to turn the TV on with the remote, then reconnect.

---

## Phase 1: Get the computer ready

1. Detect their OS and what's already installed: `adb`, `git`, `ffmpeg`,
   Java 21, Flutter 3.24.x, and the Android SDK command-line tools.
2. Explain that you need these tools to talk to the TV and build the
   launcher. Offer to install the missing ones:
   - **macOS** (Homebrew): `android-platform-tools`, `ffmpeg`, `openjdk@21`,
     `android-commandlinetools`. Then use `sdkmanager` for
     `platforms;android-34`, `build-tools;34.0.0` and `platform-tools`, and
     install Flutter 3.24.5 from the official archive into `~/.local/flutter-3.24.5`.
   - **Linux**: the distro packages, or the official SDK zips.
   - **Windows**: recommend WSL2. Otherwise use winget plus the official installers.
3. Check: `adb version`, `java -version` (21), `flutter --version` (3.24.x).
   Note that a newer Java fails the Android build with
   `invalid source release: 21`, so point `JAVA_HOME` at Java 21.

## Phase 2: Connect to the TV over ADB

Walk them through it step by step and wait for "done" after each step.

**Fire TV (Fire OS):**
1. Settings → My Fire TV → About → select the TV's name about 7 times until
   it says "You are now a developer".
2. Settings → My Fire TV → Developer options → turn on **ADB debugging**.
3. Find the IP address: Settings → My Fire TV → About → Network.

**Google TV / Android TV:**
1. Settings → System → About → select **Android TV OS build** 7 times.
2. Settings → System → Developer options → turn on **USB debugging** (and
   **Network debugging** / wireless debugging if offered).

**Then on the computer:**
- If they don't know the IP, try `adb mdns services` (lists TVs advertising
  ADB). Scanning ports is slow and often fails.
- Run `adb connect <ip>:5555`. A prompt appears **on the TV**: they must
  tick "Always allow from this computer" and choose OK (you can't do this
  for them). Then confirm with `adb devices` that it shows `device`, not
  `unauthorized`.
- Write `device.txt`:
  - model: `getprop ro.product.model`
  - OS version: `getprop ro.build.version.release`, plus the Fire OS version if present
  - CPU ABI: `getprop ro.product.cpu.abi`
  - screen size: `wm size`, `wm density`
- Work out the **logical screen size** (pixels ÷ (density/160)). A
  1920×1080 screen at density 320 is 960×540, which is what the launcher's
  layout uses.
- Suggest giving the TV a fixed IP address (DHCP reservation in the router)
  so it doesn't change later.

## Phase 3: See what's on the TV

1. Save the "before" state:
   - `pm list packages -s` → `system_pkgs.txt`
   - `pm list packages -3` → `user_pkgs.txt`
   - `pm list packages -d` → `disabled_before.txt`
2. Group the packages into plain-language categories and show them as a
   short, readable summary, not raw package names. Typical Fire OS groups:
   - **Telemetry and logging**: metrics, crash and log managers, usage stats, `com.android.traceur`.
   - **Ads and tracking**: `com.amazon.tv.acr` (screen content recognition), ad ID service, ad deeplinking, sponsored content (`kso.blackbird`, `sneakpeek`), recommendations.
   - **Amazon extras**: shopping, miniTV, game hub, Amazon Music, Amazon Kids (`com.amazon.tahoe`), Silk browser (`com.amazon.cloud9`), Kindle, smart-home map, Matter, website launcher.
   - **Tutorials and demos**: release notes, tutorials, demo content, customer support apps, `com.svox.pico` (text-to-speech).
   - **Alexa and voice**: vizzini, Alexa media players, alerts and notifications, directive broker, `amazon.speech.davs.davcservice`.
   - **OS updates**: `com.amazon.device.software.ota*`, `com.amazon.tv.forcedotaupdater.v2`.
   - **Ambient / screensaver**: `com.amazon.tv.ftvambient` (Ambient Experience), `com.amazon.ftv.screensaver`, `com.amazon.bueller.photos` (Amazon Photos; feeds family photos to Amazon's screensaver).
   - **TV-maker extras**: e.g. MediaTek satellite operator apps (`com.mediatek.opapp`), calibration (`com.mediatek.calman`).
   - **User-installed apps**.

## Phase 4: Interview about apps and features

Ask, one topic at a time:

1. **Which apps do you actually use?** Show their installed streaming apps
   (YouTube, Prime Video, Netflix, Disney+, …) and ask which to keep. Ask
   which to **uninstall completely**. Only user-installed apps can be fully
   uninstalled, so explain that built-in ones get disabled instead.
2. **Features to keep**, multi-select, with a short note on each:
   - **Casting / AirPlay** (keep `com.apple.airplay.*` and the cast services)
   - **Alexa voice** (if off, the remote's mic button stops working)
   - **Automatic OS updates** (off means fewer surprises, but no security fixes; let them choose)
   - **Amazon Appstore** (needed to install or update apps from Amazon; usually keep)
   - **Amazon Photos** (only needed for Amazon's own photo screensaver)
   - **Silk browser**
   - **Amazon Kids**
3. **Debloat level**: "Recommended" (telemetry + ads + extras + tutorials,
   plus what they chose above) or "Let me pick", where you go through the
   categories one by one.

**Applying it:**
- Show the final list, get a yes, then:
  - built-in apps: `pm disable-user --user 0 <pkg>`
  - user apps: `pm uninstall <pkg>`
- Fire OS **protects** some packages ("Cannot disable a protected package").
  For those, freeze them instead:
  - `pm suspend --user 0 <pkg>`
  - `cmd appops set <pkg> RUN_ANY_IN_BACKGROUND ignore`
  - `cmd appops set <pkg> RUN_IN_BACKGROUND ignore`
- **Never disable:**
  - System UI, Settings (`com.amazon.tv.settings.v2`), keyboard / input methods, the package installer, the TV input framework, and network, Bluetooth and HDMI-CEC services.
  - Amazon's stock launcher `com.amazon.tv.launcher`. Disabling it can leave the TV with no home screen; the next phase redirects Home instead.
- Update `debloated_packages.txt` and `restore.sh` right away.
- Reboot-free check: open the stock home once and make sure the apps they
  kept still launch.
- **Warn them** that Fire OS sometimes switches apps back on by itself
  (seen even without an update). Offer a one-line re-check command for
  later, which re-disables anything in `debloated_packages.txt` that's
  enabled again.

## Phase 5: Install the launcher and redirect Home

1. Get the code: `git clone https://github.com/MahmoodMahmood/glass-tv-launcher`
   (skip this if you're already running inside that repo).
2. Signing: create a local release keystore, for example:
   ```bash
   keytool -genkeypair -keystore ~/.android-keys/glass-launcher.jks -alias glass \
     -keyalg RSA -keysize 2048 -validity 10000
   ```
   Let *them* type the password, or generate one and store it only in
   `android/local.properties`:
   - `storeFile=...`, `storePassword=...`, `keyAlias=glass`, `keyPassword=...`
   - `sdk.dir=...`, `flutter.sdk=...`

   `android/local.properties` is gitignored.
3. **Match the CPU**: `build_tv.sh` builds `--target-platform android-arm`
   (32-bit, what most Fire TVs use even on 64-bit chips). If `device.txt`
   shows an arm64-only userspace, switch it to `android-arm64`.
4. Build (`./build_tv.sh`) and `adb install -r build/app/outputs/flutter-apk/app-release.apk`.
   It installs as `com.leanbitlab.ltvL.glass`.
5. **Redirect Home.** Fire OS won't let you choose a different home app.
   Offer **Home on Fire** (open source, <https://github.com/toolicious/home-on-fire>,
   APK from its GitHub releases; ask before downloading):
   - Install it.
   - `pm grant io.github.toolicious.homeonfire android.permission.WRITE_SECURE_SETTINGS`
   - Open it and pick Glass TV Launcher as the home app.
   - Have them turn on its accessibility service, under Settings →
     Accessibility on Fire OS 8 (or the path the app shows).
   - Test by pressing Home on the remote.

   On Google TV / Android TV, try instead:
   `cmd package set-home-activity com.leanbitlab.ltvL.glass/com.leanbitlab.ltvL.MainActivity`.
6. In the launcher: make sure the Glass theme is selected (it's the
   default). Then clean up rows together with them: remove the "Non-TV
   apps" row, empty Favorites, and any apps they don't want, keeping just
   the apps they use.
7. Add the launcher and Home on Fire to `restore.sh` as `adb uninstall` lines.

## Phase 6: Make it theirs

Interview them, then write `glass.local.env` (copy from
`glass.local.env.example`; it's gitignored).

1. **Photo.** Ask for a photo they love (family, place, anything), as a file
   path on this computer. Explain that it stays on their computer and TV
   and isn't uploaded anywhere (unless they later opt into Phase 9). Then:
   - Check the resolution and orientation. Landscape at least 1920×1080 is
     best. **Phone photos are often stored sideways with an EXIF rotation
     tag** (common on Samsung): `ffprobe`/`sips` report the stored size, not
     the upright one. Make an upright copy first (`ffmpeg -i in.jpg -q:v 1
     upright.jpg` applies the rotation) and measure that.
   - A portrait photo gets a strong crop, so offer to choose a different
     one. Close-up wide-angle selfies make whatever is nearest the lens look
     huge (legs, hands): show 2–3 crop options as mockups and let them pick.
   - **Look at the image.** Find where the people (and faces) are. Crop to
     16:9 at 1920×1080, keeping every person fully in frame, especially
     heads. Usually trim sky or feet, never faces.
   - If it's bright or has big white areas (snow, white clothes, a sofa),
     tone down the highlights so the TV isn't glaring. Do this in RGB to
     avoid washed-out colour-range shifts:
     ```bash
     ffmpeg -i in.png -vf "format=rgb24,curves=master='0/0 0.15/0.12 0.4/0.35 0.6/0.54 0.8/0.70 0.92/0.78 1/0.83',eq=saturation=1.15,colorbalance=rh=0.03:bh=-0.06:bm=-0.02,format=rgb24" out.png
     ```
     Measure a few areas before and after, because side-by-side previews
     look misleading. Show them the result and adjust if they want.
   - Make the blurred copy for the glass panels:
     `scale=960:540,gblur=sigma=20`.
   - Save both as `assets/wallpapers/my_photo.jpg` and `my_photo_blur.jpg`
     (gitignored), and set `GLASS_WALLPAPER` / `GLASS_WALLPAPER_BLUR`.
2. **Living background.** Explain that only the background moves, and
   subtly. The panels don't float or drift. (Constantly moving panels came
   across as gimmicky, so don't add them. The only panel motion is a single
   glide to a new spot when a slideshow changes photo, Phase 8.) Ask what
   fits the photo:
   - **Snow** (built in)
   - **Sparkles** on shiny spots in the photo (ornaments, water, jewellery). If yes, find those spots and set `Glass.glints` plus `GLASS_PHOTO_GLINTS=true`.
   - **Something else** that matches the scene: falling leaves or petals, drifting clouds, fireflies, a sunset glow, gentle rain. If they pick one, implement it as a new painter in `lib/glass/glass_scene.dart`'s ambience layer, following the snow's pattern: stateless function of time, a pre-rendered sprite drawn with `drawRawAtlas`, about 30 fps, and paused when the app isn't in the foreground. This is free and private.
   - **The photo itself moving** (real leaves swaying, grass waving): that's the paid, optional Phase 9. Mention it exists, but finish the free setup first.
   - **None.**
3. **Greeting.** Default: "السلام عليكم" in Aref Ruqaa (bundled, OFL).
   Offer another calligraphy font (Amiri, Reem Kufi, Lateef …, all free
   from Google Fonts), another greeting or language, their family name, or
   none. It's in `lib/glass/glass_hero.dart` (`_Salam`).
4. **Weather.** Ask their city ("City, State/Country") and °C or °F. Set
   `GLASS_CITY`. It uses Open-Meteo, so no account or API key.
5. **Prayer times** (ask if they'd like them; if not, leave the location
   out and the panel stays hidden):
   - Get the location: geocode their city with
     `https://geocoding-api.open-meteo.com/v1/search?name=<city>` and
     confirm the match. Set `GLASS_LAT` / `GLASS_LNG` and a short
     `GLASS_PLACE_LABEL`.
   - **Calculation method.** The built-in default is ISNA (Fajr/Isha 15°,
     standard Asr). If they follow another (MWL 18/17, Umm al-Qura,
     Egyptian, Karachi, Hanafi Asr), pass its Fajr/Isha angles to
     `calculate()` in `lib/glass/glass_prayer_service.dart`. For Hanafi Asr,
     add an Asr-factor parameter (it's hard-coded to 1; Hanafi is 2).
   - **Local mosque.** Ask for its name or website, then:
     - Fetch the page and look for embedded iqama data. The launcher
       already parses Masjidal-style JSON (`"key":"fajr"…"begins"…"jamaah"`,
       often JSON-escaped inside a Next.js payload), so search the page for
       `jamaah`, `iqama`, `masjidal`.
     - If it matches, set `GLASS_MOSQUE_URL` and `GLASS_MOSQUE_TAG` (short
       name, also used to pick their Jumu'ah when a page lists several
       mosques).
     - If the site uses a different widget (Masjidal iframe, MasjidBox,
       Mawaqit, a Google Sheet, a PDF timetable), look for the underlying
       data URL and add a small parser next to `parseMasjidal`, with a
       unit test built on a saved copy of the page. Keep that saved copy
       out of git if it identifies their mosque and they plan to publish.
     - Otherwise fall back to calculated athan times with no iqama, and
       tell them.
     - **Always confirm** the times shown match the mosque's posted
       schedule for today.
   - Explain the highlight rule: the next prayer is highlighted, except
     the previous one stays lit for the first 20% of the gap (so Maghrib
     stays lit while people are still praying). Ask if they want a
     different percentage.
6. **Ayah of the day** (ask; on by default): Quran.com's "Verse of the
   Day", shown under the weather in the Madinah Mushaf font. Tell them what
   it does:
   - It reads Quran.com's own verse calendar from quran.com (weekly), the
     verse from api.quran.com, and the Mushaf page font for that verse
     (about 600 KB, cached on the TV).
   - It uses quran.com's calendar but changes at the TV's local midnight.
     quran.com itself switches at midnight UTC, so between that time (the
     evening in the Americas) and local midnight, the site already shows
     the next day's verse.
   - The calendar is read out of quran.com's page scripts. If their site
     changes, it keeps the last calendar it saved, or shows a random verse
     if it never got one.
   - Don't bundle Quran.com text, data or fonts into a public fork: the
     Quran Foundation developer terms treat that as redistribution, and
     allow caching Quran text for at most a week (fonts may be cached).
   It's in ⚙ → Interface → "Ayah of the day" if they want it off.
7. **Screensaver delay**: 2, 5, 10, 15 or 30 minutes, or off. It's also
   changeable later in ⚙ → Interface.

## Phase 7: Lay the screen out around the people

The panel positions are hard-coded for one photo. Recompute them for theirs:

1. On a copy of the cropped photo, draw the planned panel rectangles with
   `ffmpeg drawbox`, at 2× the 960×540 logical coordinates. Look at the
   result.
2. The rules:
   - Panels must not touch anyone. Leave at least ~10 logical px from
     elbows, shoulders, knees and heads.
   - The middle stays open.
   - Put text panels over dark, busy areas (trees, shadows), not over white.
3. The pieces to place:
   - status bar pill: top-left, 36 px tall, fixed
   - greeting + clock + date (~180 px tall)
   - prayer list (~290×450)
   - compact weather card (~222×125)
   - ayah of the day card under the weather (~222×110 on the home screen,
     taller with the translation in the screensaver); it pushes the app rail
     down, so with many apps the rail scrolls
   - app rail (one column, ~114 px wide)
4. Columns are flexible. There are two layouts, chosen per photo:
   - `left` (default): clock and prayers on the left (~20–308 logical px),
     weather and apps on the right (~724–946).
   - `right`: the mirror image (weather/apps ~14–236, clock/prayers ~652–940).

   Pick whichever leaves the people clear; it's the last field of the
   photo's `GLASS_BACKGROUNDS` entry (format in Phase 8). With just one
   photo, `left` needs nothing; for `right`, use a one-entry list instead of
   `GLASS_WALLPAPER*`, e.g.
   `GLASS_BACKGROUNDS="assets/wallpapers/my_photo.jpg|assets/wallpapers/my_photo_blur.jpg||snow|right"`.
   Mock up both if unsure.
5. Only if neither layout works, change the column widths and insets in
   `GlassSideLayout` (`lib/glass/glass_scene.dart`). The home screen and the
   screensaver both use it. Narrow the prayer-row column widths if the clock
   column gets tighter than ~285 px.
6. Build, install, screenshot, look. Fix overlaps, clipped or overflowing
   text (for example the prayer header) and contrast problems. If white
   text is hard to read over a bright area, raise `Glass.panelShade`.
   Repeat until it's clean, then show them the screenshot.

## Phase 8: More photos as a slideshow (optional, free)

Ask if they'd like several photos to rotate, e.g. one per season or
favourite trips. It costs nothing, but each photo takes a few minutes of
back-and-forth (crop, tone, layout check), and every photo adds ~0.5–1.5 MB
to the app.

1. For each extra photo, repeat Phase 6 step 1 (upright copy, crop to 16:9,
   tone, blurred copy) and Phase 7's layout check, choosing `left` or
   `right` per photo. Alternating sides between consecutive photos looks
   nice: the panels glide across as the picture crossfades.
2. A photo that doesn't fill 16:9 (portrait, square) either gets cropped
   or, if cropping would cut people, has its sides extended. Extending needs
   an AI image model (Phase 9) and is paid; offer the crop first. A
   blurred copy of the photo filling the sides behind it is a free
   fallback, but it looks like a fallback.
3. Write them into `glass.local.env` (this replaces `GLASS_WALLPAPER*`).
   Entries are separated by `;`, fields by `|`:
   `image|blurred|video|effects|layout|accent`
   - `video`: leave empty unless they did Phase 9
   - `effects`: `snow`, `glints`, joined with `+` (no commas: they can be
     split by `--dart-define`)
   - `layout`: `left` or `right`
   - `accent` (optional): an RGB hex colour for the highlighted prayer, the
     greeting, weather icons and focus glows, faded in with the photo.
     Default is gold. Run `tools/backgrounds/accent.py photo.jpg swatches.png`
     for suggestions, look at the swatches, and choose by the photo's
     character rather than just the commonest colour (blossom pink, sunset
     apricot, summer sky blue). Keep it light, about 70–80% lightness, so
     it reads as text on dark glass.
   ```
   GLASS_BACKGROUNDS="assets/wallpapers/winter.jpg|assets/wallpapers/winter_blur.jpg||snow+glints|left;assets/wallpapers/beach.jpg|assets/wallpapers/beach_blur.jpg|||right|8EC5FF"
   ```
4. Build, install, then use ⚙ → Interface → **Next background** to step
   through every photo and screenshot each one. Check for overlaps on every
   photo, not just the first. **Background slideshow** sets the interval (5,
   10, 15, 30 min, every hour, or off; default 5 min). Each photo stays up
   for that long from when it appeared; the screensaver starting or a button
   press doesn't reset the countdown.

## Phase 9: Animated photos (optional, paid; be candid before starting)

The photo itself comes alive: branches sway, grass waves, clouds drift,
while the people stay pixel-for-pixel as photographed. An AI video model
supplies the motion; the scripts in `tools/backgrounds/` lay the real photo
back over the people on every frame. **Lead with the trade-offs and let them
decide.** The free alternatives (Phase 6's in-app effects: snow, petals,
leaves, fireflies) are often enough.

**Tell them plainly before they choose:**
- **It costs money.** It needs an AI video service with an account and
  credits. Prices from ElevenLabs (via its Claude connector), November
  2026; check current pricing, because it changes:
  - Video, 8 s at 1080p, no audio: Google Veo 3.1 Lite ~2,400 credits
    (roughly $0.50–0.90 depending on plan), Veo 3.1 Fast ~4,800 credits
    (~$1–2). Seedance 2.5 looks great but was ~75,000 credits (~$15–27) for
    10 s at 1080p; don't use it for this without a clear yes.
  - Extending a non-16:9 photo's sides (Gemini "Nano Banana Pro", 4K):
    ~1,800–2,300 credits (~$0.45–0.85).
  - **Budget for retries.** Of three photos, one clip came back almost
    motionless and had to be re-run on the pricier model; another added
    birds nobody asked for (fixed afterwards, for free). Three animated
    photos took ~16,700 credits in total, including the wasted run (two
    side-extensions, four clips).
  - A free or low tier may have a **monthly credit cap**: the run fails with
    `quota_exceeded` until they upgrade or wait for the reset. Check the
    balance first (`account_get_usage` on the ElevenLabs connector) and tell
    them if the plan won't cover it.
- **Their photos get uploaded** to that service, and through it to the
  model provider (Google, ByteDance). Name exactly which photos, and get an
  explicit yes for those. Don't route family photos through free "unlimited"
  aggregators or proxies (FreeLLMAPI, Pollinations and the like): their free
  video tiers are tiny, the models are weaker, and the privacy terms are
  unclear.
- **Setup they'll have to do themselves:** create the account, add
  payment or a plan, and connect it to Claude (or tell you which service
  they'll use). You can't sign up, pay or approve anything for them.
- **Uploads go through them.** The ElevenLabs connector can't read files
  from their computer: you open a file picker and they choose the file, once
  per photo. Pickers can expire; if a node is still empty after they say
  "uploaded", open a fresh picker. Give each upload file a clear name
  (`beach_for_ai.jpg`) and delete stale versions so they can't pick the
  wrong one.
- **Time and weight:** generation takes ~1–3 min per clip, compositing a
  few more; with the back-and-forth, plan ~15–30 min per photo. Each video
  adds ~4–10 MB to the app, and playback uses ~50% of one TV CPU core
  (snow uses ~30%).
- **Tooling:** ffmpeg, Python 3 with `numpy` and `opencv-python-headless`
  (use a venv), and macOS for `mask.swift` (Apple Vision person
  segmentation). On Linux or Windows you'd need another person-segmentation
  tool; that path hasn't been tested here, so say so.

**If they say yes**, per photo (details in `tools/backgrounds/README.md`):
1. **Frame it** as in Phases 6–7. If it isn't 16:9: scale it to 2160 px
   tall, pad the sides with flat grey to 3840×2160, and have the image model
   outpaint the grey ("replace the flat grey bars with a natural
   continuation… keep the centre exactly as it is"). Gemini returns 5504×3072
   (not exactly 16:9); that's fine, the scripts align by features.
   Double-check the padded file's aspect before uploading: a squashed
   upload wastes a paid run.
2. **Animate it**: the 16:9 frame as **both start and end frame**, locked-off
   camera, gentle scene-specific motion, people "completely still like a
   photograph", negative prompt with camera movement, blinking, face
   changes, morphing, birds, new objects. 8 s, 1080p, `generate_audio`
   false. Show the estimate (`estimate_only`) before running.
3. **Composite** with `tools/backgrounds/composite.py`. Its "original base"
   is the cropped real photo without the grey padding, and the person mask
   comes from running `mask.swift` on that same file. It aligns the real photo
   to the clip, pastes the people back, trims letterbox bars, freezes
   anything that only shimmers, and crossfades the last 2 s into the start.
   Even with start = end frame, Veo doesn't land exactly back on the first
   frame, so without the crossfade the loop jumps every 8 s.
4. **Check before installing**, by measuring, not just eyeballing a frame:
   - Real motion vs. shimmer: optical flow on the moving areas should be well
     above the rocks/walls. If a clip is nearly still, a stronger prompt on
     Veo 3.1 Fast fixed it (ask before re-running; it's paid).
   - Look at the motion map: white = moving. Raise the thresholds (e.g.
     `0.35 0.7`) if rocks or walls still shimmer. If the model added birds
     to a grey sky, `FREEZE_GREY_SKY=1` removes them.
   - The faces' area should be identical between frames.
   - No dark seams where the real photo meets the AI-extended edge.
5. **Install**: put `name.jpg`, `name_blur.jpg` and `name.mp4` (all written
   by the script) in `assets/wallpapers/`, set the entry's `video` field,
   rebuild, step to it with **Next background**, take two screenshots a
   second apart and confirm the scenery changed while the people didn't.
   Send them the clip to look at.

## Phase 10: Screensaver on Fire OS

- **Fire OS 8.1+** ignores `screensaver_components`. Its framework always
  hands the screensaver to Amazon's Ambient Experience
  (`com.amazon.tv.ftvambient`), so a normal Android DreamService never
  runs. That's why the launcher has its own idle screensaver.
- Ask before turning off Ambient Experience (`pm disable-user --user 0
  com.amazon.tv.ftvambient`). Without that, Ambient takes over after its own
  timeout (`settings get secure ambient_inactivity_to`).
- Then check the timers:
  - `settings get system screen_off_timeout` (often 5 min)
  - `settings get secure sleep_timeout`
- With Ambient off, the screen simply turns off at `screen_off_timeout`,
  which can beat the screensaver. Raise it to the sleep timeout (e.g.
  `settings put system screen_off_timeout 1260000`, and the same for
  `secure contextual_screen_off_timeout` if it exists). The screensaver
  then runs until the TV's normal sleep. Add the old values to `restore.sh`.
- **Test it:** wait the delay with no button presses (don't touch the
  remote), take a screenshot, press a button, and check it returns to home
  without launching anything.
- On older Fire OS and stock Android TV, a real system screensaver is
  possible. Mention it as an option, but the built-in one works everywhere.

## Phase 11: Check it's smooth

- Frame pacing:
  `dumpsys SurfaceFlinger --latency "SurfaceView - com.leanbitlab.ltvL.glass/com.leanbitlab.ltvL.MainActivity#0"`.
  Filter out the `9223372036854775807` rows. Target a steady ~30 fps with
  almost no gaps over 50 ms.
- CPU: `top -b -n 3 -d 2 | grep ltvL`. About 30% of one core on a budget
  TV chip is normal with snow on, ~50% while an animated photo plays
  (decoding is done by the TV's hardware video decoder).
- If it's heavy: reduce the flake count, or confirm only the ambience
  layer repaints. The photo and panels should be cached, with no
  `BackdropFilter` in the per-frame path.

## Phase 12: Wrap up

Give them a short summary:

- what was turned off, and what was kept
- the home screen they now have, with a final screenshot
- where `restore.sh` is and how to run it to undo everything
- how to change the city, screensaver delay, animation and slideshow interval later (⚙ → Interface)
- if they did Phase 9: what it cost, and that the clips and photos stay in gitignored `assets/wallpapers/`
- how to rebuild after changing `glass.local.env` (`./build_tv.sh` and `adb install -r …`)
- a reminder that Fire OS may re-enable apps, plus the re-check command

If they want to publish their own fork, check that `glass.local.env`, their
photos and videos, the TV's IP address and any saved mosque pages are
gitignored before pushing.

---

## Gotchas we already hit (save yourself the time)

| Symptom | Cause / fix |
|---|---|
| `adb connect` hangs or "device offline" | TV asleep or in deep standby. Send `KEYCODE_WAKEUP` or ask them to turn it on. |
| "Cannot disable a protected package" | Use `pm suspend` + appops `ignore` instead. |
| Apps came back after a day | Fire OS re-enables some packages. Re-run the disable list. |
| Disabled app still has a tile | The launcher caches its app list. `am force-stop com.leanbitlab.ltvL.glass`, then press Home. |
| Build fails: `invalid source release: 21` | Wrong JDK. Use Java 21. |
| Screensaver text is yellow and double-underlined | The page has no `Material` ancestor; wrap it in `Material`. |
| ffmpeg edits look washed out | Colour-range conversion. Process in `rgb24`/PNG and export JPEG with `-pix_fmt yuvj420p`. |
| Third-party screensaver never starts (Fire OS 8.1+) | Ambient Experience owns it. Use the built-in idle screensaver. |
| Screen turns black at 5 min instead of the screensaver | `screen_off_timeout` beat it. Raise it (Phase 10). |
| Reading text in TV UIs | `uiautomator dump` and read `content-desc`; drive with `input keyevent` (DPAD_*, ENTER, BACK, HOME). |
| Glass panels stutter | Don't re-blur every frame. Panels paint a pre-blurred copy of the still photo aligned to the screen. |
| Photo looks squashed or the size is "wrong" | EXIF rotation. Make an upright copy with ffmpeg first and measure that. |
| Video clip has thin black lines at top and bottom | The model letterboxed it. `composite.py` trims them. |
| Animated loop jumps every 8 s | The model didn't return exactly to the first frame. Use the crossfade in `composite.py`. |
| Rocks or walls "boil" in the clip | AI re-texturing, not motion. Freeze non-moving areas (`composite.py` thresholds). |
| Paid run refused with `quota_exceeded` | Monthly credit cap. They upgrade or wait for the reset; nothing was charged. |
| Uploaded file never shows up in the flow | The picker expired. Open a new one and check the node has an asset before running. |
