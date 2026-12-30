import 'dart:convert';

import 'package:arclauncher/models/watch_next_item.dart';
import 'package:arclauncher/providers/cinema_mode.dart';
import 'package:arclauncher/providers/city_service.dart';
import 'package:arclauncher/providers/dock_hero_controller.dart';
import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/providers/weather_service.dart';
import 'package:arclauncher/widgets/cinema_panel.dart';
import 'package:arclauncher/widgets/city_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mocks.dart';
import '../mocks.mocks.dart';

class _House {
  final commands = <String>[];
  double inside = 27.5;
  bool climateOn = false;
  final lights = {
    'mesa': ('Comedor', true, 70),
    'cocina': ('Cocina', true, 100),
    'cabecera': ('Dormitorio', false, 40),
  };

  late final client = MockClient((request) async {
    if (request.method == 'POST') {
      commands.add('${request.url.pathSegments.skip(1).join('/')} ${request.body}');
      return http.Response('{}', 200);
    }
    if (request.url.path == '/api/scenes') return http.Response('{"scenes":[]}', 200);
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'devices': [
            {'id': 'tv', 'name': 'TV', 'icon': 'tv', 'room': 'Comedor', 'available': true, 'controls': []},
            for (final MapEntry(key: id, value: (room, on, level)) in lights.entries)
              {
                'id': id,
                'name': id,
                'type': 'light',
                'room': room,
                'available': true,
                'controls': [],
                'status': {'on': on, 'brightness': level, 'error': null},
              },
            {
              'id': 'ac',
              'name': 'Aire',
              'icon': 'climate',
              'available': true,
              'controls': [
                {'id': 'switch', 'kind': 'toggle', 'label': '', 'value': climateOn},
                {'id': 'temp_set', 'kind': 'range', 'label': '', 'value': 19},
                {'id': 'mode', 'kind': 'choice', 'label': '', 'value': 'hot', 'options': []},
                {'id': 'temp_current', 'kind': 'info', 'label': '', 'text': '$inside°'},
              ],
            },
          ],
        }),
      ),
      200,
    );
  });
}

void main() {
  test('the light of the scene follows the sun of Montevideo', () async {
    SharedPreferences.setMockInitialValues({});
    // Published times: 5:33 and 20:01 in this date; 7:52 and 17:41 in June.
    final summer = CityService.sunTimes(DateTime.utc(2026, 12, 30));
    expect(summer.sunset, closeTo(20 * 60 + 1, 3));
    expect(summer.sunrise, closeTo(5 * 60 + 33, 4));
    expect(CityService.sunTimes(DateTime.utc(2026, 6, 21)).sunset, closeTo(17 * 60 + 41, 4));
  });

  testWidgets('chooses place, moment and sky', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    CityScene at(int hour) {
      final city = CityService(preferences, null, now: () => DateTime.utc(2026, 12, 30, hour + 3));
      final scene = city.scene;
      city.dispose();
      return scene;
    }

    expect([at(3), at(6), at(13), at(20), at(20)].map((s) => s.moment), [
      DayMoment.noche,
      DayMoment.amanecer,
      DayMoment.dia,
      DayMoment.atardecer,
      DayMoment.atardecer,
    ]);
    expect(at(13).place, at(20).place);
    expect([null, 0, 3, 45, 61, 81, 73, 95].map(CityService.skyFor), [
      CitySky.despejado,
      CitySky.despejado,
      CitySky.nublado,
      CitySky.niebla,
      CitySky.lluvia,
      CitySky.lluvia,
      CitySky.nublado,
      CitySky.tormenta,
    ]);
  });

  testWidgets('every scene has its picture', (tester) async {
    for (final place in CityPlace.values) {
      for (final moment in DayMoment.values) {
        for (final sky in CitySky.values) {
          expect((await rootBundle.load(CityScene(place, moment, sky).asset)).lengthInBytes, greaterThan(1000));
        }
      }
    }
  });

  test('tells when the rain ends', () {
    Weather parse(int code) => Weather.fromJson({
      'current': {'temperature_2m': 20, 'weather_code': code, 'is_day': 1},
      'daily': {
        'temperature_2m_max': [21],
      },
      'hourly': {
        'time': ['2026-12-30T17:00', '2026-12-30T18:00', '2026-12-30T19:00'],
        'weather_code': [code, 61, 2],
      },
    });
    expect(parse(61).dryFrom, 19);
    expect(parse(1).dryFrom, isNull);
    const scene = CityScene(CityPlace.centro, DayMoment.dia, CitySky.lluvia);
    expect(CityTexts(const Locale('es')).title(scene).replaceAll('\n', ' '), 'Llueve en el Centro');
  });

  testWidgets('the city stays until an app is chosen, and returns', (tester) async {
    final watchNext = MockWatchNextService();
    when(watchNext.items).thenReturn([]);
    final hero = DockHeroController(watchNext, hasHome: () => true);
    addTearDown(hero.dispose);
    final apps = [for (final p in ['a', 'b', 'c']) fakeApp(packageName: p, name: p, version: "1")];
    hero.focusApp(apps[0], apps);
    await tester.pump(const Duration(seconds: 5));
    expect(hero.app, isNull, reason: 'that focus was not a choice');

    hero.focusApp(apps[1], apps);
    await tester.pump(const Duration(milliseconds: 500));
    hero.focusApp(apps[2], apps);
    await tester.pump(const Duration(milliseconds: 500));
    expect(hero.app, isNull);
    await tester.pump(const Duration(milliseconds: 500));
    expect(hero.app, apps[2]);
    hero.focusApp(apps[1], apps);
    expect(hero.app, isNull);
    await tester.pump(DockHeroController.dwell);
    expect(hero.app, apps[1]);
    await tester.pump(DockHeroController.idleTime);
    expect(hero.app, isNull);
  });

  group('cinema mode', () {
    final item = WatchNextItem(id: 1, title: 'La serie', packageName: 'x');
    late _House house;
    late HubService hub;
    late MockWatchNextService watchNext;
    late SharedPreferences preferences;

    Future<CinemaMode> prepare(WidgetTester tester, {void Function(_House)? change}) async {
      SharedPreferences.setMockInitialValues({'hub_host': '10.0.0.2'});
      preferences = await SharedPreferences.getInstance();
      house = _House();
      change?.call(house);
      watchNext = MockWatchNextService();
      when(watchNext.items).thenReturn([item]);
      hub = HubService(preferences, client: house.client, search: () async => null);
      await tester.pump(const Duration(milliseconds: 50));
      return CinemaMode(hub, watchNext, preferences);
    }

    testWidgets('turns off the lights of the room, cools and opens', (tester) async {
      final mode = await prepare(tester);
      expect(mode.choices, CinemaLights.values);
      mode.start(CinemaLights.room);
      await tester.pump(const Duration(milliseconds: 100));
      verifyNever(watchNext.launchItem(any));
      await tester.pump(const Duration(seconds: 4));
      expect(house.commands, containsAll(['devices/mesa/power {"on":false}', 'panel/ac/switch {"value":true}']));
      expect(house.commands, contains('panel/ac/temp_set {"value":23}'));
      expect(house.commands.where((c) => c.contains('cocina') || c.contains('cabecera')), isEmpty);
      verify(watchNext.launchItem(item)).called(1);
      expect(mode.lastChoice, CinemaLights.room);
      hub.dispose();
    });

    testWidgets('leaves the air conditioner alone when it is not hot', (tester) async {
      for (final change in [(_House h) => h.inside = 25.5, (_House h) => h.climateOn = true]) {
        final mode = await prepare(tester, change: change);
        mode.start(CinemaLights.keep);
        await tester.pump(const Duration(seconds: 4));
        expect(house.commands, isEmpty);
        hub.dispose();
      }
    });

    testWidgets('cancelling restores everything and opens nothing', (tester) async {
      final mode = await prepare(tester);
      mode.start(CinemaLights.dim);
      await tester.pump(const Duration(milliseconds: 500));
      expect(house.commands, contains('devices/mesa/brightness {"level":20}'));
      house.commands.clear();
      mode.cancel();
      await tester.pump(const Duration(seconds: 5));
      expect(house.commands, contains('devices/mesa/brightness {"level":70}'));
      final climate = house.commands.where((c) => c.startsWith('panel/ac'));
      expect(climate, [
        'panel/ac/mode {"value":"hot"}',
        'panel/ac/temp_set {"value":19}',
        'panel/ac/switch {"value":false}',
      ]);
      verifyNever(watchNext.launchItem(any));
      hub.dispose();
    });

    testWidgets('is handled with the remote', (tester) async {
      final mode = await prepare(tester);
      tester.view.physicalSize = const Size(961, 541);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('es'),
          supportedLocales: const [Locale('es'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => TextButton(
              autofocus: true,
              onPressed: () => showDialog<void>(context: context, builder: (_) => CinemaPanel(mode: mode)),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(milliseconds: 400));
      }

      await press(LogicalKeyboardKey.enter);
      expect(find.text('Apagar las del comedor'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await press(LogicalKeyboardKey.arrowDown);
      }
      await press(LogicalKeyboardKey.enter);
      expect(find.text('Listo, empezar'), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(find.text('¿Qué hacemos con las luces?'), findsOneWidget);
      expect(house.commands, isEmpty);
      await press(LogicalKeyboardKey.enter);
      expect(house.commands, isNotEmpty, reason: 'going back must keep the focus on a choice');
      await press(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('abrir'), findsOneWidget);
      expect(find.text('Modo cine'), findsNothing);
      verifyNever(watchNext.launchItem(any));
      hub.dispose();
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
