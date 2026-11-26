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

import 'dart:math';

import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/widgets/app_card.dart';
import 'package:flauncher/glass/glass.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app.dart';
import '../models/category.dart';
import '../providers/settings_service.dart';
import 'category_container_common.dart';

class AppsGrid extends StatelessWidget
{
  final Category category;
  final List<App> applications;

  final bool isFirstSection;
  /// Glass theme: force a column count (and room for the name label).
  final int? columnsOverride;

  AppsGrid({
    Key? key,
    required this.category,
    required this.applications,
    this.isFirstSection = false,
    this.columnsOverride,
  }) : super(key: key);

  int get _cols => columnsOverride ?? category.columnsCount;

  @override
  Widget build(BuildContext context) {
    Widget categoryContent;
    if (applications.isEmpty) {
      categoryContent = categoryContainerEmptyState(context);
    }
    else {
      categoryContent = GridView.custom(
        clipBehavior: Clip.none,
        physics: const NeverScrollableScrollPhysics(),
        primary: false,
        shrinkWrap: true,
        gridDelegate: _buildSliverGridDelegate(),
        padding: columnsOverride != null ? const EdgeInsets.fromLTRB(7, 6, 7, 0) : EdgeInsets.all(16),
        childrenDelegate: SliverChildBuilderDelegate(
          childCount: applications.length,
          findChildIndexCallback: _findChildIndex,
          (context, index) {
            final isFirstInRow = index % _cols == 0;
            final isLastInRow = index % _cols == _cols - 1 || index == applications.length - 1;

            return AppCard(
              key: ValueKey<String>(applications[index].packageName),
              index: index,
              category: category,
              application: applications[index],
              autofocus: index == 0,
              handleUpNavigationToSettings: isFirstSection && index < _cols,
              isFirstInRow: isFirstInRow,
              isLastInRow: isLastInRow,
              onMove: (direction) => _onMove(context, direction, applications[index]),
              onMoveEnd: () => _saveOrder(context),
              onMoveCancel: () => _cancelOrder(context),
            );
          }
        )
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Selector<SettingsService, (bool, bool)>(
          selector: (context, service) =>
              (service.showCategoryTitles, service.showCategoryAppCount),
          builder: (context, settings, _) {
            final (showCategoriesTitle, showCategoryAppCount) = settings;
            if (showCategoriesTitle && context.read<SettingsService>().themes == Glass.themeId) {
              return Padding(
                padding: const EdgeInsets.only(left: 10, bottom: 2),
                child: Text(category.name.toUpperCase(),
                    style: Glass.labelStyle.copyWith(shadows: Glass.textShadow)),
              );
            }
            if (showCategoriesTitle) {
              return Padding(
                padding: const EdgeInsets.only(left: 16, bottom: 8),
                child: Row(
                  children: [
                    Text(category.name,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge!
                          .copyWith(shadows: [const Shadow(color: Colors.black54, offset: Offset(1, 1), blurRadius: 8)])
                    ),
                    if (showCategoryAppCount) ...[
                      const SizedBox(width: 8),
                      Text('•  ${applications.length}',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium!
                            .copyWith(color: Colors.white54)
                      ),
                    ],
                  ],
                ),
              );
            }

            return const SizedBox.shrink();
          }
        ),
        categoryContent
      ],
    );
  }


  int? _findChildIndex(Key key) {
    final valueKey = key as ValueKey<String>;
    final index = applications.indexWhere((app) => app.packageName == valueKey.value);
    return index >= 0 ? index : null;
  }

  void _onMove(BuildContext context, AxisDirection direction, App movingApp) {
    final index = applications.indexOf(movingApp);
    if (index == -1) return;

    final currentRow = (index / _cols).floor();
    final totalRows = ((applications.length - 1) / _cols).floor();

    int? newIndex;
    switch (direction) {
      case AxisDirection.up:
        if (currentRow > 0) {
          newIndex = index - _cols;
        }
        // At top boundary - do nothing
        break;
      case AxisDirection.right:
        if (index < applications.length - 1) {
          newIndex = index + 1;
        }
        break;
      case AxisDirection.down:
        if (currentRow < totalRows) {
          newIndex = min(index + _cols, applications.length - 1);
        }
        // At bottom boundary - do nothing
        break;
      case AxisDirection.left:
        if (index > 0) {
          newIndex = index - 1;
        }
        break;
    }
    if (newIndex != null) {
      final appsService = context.read<AppsService>();
      appsService.setPendingReorderFocus(movingApp.packageName, category.id, newIndex);
      appsService.reorderApplication(category, index, newIndex);
    }
  }

  void _saveOrder(BuildContext context) {
    final appsService = context.read<AppsService>();
    appsService.saveApplicationOrderInCategory(category);
  }

  void _cancelOrder(BuildContext context) {
    final appsService = context.read<AppsService>();
    appsService.cancelReorderApplication(category);
  }

  SliverGridDelegate _buildSliverGridDelegate() => SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _cols,
        childAspectRatio: columnsOverride != null ? 1.38 : 16 / 9,
        mainAxisSpacing: columnsOverride != null ? 6 : 16,
        crossAxisSpacing: 16,
      );

}
