/*
 * FLauncher
 * Copyright (C) 2024 LeanBitLab
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:flutter/material.dart';
import 'package:flauncher/l10n/app_localizations.dart';
import 'focusable_settings_tile.dart';
import 'launcher_sections_panel_page.dart';
import 'continue_watching_settings_page.dart';
import 'themes_page.dart';
import 'accent_color_page.dart';
import 'wallpaper_panel_page.dart';
import 'status_bar_panel_page.dart';
import 'misc_panel_page.dart';
import '../../glass/glass_weather_dialog.dart';
import '../../glass/glass_scene.dart';
import '../../glass/glass_ayah.dart';
import '../../glass/glass_backgrounds.dart';
import '../../glass/glass_screensaver.dart';

class InterfaceSettingsPage extends StatelessWidget {
  static const String routeName = "interface_settings_panel";

  const InterfaceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return Column(
      children: [
        Text(localizations.interface, style: Theme.of(context).textTheme.titleLarge),
        const Divider(),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                FocusableSettingsTile(
                  autofocus: true,
                  leading: const Icon(Icons.category),
                  title: Text(localizations.launcherSections, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(LauncherSectionsPanelPage.routeName),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.play_circle_outline),
                  title: Text(localizations.continueWatching, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(ContinueWatchingSettingsPage.routeName),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.crop_square),
                  title: Text(localizations.themes, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(ThemesPage.routeName),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: Text(localizations.accentColor, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(AccentColorPage.routeName),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.wallpaper_outlined),
                  title: Text(localizations.wallpaper, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(WallpaperPanelPage.routeName),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: GlassScene.animate,
                  builder: (context, on, _) => FocusableSettingsTile(
                    leading: Icon(on ? Icons.motion_photos_on_outlined : Icons.motion_photos_off_outlined),
                    title: Text('Animated wallpaper: ${on ? 'On' : 'Off'}', style: Theme.of(context).textTheme.bodyMedium),
                    onPressed: () {
                      GlassScene.animate.value = !on;
                      GlassScene.setAnimationEnabled(!on);
                    },
                  ),
                ),
                ValueListenableBuilder<int>(
                  valueListenable: GlassScreensaverSettings.minutes,
                  builder: (context, m, _) => FocusableSettingsTile(
                    leading: const Icon(Icons.photo_size_select_actual_outlined),
                    title: Text('Screensaver: ${GlassScreensaverSettings.label(m)}',
                        style: Theme.of(context).textTheme.bodyMedium),
                    onPressed: () {
                      const o = GlassScreensaverSettings.options;
                      GlassScreensaverSettings.set(o[(o.indexOf(m) + 1) % o.length]);
                    },
                  ),
                ),
                if (GlassBackdrops.instance.all.length > 1) ...[
                  ValueListenableBuilder<int>(
                    valueListenable: GlassSlideshowSettings.minutes,
                    builder: (context, m, _) => FocusableSettingsTile(
                      leading: const Icon(Icons.slideshow_outlined),
                      title: Text('Background slideshow: ${GlassSlideshowSettings.label(m)}',
                          style: Theme.of(context).textTheme.bodyMedium),
                      onPressed: () {
                        const o = GlassSlideshowSettings.options;
                        GlassSlideshowSettings.set(o[(o.indexOf(m) + 1) % o.length]);
                      },
                    ),
                  ),
                  FocusableSettingsTile(
                    leading: const Icon(Icons.skip_next_outlined),
                    title: Text('Next background', style: Theme.of(context).textTheme.bodyMedium),
                    onPressed: () => GlassBackdrops.instance.next(),
                  ),
                ],
                ValueListenableBuilder<bool>(
                  valueListenable: GlassAyahSettings.enabled,
                  builder: (context, on, _) => FocusableSettingsTile(
                    leading: const Icon(Icons.menu_book_outlined),
                    title: Text('Ayah of the day: ${on ? 'On' : 'Off'}', style: Theme.of(context).textTheme.bodyMedium),
                    onPressed: () => GlassAyahSettings.set(!on),
                  ),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.wb_sunny_outlined),
                  title: Text('Weather', style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => showGlassWeatherDialog(context),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.tips_and_updates),
                  title: Text(localizations.statusBar, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(StatusBarPanelPage.routeName),
                ),
                FocusableSettingsTile(
                  leading: const Icon(Icons.animation),
                  title: Text(localizations.miscellaneous, style: Theme.of(context).textTheme.bodyMedium),
                  onPressed: () => Navigator.of(context).pushNamed(MiscPanelPage.routeName),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
