/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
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


import 'package:flauncher/actions.dart';
import 'package:flauncher/custom_traversal_policy.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/providers/launcher_state.dart';
import 'package:flauncher/providers/wallpaper_service.dart';
import 'package:flauncher/widgets/apps_grid.dart';
import 'package:flauncher/widgets/category_row.dart';
import 'package:flauncher/widgets/launcher_alternative_view.dart';
import 'package:flauncher/widgets/focus_aware_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flauncher/widgets/continue_watching_row.dart';
import 'package:flauncher/providers/watch_next_service.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/l10n/app_localizations.dart';
import 'package:flauncher/glass/glass.dart';
import 'package:flauncher/glass/glass_hero.dart';
import 'package:flauncher/glass/glass_prayer_strip.dart';
import 'package:flauncher/glass/glass_scene.dart';
import 'package:flauncher/glass/glass_screensaver.dart';

import 'models/category.dart';

class FLauncher extends StatefulWidget {
  const FLauncher({super.key});

  @override
  State<FLauncher> createState() => _FLauncherState();
}

class _FLauncherState extends State<FLauncher> {
  final GlobalKey<FocusAwareAppBarState> _appBarKey = GlobalKey();

  @override
  Widget build(BuildContext context) => Actions(
    actions: <Type, Action<Intent>>{
      MoveFocusToSettingsIntent: CallbackAction<MoveFocusToSettingsIntent>(
        onInvoke: (_) => _appBarKey.currentState?.focusSettings(),
      ),
    },
    child: FocusTraversalGroup(
      policy: RowByRowTraversalPolicy(),
      child: _glassScene(Stack(
        children: [
          RepaintBoundary(
            // Flutter won't raster-cache a plain gradient on its own; this hint keeps the background between frames.
            child: CustomPaint(
              isComplex: true,
              painter: const _NoPainter(),
              child: Consumer<WallpaperService>(
                builder: (wallpaperContext, wallpaperService, __) => _wallpaper(wallpaperContext, wallpaperService)
              ),
            ),
          ),
          Consumer<LauncherState>(
            builder: (_, state, child) => Visibility(
              child: child!,
              replacement: const Center(
                child: AlternativeLauncherView()
              ),
              visible: state.launcherVisible
            ),
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: FocusAwareAppBar(key: _appBarKey),
              body: Padding(
                padding: EdgeInsets.zero,
                child: Consumer<AppsService>(
                  builder: (context, appsService, _) {
                    if (appsService.initialized) {
                      return Selector<WatchNextService, bool>(
                        selector: (_, watchNext) => watchNext.programs.isNotEmpty,
                        builder: (context, hasContinuingPrograms, _) =>
                            Selector<SettingsService, ({bool show, int order})>(
                              selector: (_, settings) => (
                                show: settings.showContinueWatching,
                                order: settings.continueWatchingOrder,
                              ),
                              builder: (context, cwSettings, _) => _glassLayout(context,
                                  // Lazy: only sections near the viewport are
                                  // built. cacheExtent keeps the next row laid
                                  // out so D-pad up/down can find it.
                                  ListView(
                                    physics: const ClampingScrollPhysics(),
                                    key: const Key('sections_list'),
                                    // Inset inside the list, not around it: the list clips at its
                                    // edge and would cut the focused tile's shadow.
                                    padding: context.read<SettingsService>().themes == Glass.themeId
                                        ? EdgeInsets.zero
                                        : const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                    cacheExtent: 400,
                                    children: _sections(
                                        appsService.launcherSections,
                                        continueWatchingActive:
                                            cwSettings.show &&
                                            hasContinuingPrograms,
                                        continueWatchingOrder:
                                            cwSettings.order),
                                  )),
                            ),
                    );
                    }
                    else {
                      return _emptyState(context);
                    }
                  }
                )
              )
            )
          )
        ]
      ))
    ),
  );

  /// Glass theme: wrap the home screen in the animated wallpaper scene.
  Widget _glassScene(Widget child) => Consumer2<SettingsService, WallpaperService>(
        child: child,
        builder: (context, settings, wallpaperService, child) => settings.themes == Glass.themeId
            ? GlassScene(wallpaper: wallpaperService.wallpaper, child: GlassIdleWatcher(child: child!))
            : child!,
      );

  List<Widget> _sections(
    List<LauncherSection> sections, {
    bool continueWatchingActive = false,
    int continueWatchingOrder = 0,
  }) {
    List<Widget> children = [];
    bool firstCategoryFound = false;
    bool cwInserted = false;

    int sectionIdx = 0;
    for (var section in sections) {
      if (continueWatchingActive && !cwInserted && sectionIdx == continueWatchingOrder) {
        final bool isFirstSection = !firstCategoryFound;
        children.add(ContinueWatchingRow(isFirstSection: isFirstSection));
        cwInserted = true;
        firstCategoryFound = true;
      }

      final Key sectionKey = Key(section.id.toString());

      if (section is LauncherSpacer) {
        children.add(SizedBox(key: sectionKey, height: section.height.toDouble()));
        sectionIdx++;
        continue;
      }

      Category category = section as Category;
      Widget categoryWidget;

      // Pass isFirstSection only to the first category found
      bool isFirstSection = !firstCategoryFound;
      if (isFirstSection) firstCategoryFound = true;

      if (context.read<SettingsService>().themes == Glass.themeId) {
        children.add(AppsGrid(
            key: sectionKey,
            category: category,
            applications: category.applications,
            isFirstSection: isFirstSection,
            columnsOverride: 1));
        sectionIdx++;
        continue;
      }

      switch (category.type) {
        case CategoryType.row:
          categoryWidget = CategoryRow(
              key: sectionKey,
              category: category,
              applications: category.applications,
              isFirstSection: isFirstSection
          );
          break;
        case CategoryType.grid:
          categoryWidget = AppsGrid(
              key: sectionKey,
              category: category,
              applications: category.applications,
              isFirstSection: isFirstSection
          );
          break;
      }

      children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: categoryWidget
      ));
      sectionIdx++;
    }

    if (continueWatchingActive && !cwInserted) {
      final bool isFirstSection = !firstCategoryFound;
      children.add(ContinueWatchingRow(isFirstSection: isFirstSection));
      cwInserted = true;
      firstCategoryFound = true;
    }

    return children;
  }

  /// Glass theme: widgets arranged around the people in the photo.
  ///
  /// Placed for the bundled photo on the TV's 960×540 canvas (below the
  /// 36 px status bar):
  ///   left edge   (trees, cushion): salam + clock, prayer times
  ///   top right   (trees, above shoulders): weather
  ///   right edge  (tree pillow): apps, one column
  /// The people in the middle (~33%–85% of the width) are left uncovered.
  Widget _glassLayout(BuildContext context, Widget sections) {
    final isGlass = context.select<SettingsService, bool>((s) => s.themes == Glass.themeId);
    if (!isGlass) return sections;
    return Stack(
      children: [
        const Positioned(
          left: 20,
          top: 0,
          width: 288,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GlassClock(),
              SizedBox(height: 8),
              GlassPrayerList(),
            ],
          ),
        ),
        Positioned(
          right: 14,
          top: 0,
          bottom: 0,
          width: 222,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const GlassWeatherCard(compact: true),
              const SizedBox(height: 4),
              Expanded(child: SizedBox(width: 114, child: sections)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _wallpaper(BuildContext context, WallpaperService wallpaperService) {
    final isGlass = context.select<SettingsService, bool>((s) => s.themes == Glass.themeId);
    if (isGlass) {
      return const GlassWallpaperLayers();
    }

    Widget background;
    if (wallpaperService.wallpaper != null) {
      final physicalSize = MediaQuery.sizeOf(context);
      background = Image(
        image: wallpaperService.wallpaper!,
        key: Key("background_${wallpaperService.version}"),
        fit: BoxFit.cover,
        height: physicalSize.height,
        width: physicalSize.width
      );
    }
    else {
      background = Container(key: const Key("background"), decoration: BoxDecoration(gradient: wallpaperService.gradient.gradient));
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        background,
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withOpacity(0.35),
                Colors.black.withOpacity(0.15),
                Colors.black.withOpacity(0.45),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyState(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(localizations.loading, style: Theme.of(context).textTheme.titleLarge),
        ],
      ),
    );
  }
}

class _NoPainter extends CustomPainter {
  const _NoPainter();

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_NoPainter oldDelegate) => false;
}
