/*
 * Mi Launcher
 * Copyright (C) 2026 echo-Nitram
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

// Local preview: the real home screen in a browser, with sample apps instead of
// the ones installed on a television. See preview/README.md.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:arclauncher/flauncher_app.dart';
import 'package:arclauncher/flauncher_channel.dart';
import 'package:arclauncher/gradients.dart';
import 'package:arclauncher/models/app.dart';
import 'package:arclauncher/models/category.dart';
import 'package:arclauncher/providers/apps_service.dart';
import 'package:arclauncher/providers/city_service.dart';
import 'package:arclauncher/providers/clock_service.dart';
import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/providers/launcher_state.dart';
import 'package:arclauncher/providers/network_service.dart';
import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/wallpaper_service.dart';
import 'package:arclauncher/providers/watch_next_service.dart';
import 'package:arclauncher/providers/weather_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Screen of the Chromecast HD: 1280x720 with a density of 213 dpi.
const _density = 213 / 160;
const _screen = Size(1280 / _density, 720 / _density);

const _favorites = {
  'com.netflix.ninja': ('Netflix', 0xFF7A1F2B),
  'com.disney.disneyplus': ('Disney+', 0xFF14506B),
  'com.apple.atve.androidtv.appletv': ('Apple TV', 0xFF3A3F45),
  'com.spotify.tv.android': ('Spotify', 0xFF1F6B45),
  'com.google.android.youtube.tv': ('YouTube', 0xFF8A3B22),
  'uy.com.antel.androidtv.veratv': ('AntelTV', 0xFF1F5E80),
  'com.crunchyroll.crunchyroid': ('Crunchyroll', 0xFF9A5418),
};
const _others = {
  'preview.app1': ('Fotos', 0xFF4B3F72),
  'preview.app2': ('Música', 0xFF2F5D62),
  'preview.app3': ('Juegos', 0xFF6B4226),
  'preview.app4': ('Radio', 0xFF3D5A80),
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final preferences = await SharedPreferences.getInstance();
  final settings = SettingsService(preferences);
  final channel = _PreviewChannel();
  // The server of the preview forwards these requests to the hub.
  await preferences.setString('hub_host', 'hub');

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ClockService()),
        ChangeNotifierProvider<SettingsService>.value(value: settings),
        ChangeNotifierProvider<AppsService>(create: (_) => _PreviewApps()),
        ChangeNotifierProvider(create: (_) => LauncherState()),
        ChangeNotifierProvider(create: (_) => NetworkService(channel)),
        ChangeNotifierProvider<WallpaperService>(create: (_) => _PreviewWallpaper()),
        ChangeNotifierProvider(create: (_) => WatchNextService(channel, settingsService: settings), lazy: false),
        ChangeNotifierProvider<WeatherService?>(create: (_) => WeatherService()),
        ChangeNotifierProvider<HubService?>(
          create: (_) => HubService(preferences, client: _LocalClient(), search: () async => null),
        ),
        ChangeNotifierProvider<_PreviewCity>(create: (c) => _PreviewCity(preferences, c.read<WeatherService?>())),
        ListenableProxyProvider<_PreviewCity, CityService?>(update: (_, city, __) => city),
      ],
      child: const _Television(child: FLauncherApp()),
    ),
  );
}

class _Television extends StatelessWidget {
  final Widget child;

  const _Television({required this.child});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Column(
      children: [
        Expanded(
          child: FittedBox(
        child: SizedBox.fromSize(
          size: _screen,
          child: MediaQuery(
            data: const MediaQueryData(
              size: _screen,
              devicePixelRatio: _density,
              navigationMode: NavigationMode.directional,
            ),
            child: child,
          ),
        ),
          ),
        ),
        const Directionality(textDirection: TextDirection.ltr, child: _SceneBar()),
      ],
    ),
  );
}

/// Lets the preview show any place, hour and weather. It is not in the television.
class _PreviewCity extends CityService {
  CityPlace? place;
  DayMoment? moment;
  CitySky? sky;

  _PreviewCity(super.preferences, super.weather) {
    // The same choices in the address, to share or test a scene.
    final query = Uri.base.queryParameters;
    place = CityPlace.values.asNameMap()[query['lugar']];
    moment = DayMoment.values.asNameMap()[query['hora']];
    sky = CitySky.values.asNameMap()[query['clima']];
  }

  @override
  CityScene get scene {
    final real = super.scene;
    return CityScene(place ?? real.place, moment ?? real.moment, sky ?? real.sky);
  }

  void choose(void Function() change) {
    change();
    notifyListeners();
  }
}

class _SceneBar extends StatelessWidget {
  const _SceneBar();

  T? _next<T>(List<T> values, T? current) =>
      current == null ? values.first : values.elementAtOrNull(values.indexOf(current) + 1);

  @override
  Widget build(BuildContext context) {
    final city = context.watch<_PreviewCity>();
    Widget chip(String label, String? value, VoidCallback onTap) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: value == null ? const Color(0xFF242424) : const Color(0xFF5A4A24),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '$label: ${value ?? 'real'}',
            style: const TextStyle(fontFamily: 'Figtree', color: Color(0xFFE8E4DA), fontSize: 13),
          ),
        ),
      ),
    );
    return SizedBox(
      height: 38,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          chip('Lugar', city.place?.name, () => city.choose(() => city.place = _next(CityPlace.values, city.place))),
          chip('Hora', city.moment?.name, () => city.choose(() => city.moment = _next(DayMoment.values, city.moment))),
          chip('Clima', city.sky?.name, () => city.choose(() => city.sky = _next(CitySky.values, city.sky))),
        ],
      ),
    );
  }
}

class _LocalClient extends http.BaseClient {
  final _client = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final local = http.Request(request.method, Uri.base.resolve('/hub${request.url.path}${request.url.hasQuery ? '?${request.url.query}' : ''}'));
    local.headers.addAll(request.headers);
    if (request is http.Request) local.bodyBytes = request.bodyBytes;
    return _client.send(local);
  }

  @override
  void close() => _client.close();
}

class _PreviewChannel extends FLauncherChannel {
  static Map<String, Object?> _item(
    int id,
    String package,
    String title,
    int minutes,
    int progress, {
    String? season,
    String? episode,
  }) => {
    'id': id,
    'title': title,
    'packageName': package,
    'duration': minutes * 60000,
    'progressPercent': progress,
    'seasonNumber': season,
    'episodeNumber': episode,
  };

  @override
  Future<bool> checkWatchNextPermission() async => true;

  @override
  Future<List<Map<dynamic, dynamic>>> getWatchNextItems() async => [
    _item(1, 'com.netflix.ninja', 'La ciudad despierta', 48, 60, season: '2', episode: '4'),
    _item(2, 'com.disney.disneyplus', 'La luz del faro', 100, 58),
    _item(3, 'com.crunchyroll.crunchyroid', 'El cerezo y la luna', 24, 35, season: '1', episode: '7'),
  ];

  @override
  Future<Map<String, dynamic>> getActiveNetworkInformation() async => {
    'networkType': NetworkType.Wifi.index,
    'internetAccess': true,
    'wirelessSignalLevel': 4,
  };

  @override
  void addAppsChangedListener(void Function(Map<String, dynamic>) listener) {}

  @override
  void addNetworkChangedListener(void Function(Map<String, dynamic>) listener) {}
}

class _PreviewWallpaper extends ChangeNotifier implements WallpaperService {
  @override
  FLauncherGradient get gradient => FLauncherGradients.greatWhale;

  @override
  bool get isInitialized => true;

  @override
  bool get hasVideoBackground => false;

  @override
  int get wallpaperRevision => 0;

  /// Choosing a wallpaper needs the television.
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _PreviewApps extends ChangeNotifier implements AppsService {
  static App _app(MapEntry<String, (String, int)> e) =>
      App(packageName: e.key, name: e.value.$1, version: '1', hidden: false);

  final _categories = [
    Category.withApplications(
      id: 1,
      name: 'Favorites',
      order: 0,
      sort: CategorySort.manual,
      type: CategoryType.row,
      rowHeight: Category.RowHeight,
      columnsCount: Category.ColumnsCount,
      applications: _favorites.entries.map(_app).toList(),
    ),
    Category.withApplications(
      id: 2,
      name: 'Aplicaciones',
      order: 1,
      sort: CategorySort.manual,
      type: CategoryType.grid,
      rowHeight: Category.RowHeight,
      columnsCount: Category.ColumnsCount,
      applications: _others.entries.map(_app).toList(),
    ),
  ];
  final Map<String, Future<Uint8List>> _tiles = {};

  @override
  bool get initialized => true;
  @override
  int get layoutVersion => 0;
  @override
  List<App> get applications => [for (final c in _categories) ...c.applications];
  @override
  List<Category> get categories => _categories;
  @override
  List<Category> get categoriesWithApps => _categories;
  @override
  List<LauncherSection> get launcherSections => _categories;
  @override
  String? get pendingReorderFocusPackage => null;
  @override
  int? get pendingReorderFocusCategoryId => null;
  @override
  bool isAppInFavorites(App app) => _favorites.containsKey(app.packageName);
  @override
  Future<bool> hasCustomBanner(String packageName) async => false;
  @override
  Future<bool> isDefaultLauncher() async => true;
  @override
  Future<Uint8List> getAppBanner(String packageName) => _tiles[packageName] ??= _tile(packageName);
  @override
  Future<Uint8List> getAppIcon(String packageName) => getAppBanner(packageName);

  /// There is nothing to open here.
  @override
  Future<void> launchApp(App app) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  static Future<Uint8List> _tile(String packageName) async {
    final (name, color) = (_favorites[packageName] ?? _others[packageName])!;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawColor(Color(color), BlendMode.src);
    final text = TextPainter(
      text: TextSpan(
        text: name,
        style: const TextStyle(color: Colors.white, fontSize: 46, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 300);
    text.paint(canvas, Offset((320 - text.width) / 2, (180 - text.height) / 2));
    final image = await recorder.endRecording().toImage(320, 180);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }
}
