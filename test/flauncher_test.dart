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

import 'dart:async';
import 'dart:typed_data';

import 'package:arclauncher/database.dart';
import 'package:arclauncher/flauncher.dart';
import 'package:arclauncher/flauncher_channel.dart';
import 'package:arclauncher/gradients.dart';
import 'package:arclauncher/models/watch_next_item.dart';
import 'package:arclauncher/l10n/app_localizations.dart';
import 'package:arclauncher/providers/apps_service.dart';
import 'package:arclauncher/providers/launcher_state.dart';
import 'package:arclauncher/providers/network_service.dart';
import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/wallpaper_service.dart';
import 'package:arclauncher/providers/watch_next_service.dart';
import 'package:arclauncher/widgets/application_info_panel.dart';
import 'package:arclauncher/widgets/apps_grid.dart';
import 'package:arclauncher/widgets/cached_blur_backdrop.dart';
import 'package:arclauncher/widgets/category_clean_row.dart';
import 'package:arclauncher/widgets/category_row.dart';
import 'package:arclauncher/widgets/dock_hero_info.dart';
import 'package:arclauncher/widgets/settings/settings_panel.dart';
import 'package:arclauncher/widgets/settings/settings_panel_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';

import 'helpers.dart';
import 'mocks.dart';
import 'mocks.mocks.dart';


void main() {
  setUpAll(() async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.window.physicalSizeTestValue = Size(1280, 720);
    binding.window.devicePixelRatioTestValue = 1.0;
    // Scale-down the font size because the font 'Ahem' used when running tests is much wider than Roboto
    binding.platformDispatcher.textScaleFactorTestValue = 0.8;
  });

  testWidgets("Home page shows categories with apps", (tester) async {
    final appsService = mkAppService();
    final favoritesCategory = fakeCategory(name: "Favorites", order: 0, type: CategoryType.row);
    final applicationsCategory = fakeCategory(name: "Applications", order: 1);
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(favoritesCategory, [
        fakeApp(
          packageName: "me.efesser.flauncher.1",
          name: "FLauncher 1",
          version: "1.0.0",
        )
      ]),
      CategoryWithApps(applicationsCategory, [
        fakeApp(
          packageName: "me.efesser.flauncher.2",
          name: "FLauncher 2",
          version: "2.0.0",
        )
      ]),
    ]);

    await _pumpWidgetWith(tester, appsService);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.text("Applications"), findsOneWidget);
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(findAppCard("me.efesser.flauncher.2"), findsOneWidget);
    expect(findAppCard("me.efesser.flauncher.1"), findsOneWidget);
  });

  testWidgets("Home page shows category empty-state", (tester) async {
    final appsService = mkAppService();
    when(appsService.categoriesWithApps).thenReturn([]);

    await _pumpWidgetWith(tester, appsService);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text("Loading"), findsOneWidget);
  });

  testWidgets("Home page displays background image", (tester) async {
    final appsService = mkAppService();
    when(appsService.categoriesWithApps).thenReturn([]);

    await _pumpWidgetWith(tester, appsService);

    expect(find.byType(Image), findsWidgets);
  });

  testWidgets("Home page displays background gradient", (tester) async {
    final appsService = mkAppService();
    when(appsService.categoriesWithApps).thenReturn([]);

    await _pumpWidgetWithProviders(tester, mkWallpaperService(false), appsService, mkSettingsService());

    expect(find.byKey(Key("background")), findsOneWidget);
  });

  testWidgets("Home page builds the blur layer when background blur is enabled", (tester) async {
    final appsService = mkAppService();
    when(appsService.categoriesWithApps).thenReturn([]);

    await _pumpWidgetWith(tester, appsService);

    expect(find.byType(CachedBlurLayer), findsOneWidget);
  });

  testWidgets("Home page does not build the blur layer when background blur is disabled", (tester) async {
    final appsService = mkAppService();
    when(appsService.categoriesWithApps).thenReturn([]);
    final settingsService = mkSettingsService();
    when(settingsService.backgroundBlurDisabled).thenReturn(true);

    await _pumpWidgetWithProviders(tester, mkWallpaperService(), appsService, settingsService);

    expect(find.byType(CachedBlurLayer), findsNothing);
  });

  testWidgets("Pressing select on settings icon opens SettingsPanel", (tester) async {
    final appsService = mkAppService();
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(fakeCategory(name: "Favorites", order: 0), []),
      CategoryWithApps(fakeCategory(name: "Applications", order: 1), []),
    ]);
    await _pumpWidgetWith(tester, appsService);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPanel), findsOneWidget);
  });

  testWidgets("HOME closes an open SettingsPanel and returns the page to the top", (tester) async {
    final appsService = mkAppService();
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(fakeCategory(name: "Favorites", order: 0), []),
      CategoryWithApps(fakeCategory(name: "Applications", order: 1), []),
    ]);
    await _pumpWidgetWith(tester, appsService);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPanel), findsOneWidget);

    final reply = Completer<ByteData?>();
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'me.efesser.flauncher/method',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('homePressed')),
      reply.complete,
    );
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPanel), findsNothing);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scrollable.position.pixels, scrollable.position.minScrollExtent);
  });

  testWidgets("Pressing select on app launches app", (tester) async {
    final appsService = mkAppService();
    final app = fakeApp(
      packageName: "me.efesser.flauncher",
      name: "FLauncher",
      version: "1.0.0",
    );
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(fakeCategory(name: "Favorites", order: 0), [app]),
    ]);
    await _pumpWidgetWith(tester, appsService);

    await tester.tap(findAppCard("me.efesser.flauncher"));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 550));

    verify(appsService.launchApp(app));
  });

  testWidgets("Long pressing on app opens ApplicationInfoPanel", (tester) async {
    final appsService = mkAppService();
    final app = fakeApp(
      packageName: "me.efesser.flauncher",
      name: "FLauncher",
      version: "1.0.0",
    );
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(fakeCategory(name: "Favorites", order: 0), [app]),
    ]);
    await _pumpWidgetWith(tester, appsService);

    await tester.longPress(findAppCard("me.efesser.flauncher"));
    await tester.pumpAndSettle();

    expect(find.byType(ApplicationInfoPanel), findsOneWidget);
  });

  testWidgets("AppCard moves in grid", (tester) async {
    final appsService = mkAppService();
    final applicationsCategory = fakeCategory(name: "Applications", order: 0, type: CategoryType.grid);
    final categoryWithApps = CategoryWithApps(applicationsCategory, [
      fakeApp(
        packageName: "me.efesser.flauncher",
        name: "FLauncher",
        version: "1.0.0",
      ),
      fakeApp(
        packageName: "me.efesser.flauncher.2",
        name: "FLauncher 2",
        version: "1.0.0",
      )
    ]);
    when(appsService.categoriesWithApps).thenReturn([categoryWithApps]);
    await _pumpWidgetWith(tester, appsService);

    await tester.longPress(findAppCard("me.efesser.flauncher"));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Reorder"));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    verify(appsService.reorderApplication(categoryWithApps, 0, 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    verify(appsService.saveApplicationOrderInCategory(categoryWithApps));
  });

  testWidgets("AppCard moves in row", (tester) async {
    final appsService = mkAppService();
    final applicationsCategory = fakeCategory(name: "Applications", order: 0, type: CategoryType.row);
    final categoryWithApps = CategoryWithApps(applicationsCategory, [
      fakeApp(
        packageName: "me.efesser.flauncher",
        name: "FLauncher",
        version: "1.0.0",
      ),
      fakeApp(
        packageName: "me.efesser.flauncher.2",
        name: "FLauncher 2",
        version: "1.0.0",
      )
    ]);
    when(appsService.categoriesWithApps).thenReturn([categoryWithApps]);
    await _pumpWidgetWith(tester, appsService);

    await tester.longPress(findAppCard("me.efesser.flauncher"));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Reorder"));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    verify(appsService.reorderApplication(categoryWithApps, 0, 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    verify(appsService.saveApplicationOrderInCategory(categoryWithApps));
  });

  testWidgets("Moving down does not skip row", (tester) async {
    // given
    final appsService = mkAppService();

    /*
     * we are creating 3 rows like the following:
     * ▭ ▭ ▭
     * ▭ ▭
     * ▭ ▭ ▭
     */
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(fakeCategory(name: "tv", order: 0), [
        fakeApp(
          packageName: "me.efesser.tv1",
          name: "tv 1",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.tv2",
          name: "tv 2",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.tv3",
          name: "tv 3",
          version: "1.0.0",
        )
      ]),
      CategoryWithApps(fakeCategory(name: "music", order: 1), [
        fakeApp(
          packageName: "me.efesser.music1",
          name: "music 1",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.music2",
          name: "music 2",
          version: "1.0.0",
        )
      ]),
      CategoryWithApps(fakeCategory(name: "games", order: 2), [
        fakeApp(
          packageName: "me.efesser.game1",
          name: "game 1",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.game2",
          name: "game 2",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.game3",
          name: "game 3",
          version: "1.0.0",
        )
      ]),
    ]);

    await _pumpWidgetWith(tester, appsService);
    // when
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    // then
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.music2"), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.music2"), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.game2"), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.music2"), isTrue);
    expect(isAppCardFocused(tester, "me.efesser.game2"), isFalse);
  });

  testWidgets("Moving left or right stays on the same row", (tester) async {
    // given
    final appsService = mkAppService();

    /*
     * we are creating 2 rows like the following:
     * ▭ ▭
     * ▭ ▭ ▭ ▭ ▭
     */
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(fakeCategory(name: "tv", order: 0), [
        fakeApp(
          packageName: "me.efesser.tv1",
          name: "tv 1",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.tv2",
          name: "tv 2",
          version: "1.0.0",
        ),
      ]),
      CategoryWithApps(fakeCategory(name: "music", order: 1, columnsCount: 5), [
        fakeApp(
          packageName: "me.efesser.music1",
          name: "music 1",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.music2",
          name: "music 2",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.music3",
          name: "music 3",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.music4",
          name: "music 4",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.music5",
          name: "music 5",
          version: "1.0.0",
        ),
      ]),
    ]);

    await _pumpWidgetWith(tester, appsService);

    // then
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.music1"), isTrue);

    // check right direction
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.music1"), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.music2"), isTrue);

    // check if right on the last app stays on the same app
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.music5"), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.tv2"), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.music2"), isTrue);

    // check left direction
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.music1"), isTrue);

    // check if going left on the first app stays on the same app
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.music1"), isTrue);
  });

  testWidgets("Moving right or up can go the settings icon", (tester) async {
    // given
    final appsService = mkAppService();

    /*
     * we are creating 2 rows like the following:
     * ▭ ▭
     * ▭ ▭ ▭
     */
    when(appsService.categoriesWithApps).thenReturn([
      CategoryWithApps(fakeCategory(name: "tv", order: 0), [
        fakeApp(
          packageName: "me.efesser.tv1",
          name: "tv 1",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.tv2",
          name: "tv 2",
          version: "1.0.0",
        ),
      ]),
      CategoryWithApps(fakeCategory(name: "music", order: 1), [
        fakeApp(
          packageName: "me.efesser.music1",
          name: "music 1",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.music2",
          name: "music 2",
          version: "1.0.0",
        ),
        fakeApp(
          packageName: "me.efesser.music3",
          name: "music 3",
          version: "1.0.0",
        ),
      ]),
    ]);

    await _pumpWidgetWith(tester, appsService);

    // then
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isFalse);
    expect(isSettingsIconFocused(tester), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(isSettingsIconFocused(tester), isFalse);
    expect(isAppCardFocused(tester, "me.efesser.tv1"), isTrue);
  });

  testWidgets('does not crash when Watch Next space is reserved on a small screen', (tester) async {
    // Simulate a 720p TV at 2x DPR: logical height = 360dp.
    // Reserving 410dp for Watch Next would produce a negative height (-106dp)
    // and throw a SliverGeometry error without the clamp.
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.devicePixelRatio = 1.0);

    for (final bigPicture in [false, true]) {
      final appsService = mkAppService();
      when(appsService.categoriesWithApps).thenReturn([
        CategoryWithApps(fakeCategory(name: "Favorites", order: 0), [fakeApp(packageName: "me.efesser.tv1")]),
      ]);

      final settingsService = mkSettingsService();
      when(settingsService.showWatchNextSection).thenReturn(true);
      when(settingsService.watchNextBigPictureMode).thenReturn(bigPicture);

      final watchNextService = mkWatchNextService();
      when(watchNextService.hasVisibleSection).thenReturn(true);

      await _pumpWidgetWithProviders(
        tester,
        mkWallpaperService(),
        appsService,
        settingsService,
        watchNextService,
      );

      expect(tester.takeException(), isNull);
      expect(findAppCard("me.efesser.tv1"), findsOneWidget);
    }
  });
  group("Dock", () {
    AppsService mkDockApps(int count) {
      final appsService = mkAppService();
      when(appsService.categoriesWithApps).thenReturn([
        CategoryWithApps(fakeCategory(name: "Favorites", order: 0, type: CategoryType.row), [
          for (var i = 1; i <= count; i++)
            fakeApp(packageName: "me.efesser.fav$i", name: "Fav $i", version: "1.0.0"),
        ]),
      ]);
      return appsService;
    }

    testWidgets("shows every favorite when there are more than six", (tester) async {
      await _pumpWidgetWith(tester, mkDockApps(7));

      final dockWidth = tester.getSize(find.byType(CategoryCleanRow)).width;
      for (var i = 1; i <= 7; i++) {
        expect(findAppCard("me.efesser.fav$i"), findsOneWidget);
        expect(tester.getSize(findAppCard("me.efesser.fav$i")).width, closeTo(dockWidth / 7 - 24, 0.5));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets("reaches the seventh favorite with the remote", (tester) async {
      await _pumpWidgetWith(tester, mkDockApps(7));

      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        // The focus highlight animation repeats, so the tree never settles.
        await tester.pump(const Duration(milliseconds: 500));
      }

      expect(isAppCardFocused(tester, "me.efesser.fav7"), isTrue);
    });

    testWidgets("keeps six columns when there are fewer favorites", (tester) async {
      await _pumpWidgetWith(tester, mkDockApps(3));

      final dockWidth = tester.getSize(find.byType(CategoryCleanRow)).width;
      expect(tester.getSize(findAppCard("me.efesser.fav1")).width, closeTo(dockWidth / 6 - 24, 0.5));
    });

    test("grows up to the maximum number of columns", () {
      expect([0, 6, 7, 10, 14].map(dockColumnCount), [6, 6, 7, 10, 10]);
    });
  });
  group("Dock hero", () {
    final watched = WatchNextItem(
      id: 1,
      title: "La serie",
      seasonNumber: "2",
      episodeNumber: "4",
      packageName: "me.efesser.fav1",
      duration: 50 * 60 * 1000,
      progressPercent: 60,
    );

    Future<MockWatchNextService> pumpHero(WidgetTester tester, List<WatchNextItem> items) async {
      final appsService = mkAppService();
      when(appsService.categoriesWithApps).thenReturn([
        CategoryWithApps(fakeCategory(name: "Favorites", order: 0, type: CategoryType.row), [
          for (var i = 1; i <= 3; i++)
            fakeApp(packageName: "me.efesser.fav$i", name: "Fav $i", version: "1.0.0"),
        ]),
      ]);
      final watchNext = mkWatchNextService() as MockWatchNextService;
      when(watchNext.items).thenReturn(items);
      when(watchNext.itemHasImage(any)).thenReturn(false);
      await _pumpWidgetWithProviders(tester, mkWallpaperService(), appsService, mkSettingsService(), watchNext);
      await tester.pump(const Duration(milliseconds: 500));
      return watchNext;
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Finder inHero(String text) => find.descendant(of: find.byType(DockHeroInfo), matching: find.text(text));

    testWidgets("shows what was being watched in the focused app", (tester) async {
      await pumpHero(tester, [watched]);

      expect(isAppCardFocused(tester, "me.efesser.fav1"), isTrue);
      expect(inHero("Continue watching in Fav 1"), findsOneWidget);
      expect(inHero("La serie"), findsOneWidget);
      expect(inHero("Season 2, episode 4 · 20 min left"), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets("follows the focus and shows only the name without data", (tester) async {
      await pumpHero(tester, [watched]);
      await press(tester, LogicalKeyboardKey.arrowRight);

      expect(inHero("Fav 2"), findsOneWidget);
      expect(inHero("La serie"), findsNothing);
      expect(inHero("Resume"), findsNothing);
    });

    testWidgets("up reaches the resume button, select opens it and down returns", (tester) async {
      final watchNext = await pumpHero(tester, [watched]);

      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(FocusManager.instance.primaryFocus?.debugLabel, "dock_hero_resume");
      await press(tester, LogicalKeyboardKey.select);
      verify(watchNext.launchItem(watched)).called(1);

      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(isAppCardFocused(tester, "me.efesser.fav1"), isTrue);
    });

    testWidgets("up twice still reaches the status bar", (tester) async {
      await pumpHero(tester, [watched]);
      await press(tester, LogicalKeyboardKey.arrowUp);
      await press(tester, LogicalKeyboardKey.arrowUp);

      expect(FocusManager.instance.primaryFocus?.debugLabel, isNot("dock_hero_resume"));
      expect(isAppCardFocused(tester, "me.efesser.fav1"), isFalse);
    });

    testWidgets("up goes straight to the status bar without data", (tester) async {
      await pumpHero(tester, []);
      await press(tester, LogicalKeyboardKey.arrowUp);

      expect(isAppCardFocused(tester, "me.efesser.fav1"), isFalse);
      expect(tester.takeException(), isNull);
    });

    test("tells the remaining time only when it is known", () {
      WatchNextItem item(int? duration, int? progress) =>
          WatchNextItem(id: 1, title: "x", duration: duration, progressPercent: progress);
      expect(remainingMinutes(item(null, 50)), isNull);
      expect(remainingMinutes(item(60000, 0)), isNull);
      expect(remainingMinutes(item(60000, 100)), isNull);
      expect(remainingMinutes(item(100 * 60000, 20)), 80);
      final es = DockHeroTexts(const Locale("es"));
      expect(es.details(item(100 * 60000, 20)), "te quedan 1 h 20 min");
      expect(es.details(item(null, null)), "");
    });
  });
}

SettingsService mkSettingsService() {
  final settingsService = MockSettingsService();
  when(settingsService.dateFormat).thenReturn(SettingsService.defaultDateFormat);
  when(settingsService.timeFormat).thenReturn(SettingsService.defaultTimeFormat);
  when(settingsService.appHighlightAnimationEnabled).thenReturn(true);
  when(settingsService.showAppNamesBelowIcons).thenReturn(true);
  when(settingsService.backgroundBlurDisabled).thenReturn(false);
  when(settingsService.showWatchNextSection).thenReturn(false);
  when(settingsService.watchNextBigPictureMode).thenReturn(false);
  when(settingsService.watchNextHideProgramsWithoutImages).thenReturn(false);
  when(settingsService.watchNextMaxItems).thenReturn(0);
  when(settingsService.watchNextExcludedPackages).thenReturn([]);
  when(settingsService.showCategoryTitles).thenReturn(true);
  when(settingsService.dockBackdropFilterDisabled).thenReturn(false);
  when(settingsService.dockDarkBackground).thenReturn(false);
  when(settingsService.dockShadowEnabled).thenReturn(false);
  when(settingsService.autoHideAppBarEnabled).thenReturn(false);
  when(settingsService.hideStatusBarInGrid).thenReturn(false);
  when(settingsService.showNetworkIndicatorInStatusBar).thenReturn(false);
  when(settingsService.showWifiWidgetInStatusBar).thenReturn(false);
  when(settingsService.showDateInStatusBar).thenReturn(false);
  when(settingsService.showTimeInStatusBar).thenReturn(false);
  when(settingsService.focusBorderThickness).thenReturn(3.0);
  when(settingsService.screensaverClockStyle).thenReturn('minimal');
  when(settingsService.accentColorHex).thenReturn(ACCENT_COLOR_WHITE);
  return settingsService;
}

WatchNextService mkWatchNextService() {
  final watchNextService = MockWatchNextService();
  when(watchNextService.hasPermission).thenReturn(false);
  when(watchNextService.hasItems).thenReturn(false);
  when(watchNextService.hasVisibleSection).thenReturn(false);
  when(watchNextService.items).thenReturn([]);
  when(watchNextService.activeHeroItem).thenReturn(null);
  when(watchNextService.refreshPermissionAndItems()).thenAnswer((_) async {});
  return watchNextService;
}

WallpaperService mkWallpaperService([bool wallpaper = true]) {
  final wallpaperService = MockWallpaperService();
  when(wallpaperService.gradient).thenReturn(FLauncherGradients.greatWhale);
  when(wallpaperService.wallpaper).thenReturn(wallpaper ? Image.asset('assets/icon.png').image : null);
  when(wallpaperService.wallpaperVideoFile).thenReturn(null);
  when(wallpaperService.wallpaperRevision).thenReturn(0);
  when(wallpaperService.slideshowAuthor).thenReturn(null);
  when(wallpaperService.redditWallpaperCredit).thenReturn(null);
  return wallpaperService;
}

AppsService mkAppService() {
  final appsService = MockAppsService();
  when(appsService.initialized).thenReturn(true);
  when(appsService.layoutVersion).thenReturn(0);
  when(appsService.getAppIcon(any)).thenAnswer((_) => Future.value(Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82
  ])));
  when(appsService.getAppBanner(any)).thenAnswer((_) => Future.value(null));
  when(appsService.hasCustomBanner(any)).thenAnswer((_) => Future.value(false));
  when(appsService.isAppInFavorites(any)).thenReturn(false);
  return appsService;
}


Future<void> _pumpWidgetWith(
  WidgetTester tester,
  AppsService appsService,
  ) async {
  return _pumpWidgetWithProviders(tester, mkWallpaperService(), appsService, mkSettingsService(), mkWatchNextService());
}

Future<void> _pumpWidgetWithProviders(
  WidgetTester tester,
  WallpaperService wallpaperService,
  AppsService appsService,
  SettingsService settingsService,
  [WatchNextService? watchNextService,]
) async {
  try {
    final cwa = appsService.categoriesWithApps;
    when(appsService.categories).thenReturn(cwa);
    when(appsService.launcherSections).thenReturn(cwa);
  } catch (_) {}

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<WallpaperService>.value(value: wallpaperService),
        ChangeNotifierProvider<AppsService>.value(value: appsService),
        ChangeNotifierProvider<SettingsService>.value(value: settingsService),
        ChangeNotifierProvider<WatchNextService>.value(value: watchNextService ?? mkWatchNextService()),
        ChangeNotifierProvider(create: (_) => LauncherState()),
        ChangeNotifierProvider(create: (_) => NetworkService(FLauncherChannel())),
      ],
      builder: (_, __) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: FLauncher(),
      ),
    ),
  );
  await tester.pump(Duration(seconds: 30), EnginePhase.sendSemanticsUpdate);
}
