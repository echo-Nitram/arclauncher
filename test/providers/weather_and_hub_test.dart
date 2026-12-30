import 'dart:async';
import 'dart:convert';

import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/providers/weather_service.dart';
import 'package:arclauncher/widgets/lights_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Behaves like the real hub: commands change the state it reports.
class _FakeHub {
  final Map<String, Map<String, dynamic>> lamps = {
    'a': {'name': 'Mesa', 'on': null, 'brightness': null, 'error': 'Unable to discover'},
    'b': {'name': 'Sillón', 'on': true, 'brightness': 50, 'error': null},
    'c': {'name': 'Cabecera', 'on': false, 'brightness': 12, 'error': null},
  };
  final List<String> commands = [];
  final List<String> hosts = [];
  bool up = true;
  bool rejects = false;
  bool movedLamp = false;
  int searches = 0;
  List<Map<String, dynamic>>? panel;
  String? refusal;
  final List<String> panelQueries = [];

  late final client = MockClient((request) async {
    hosts.add(request.url.host);
    if (!up) throw http.ClientException('down');
    if (request.method == 'GET') {
      if (request.url.path == '/api/panel') {
        panelQueries.add(request.url.query);
        return panel == null
            ? http.Response('', 404)
            : http.Response.bytes(utf8.encode(jsonEncode({'version': 1, 'devices': panel})), 200);
      }
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'devices': [
              for (final e in lamps.entries)
                {'id': e.key, 'name': e.value['name'], 'type': 'light', 'status': e.value},
              {'id': 'tv', 'name': 'TV', 'type': 'chromecast', 'status': {}},
            ],
          }),
        ),
        200,
      );
    }
    final parts = request.url.pathSegments;
    if (parts[1] == 'panel') {
      commands.add('${parts[2]} ${parts[3]} ${request.body}');
      return refusal == null
          ? http.Response('{"ok":true}', 200)
          : http.Response.bytes(utf8.encode(jsonEncode({'detail': refusal})), 400);
    }
    if (parts.last == 'locate') {
      searches++;
      await Future<void>.delayed(const Duration(seconds: 3));
      if (movedLamp) lamps['a']!.addAll({'on': true, 'brightness': 70, 'error': null});
      return http.Response('{"ok":true}', 200);
    }
    commands.add('${parts[2]} ${parts[3]} ${request.body}');
    if (rejects) return http.Response('', 500);
    final body = jsonDecode(request.body) as Map;
    if (parts[3] == 'call') {
      final lamp = lamps[parts[2]]!;
      switch (body['method']) {
        case 'effect':
          lamp['effect_running'] = true;
        case 'stop_effect':
          lamp['effect_running'] = false;
      }
    }
    if (parts[3] == 'power') lamps[parts[2]]!['on'] = body['on'];
    if (parts[3] == 'brightness') lamps[parts[2]]!['brightness'] = body['level'];
    return http.Response('{"ok":true}', 200);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<HubService> connect(WidgetTester tester, _FakeHub fake, {String? saved = '10.0.0.2', String? found}) async {
    SharedPreferences.setMockInitialValues({if (saved != null) 'hub_host': saved});
    final preferences = await SharedPreferences.getInstance();
    final hub = HubService(preferences, client: fake.client, search: () async => found);
    await tester.pump(const Duration(milliseconds: 50));
    return hub;
  }

  Future<void> pumpPanel(WidgetTester tester, HubService hub) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Align(alignment: Alignment.centerRight, child: LightsPanel(hub: hub)),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('weather', () {
    Map<String, dynamic> body(double now, double max) => {
      'current': {'temperature_2m': now, 'weather_code': 2, 'is_day': 1},
      'daily': {
        'temperature_2m_max': [max],
      },
    };

    test('rounds and never shows a maximum below the current temperature', () {
      expect(Weather.fromJson(body(25.1, 25.7)).maximum, 26);
      expect(Weather.fromJson(body(28.4, 25.7)).maximum, 28);
    });

    testWidgets('hides old data and keeps working after a failure', (tester) async {
      var now = DateTime(2026, 12, 23, 10);
      var fail = false;
      final service = WeatherService(
        now: () => now,
        client: MockClient((_) async => fail ? http.Response('', 500) : http.Response(jsonEncode(body(20, 25)), 200)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(service.weather!.temperature, 20);

      fail = true;
      await tester.pump(WeatherService.refreshInterval);
      expect(service.weather, isNotNull);
      now = now.add(WeatherService.maxAge);
      expect(service.weather, isNull);

      fail = false;
      await tester.pump(WeatherService.retryInterval);
      await tester.pump(const Duration(milliseconds: 50));
      expect(service.weather, isNotNull);
      service.dispose();
    });
  });

  group('hub', () {
    testWidgets('reads only the lights and tells which do not answer', (tester) async {
      final hub = await connect(tester, _FakeHub());
      expect(hub.lights.map((l) => l.name), ['Mesa', 'Sillón', 'Cabecera']);
      expect(hub.lights.first.reachable, isFalse);
      expect(hub.lightsOn, 1);
      hub.dispose();
    });

    testWidgets('searches the network and remembers the address', (tester) async {
      final fake = _FakeHub();
      final hub = await connect(tester, fake, saved: null, found: '10.0.0.9');
      expect(hub.connected, isTrue);
      expect(fake.hosts, everyElement('10.0.0.9'));
      expect((await SharedPreferences.getInstance()).getString('hub_host'), '10.0.0.9');
      hub.dispose();
    });

    testWidgets('sends only the last brightness', (tester) async {
      final fake = _FakeHub();
      final hub = await connect(tester, fake);
      for (var i = 0; i < 3; i++) {
        hub.changeBrightness(hub.lights[1], 10);
      }
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 50));
      expect(fake.commands, ['b brightness {"level":80}']);
      expect(hub.lights[1].brightness, 80);
      hub.dispose();
    });

    testWidgets('goes back to the real state when a command fails', (tester) async {
      final fake = _FakeHub()..rejects = true;
      final hub = await connect(tester, fake);
      unawaited(hub.toggle(hub.lights[2]));
      expect(hub.lights[2].on, isTrue);
      await tester.pump(const Duration(milliseconds: 50));
      expect(hub.lights[2].on, isFalse);
      expect(hub.failed, isTrue);
      hub.dispose();
    });
  });

  group('panel', () {
    testWidgets('is handled with the remote', (tester) async {
      final fake = _FakeHub();
      final hub = await connect(tester, fake);
      await pumpPanel(tester, hub);

      // Sillón is the first reachable one.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 300));
      expect(fake.commands, ['b brightness {"level":60}', 'c power {"on":true}']);

      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 300));
      expect(fake.commands.skip(2), ['b power {"on":false}', 'c power {"on":false}']);
      expect(find.text('Not reachable'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      hub.dispose();
    });

    testWidgets('looks for the missing lamps when it opens', (tester) async {
      final fake = _FakeHub()..movedLamp = true;
      final hub = await connect(tester, fake);
      await pumpPanel(tester, hub);
      hub.openPanel();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Searching…'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('70%'), findsOneWidget);
      expect(find.text('Searching…'), findsNothing);

      // Nothing else is missing.
      hub.openPanel();
      await tester.pump(const Duration(seconds: 4));
      expect(fake.searches, 1);
      hub.dispose();
    });

    testWidgets('gives access to the functions of the color lamp', (tester) async {
      final fake = _FakeHub();
      fake.lamps['c']!.addAll({
        'capabilities': {'color': true, 'color_temp': [1700, 6500]},
        'on': true,
        'color_temp': 2700,
        'rgb': '#ff575f',
        'color_mode': 'color',
        'sleep_timer_min': 20,
      });
      final hub = await connect(tester, fake);
      await pumpPanel(tester, hub);
      Future<void> press(List<LogicalKeyboardKey> keys) async {
        for (final key in keys) {
          await tester.sendKeyEvent(key);
          await tester.pump(const Duration(milliseconds: 200));
        }
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 50));
      }

      const down = LogicalKeyboardKey.arrowDown, right = LogicalKeyboardKey.arrowRight;
      const ok = LogicalKeyboardKey.select;
      await press([down, down, ok]);
      expect(find.text('Brightness'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await press([right]);
      await press([down, right, right]);
      await press([down, right]);
      await press([down, right, ok]);
      await press([down, ok]);
      expect(find.text('Stop'), findsOneWidget);
      await press([ok]);
      await press([down, ok]);
      await press([down, right]);
      expect(fake.commands, [
        'c brightness {"level":22}',
        'c call {"method":"set_color","params":{"color":"#ff7a00"}}',
        'c call {"method":"set_color_temp","params":{"kelvin":3100}}',
        'c call {"method":"preset","params":{"name":"lectura"}}',
        'c call {"method":"effect","params":{"name":"vela"}}',
        'c call {"method":"stop_effect","params":{}}',
        'c call {"method":"night_mode","params":{"on":true}}',
        'c call {"method":"sleep_timer","params":{"minutes":30}}',
      ]);
      hub.dispose();
    });

    group('with any device', () {
      Map<String, dynamic> heater() => {
        'id': 'h',
        'name': 'Estufa',
        'type': 'heater',
        'icon': 'device',
        'room': 'Comedor',
        'available': true,
        'summary': 'Prendida',
        'controls': [
          {'id': 'power', 'kind': 'toggle', 'label': 'Prendida', 'value': true},
          {'id': 'level', 'kind': 'range', 'label': 'Nivel', 'value': 95, 'min': 0, 'max': 100, 'step': 10, 'unit': '%'},
          {
            'id': 'mode',
            'kind': 'choice',
            'label': 'Modo',
            'value': 'eco',
            'options': [
              {'value': 'eco', 'label': 'Eco'},
              {'value': 'max', 'label': 'Fuerte'},
            ],
          },
          {'id': 'volume', 'kind': 'step', 'label': 'Volumen'},
          {'id': 'boost', 'kind': 'action', 'label': 'Impulso'},
          {'id': 'temp', 'kind': 'info', 'label': 'Temperatura', 'text': '21'},
          {'id': 'x', 'kind': 'something_newer', 'label': 'Futuro'},
        ],
      };

      Future<void> press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
        for (final key in keys) {
          await tester.sendKeyEvent(key);
          await tester.pump(const Duration(milliseconds: 200));
        }
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 50));
      }

      const down = LogicalKeyboardKey.arrowDown, right = LogicalKeyboardKey.arrowRight;
      const ok = LogicalKeyboardKey.select;

      testWidgets('handles kinds that the app does not know', (tester) async {
        final fake = _FakeHub()..panel = [heater()];
        final hub = await connect(tester, fake);
        await pumpPanel(tester, hub);
        expect(find.text('Devices'), findsOneWidget);
        await press(tester, [ok]);
        await press(tester, [ok]);
        await press(tester, [down, right]);
        await press(tester, [down, right, ok]);
        await press(tester, [down, LogicalKeyboardKey.arrowLeft]);
        await press(tester, [down, ok]);
        expect(find.text('Done'), findsOneWidget);
        await press(tester, [down, ok, down, ok]);
        expect(find.text('Futuro'), findsOneWidget);
        expect(fake.commands, [
          'h power {"value":false}',
          'h level {"value":100}',
          'h mode {"value":"max"}',
          'h volume {"value":-1}',
          'h boost {"value":null}',
        ]);
        expect(fake.panelQueries.last, 'refresh=h');
        expect(tester.takeException(), isNull);
        hub.dispose();
      });

      testWidgets('shows the reason that the hub gives', (tester) async {
        final fake = _FakeHub()
          ..panel = [heater()]
          ..refusal = 'Necesita la mopa puesta';
        final hub = await connect(tester, fake);
        await pumpPanel(tester, hub);
        await press(tester, [ok, ok]);
        expect(find.text('Necesita la mopa puesta'), findsOneWidget);
        hub.dispose();
      });

      testWidgets('notices the devices added to the hub', (tester) async {
        final fake = _FakeHub()..panel = [heater()];
        final hub = await connect(tester, fake);
        expect(hub.newDevices, isEmpty);

        fake.panel = [heater(), heater()..addAll({'id': 'n', 'name': 'Enchufe', 'room': 'Otros'})];
        await tester.pump(const Duration(minutes: 2));
        await tester.pump(const Duration(milliseconds: 50));
        expect(hub.newDevices, {'n'});

        await pumpPanel(tester, hub);
        hub.openPanel();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Enchufe'), findsOneWidget);
        expect(find.text('New'), findsOneWidget);
        hub.closePanel();
        await tester.pump(const Duration(milliseconds: 50));
        expect(hub.newDevices, isEmpty);
        hub.dispose();
      });
    });

    testWidgets('offers to search again without a hub', (tester) async {
      final fake = _FakeHub()..up = false;
      final hub = await connect(tester, fake);
      await pumpPanel(tester, hub);
      expect(find.textContaining('not found'), findsOneWidget);

      fake.up = true;
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.text('Sillón'), findsOneWidget);
      hub.dispose();
    });
  });
}
