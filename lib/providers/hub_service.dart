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

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class HubLight {
  final String id;
  final String name;

  /// Null when the lamp does not answer (unplugged or out of reach).
  final bool? on;
  final int brightness;

  const HubLight({required this.id, required this.name, required this.on, required this.brightness});

  bool get reachable => on != null;

  HubLight copyWith({bool? on, int? brightness}) =>
      HubLight(id: id, name: name, on: on ?? this.on, brightness: brightness ?? this.brightness);

  static HubLight? fromJson(Map<String, dynamic> json) {
    if (json['type'] != 'light') return null;
    final status = (json['status'] as Map?) ?? const {};
    return HubLight(
      id: json['id'].toString(),
      name: json['name'].toString(),
      on: status['error'] == null ? status['on'] as bool? : null,
      brightness: ((status['brightness'] as num?)?.round() ?? 100).clamp(1, 100),
    );
  }
}

/// Controls the lamps through the home hub that runs on a computer of the
/// network. The hub keeps the credentials of the lamps; none are stored here.
class HubService extends ChangeNotifier with WidgetsBindingObserver {
  static const port = 8420;
  static const _hostKey = 'hub_host';
  static const _homeInterval = Duration(minutes: 2);
  static const _panelInterval = Duration(seconds: 12);

  /// Pause between searches of the network that nobody asked for.
  static const _searchInterval = Duration(minutes: 15);
  static const _commandTimeout = Duration(seconds: 12);

  final SharedPreferences _preferences;
  final http.Client _client;
  final Future<String?> Function() _search;

  List<HubLight> _lights = const [];
  bool _connected = false;
  bool _loading = false;
  bool _failed = false;
  bool _locating = false;
  bool _panelOpen = false;
  bool _disposed = false;
  DateTime? _lastSearch;
  Timer? _timer;
  int _commands = 0;
  final Map<String, Timer> _pendingBrightness = {};

  HubService(this._preferences, {http.Client? client, Future<String?> Function()? search})
    : _client = client ?? http.Client(),
      _search = search ?? searchHub {
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  List<HubLight> get lights => _lights;
  bool get connected => _connected;
  bool get loading => _loading;

  /// Whether the hub is looking for the lamps that do not answer.
  bool get locating => _locating;

  /// Whether the last command was not carried out.
  bool get failed => _failed;
  int get lightsOn => _lights.where((l) => l.on == true).length;

  void openPanel() {
    _panelOpen = true;
    _failed = false;
    unawaited(_openPanel());
  }

  Future<void> _openPanel() async {
    await refresh(searchNow: true);
    await locate();
  }

  /// The router changes the addresses of the lamps now and then. The hub finds
  /// them by itself after a while; this asks it to do so right away.
  Future<void> locate() async {
    final uri = _uri('/api/devices/locate');
    if (_locating || !_connected || uri == null || _lights.every((l) => l.reachable)) return;
    _locating = true;
    _notify();
    try {
      await _client.post(uri).timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Lamps not located: $e');
    }
    await refresh();
    _locating = false;
    _notify();
  }

  void closePanel() {
    _panelOpen = false;
    _schedule();
  }

  Future<void> refresh({bool searchNow = false}) async {
    if (_loading || _disposed) return;
    _loading = true;
    _timer?.cancel();
    scheduleMicrotask(_notify);
    final commands = _commands;
    var lights = await _fetchLights();
    if (lights == null && _maySearch(searchNow)) {
      _lastSearch = DateTime.now();
      final host = await _search();
      if (host != null && !_disposed) {
        await _preferences.setString(_hostKey, host);
        lights = await _fetchLights();
      }
    }
    _loading = false;
    if (_disposed) return;
    _connected = lights != null;
    // An answer requested before a command would undo it on screen.
    if (lights != null && commands == _commands) _lights = lights;
    _schedule();
    _notify();
  }

  Future<void> toggle(HubLight light) async {
    if (light.on == null) return;
    await _setPower([light], !light.on!);
  }

  Future<void> turnAllOff() => _setPower(_lights.where((l) => l.on == true).toList(), false);

  /// Sends only the last value when the key is pressed several times.
  void changeBrightness(HubLight light, int step) {
    if (light.on != true) return;
    final level = (light.brightness + step).clamp(10, 100);
    if (level == light.brightness) return;
    _commands++;
    _failed = false;
    _replace(light.id, (l) => l.copyWith(brightness: level));
    _pendingBrightness.remove(light.id)?.cancel();
    _pendingBrightness[light.id] = Timer(const Duration(milliseconds: 350), () async {
      _pendingBrightness.remove(light.id);
      _finish(await _post(light.id, 'brightness', {'level': level}));
    });
  }

  Future<void> _setPower(List<HubLight> lights, bool on) async {
    if (lights.isEmpty) return;
    _commands++;
    _failed = false;
    for (final light in lights) {
      _pendingBrightness.remove(light.id)?.cancel();
      _replace(light.id, (l) => l.copyWith(on: on));
    }
    final results = await Future.wait(lights.map((l) => _post(l.id, 'power', {'on': on})));
    _finish(results.every((ok) => ok));
  }

  void _finish(bool ok) {
    if (_disposed) return;
    _commands++;
    if (!ok) {
      _failed = true;
      _notify();
    }
    // Shows what the lamps really did.
    refresh();
  }

  void _replace(String id, HubLight Function(HubLight) change) {
    _lights = [for (final l in _lights) l.id == id ? change(l) : l];
    _notify();
  }

  Uri? _uri(String path) {
    final host = _preferences.getString(_hostKey);
    return host == null ? null : Uri.http('$host:$port', path);
  }

  Future<List<HubLight>?> _fetchLights() async {
    final uri = _uri('/api/devices');
    if (uri == null) return null;
    try {
      // The hub waits for the lamps that do not answer.
      final response = await _client.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final devices = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['devices'] as List;
      return devices.map((d) => HubLight.fromJson((d as Map).cast())).whereType<HubLight>().toList();
    } catch (e) {
      debugPrint('Hub not available: $e');
      return null;
    }
  }

  Future<bool> _post(String id, String action, Map<String, Object> body) async {
    final uri = _uri('/api/devices/$id/$action');
    if (uri == null) return false;
    try {
      final response = await _client
          .post(uri, headers: {'content-type': 'application/json'}, body: jsonEncode(body))
          .timeout(_commandTimeout);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Hub command failed: $e');
      return false;
    }
  }

  bool _maySearch(bool now) =>
      now || _lastSearch == null || DateTime.now().difference(_lastSearch!) >= _searchInterval;

  void _schedule() {
    _timer?.cancel();
    if (_disposed) return;
    _timer = Timer(_panelOpen ? _panelInterval : _homeInterval, refresh);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    for (final timer in _pendingBrightness.values) {
      timer.cancel();
    }
    WidgetsBinding.instance.removeObserver(this);
    _client.close();
    super.dispose();
  }
}

/// Looks for the hub in the local network, since the router may change the
/// address of the computer.
Future<String?> searchHub() async {
  final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  final networks = <String>{
    for (final interface in interfaces)
      for (final address in interface.addresses)
        if (_isPrivate(address.rawAddress)) address.address.substring(0, address.address.lastIndexOf('.')),
  };
  for (final network in networks) {
    final hosts = [for (var i = 1; i < 255; i++) '$network.$i'];
    for (var i = 0; i < hosts.length; i += 64) {
      final found = await Future.wait(hosts.sublist(i, min(i + 64, hosts.length)).map(_isHub));
      final index = found.indexOf(true);
      if (index >= 0) return hosts[i + index];
    }
  }
  return null;
}

bool _isPrivate(List<int> a) =>
    a[0] == 10 || (a[0] == 192 && a[1] == 168) || (a[0] == 172 && a[1] >= 16 && a[1] < 32);

Future<bool> _isHub(String host) async {
  try {
    final socket = await Socket.connect(host, HubService.port, timeout: const Duration(milliseconds: 700));
    socket.destroy();
    final response = await http
        .get(Uri.http('$host:${HubService.port}', '/api/rooms'))
        .timeout(const Duration(seconds: 5));
    return response.statusCode == 200 && (jsonDecode(response.body) as Map).containsKey('devices');
  } catch (_) {
    return false;
  }
}
