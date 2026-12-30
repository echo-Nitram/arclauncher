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

  /// Null for the lamps that only have white light.
  final LampFeatures? features;

  const HubLight({required this.id, required this.name, required this.on, required this.brightness, this.features});

  bool get reachable => on != null;

  HubLight copyWith({bool? on, int? brightness, LampFeatures? features}) => HubLight(
    id: id,
    name: name,
    on: on ?? this.on,
    brightness: brightness ?? this.brightness,
    features: features ?? this.features,
  );

  static HubLight? fromJson(Map<String, dynamic> json) {
    if (json['type'] != 'light') return null;
    final status = (json['status'] as Map?) ?? const {};
    return HubLight(
      id: json['id'].toString(),
      name: json['name'].toString(),
      on: status['error'] == null ? status['on'] as bool? : null,
      brightness: ((status['brightness'] as num?)?.round() ?? 100).clamp(1, 100),
      features: LampFeatures.fromJson(status),
    );
  }
}

/// State of a lamp with color, shades of white and effects.
class LampFeatures {
  final int minKelvin;
  final int maxKelvin;
  final int kelvin;

  /// Null while the light is white.
  final int? rgb;
  final bool effect;
  final bool nightLight;

  /// Minutes left before it turns off by itself; 0 when there is no timer.
  final int timer;

  const LampFeatures({
    required this.minKelvin,
    required this.maxKelvin,
    required this.kelvin,
    this.rgb,
    this.effect = false,
    this.nightLight = false,
    this.timer = 0,
  });

  static LampFeatures? fromJson(Map<dynamic, dynamic> status) {
    final capabilities = (status['capabilities'] as Map?) ?? const {};
    final range = capabilities['color_temp'];
    if (capabilities['color'] != true || range is! List) return null;
    final min = (range[0] as num).toInt(), max = (range[1] as num).toInt();
    final rgb = status['rgb'] as String?;
    return LampFeatures(
      minKelvin: min,
      maxKelvin: max,
      kelvin: ((status['color_temp'] as num?)?.toInt() ?? 2700).clamp(min, max),
      rgb: status['color_mode'] == 'color' && rgb != null ? int.tryParse(rgb.replaceFirst('#', ''), radix: 16) : null,
      effect: status['effect_running'] == true,
      nightLight: status['night_mode'] == true,
      timer: (status['sleep_timer_min'] as num?)?.toInt() ?? 0,
    );
  }

  /// Choosing a light ends the effect and the night light, as in the lamp.
  LampFeatures withLight({int? rgb, int? kelvin}) => LampFeatures(
    minKelvin: minKelvin,
    maxKelvin: maxKelvin,
    kelvin: kelvin ?? this.kelvin,
    rgb: rgb,
    timer: timer,
  );

  LampFeatures copyWith({bool? effect, bool? nightLight, int? timer}) => LampFeatures(
    minKelvin: minKelvin,
    maxKelvin: maxKelvin,
    kelvin: kelvin,
    rgb: rgb,
    effect: effect ?? this.effect,
    nightLight: nightLight ?? this.nightLight,
    timer: timer ?? this.timer,
  );
}

/// Something that a device of the hub can do or tell. The hub describes it, so
/// that this app needs to know nothing about the kinds of devices.
class HubControl {
  final String id;

  /// One of: toggle, range, choice, step, action, info.
  final String kind;
  final String label;
  final Object? value;
  final int min;
  final int max;
  final int step;
  final String unit;
  final List<({Object value, String label})> options;

  const HubControl({
    required this.id,
    required this.kind,
    required this.label,
    this.value,
    this.min = 0,
    this.max = 100,
    this.step = 10,
    this.unit = '',
    this.options = const [],
  });

  factory HubControl.fromJson(Map<dynamic, dynamic> json) => HubControl(
    id: json['id'].toString(),
    kind: json['kind'].toString(),
    label: json['label'].toString(),
    value: json['kind'] == 'info' ? json['text'] : json['value'],
    min: (json['min'] as num?)?.toInt() ?? 0,
    max: (json['max'] as num?)?.toInt() ?? 100,
    step: (json['step'] as num?)?.toInt() ?? 10,
    unit: json['unit']?.toString() ?? '',
    options: [
      for (final o in (json['options'] as List?) ?? const []) (value: o['value'] as Object, label: o['label'].toString()),
    ],
  );

  HubControl withValue(Object? value) => HubControl(
    id: id,
    kind: kind,
    label: label,
    value: value,
    min: min,
    max: max,
    step: step,
    unit: unit,
    options: options,
  );
}

class HubDevice {
  final String id;
  final String name;
  final String icon;
  final String room;
  final bool available;
  final String summary;
  final List<HubControl> controls;

  /// Lamps have controls of their own.
  final HubLight? light;

  const HubDevice({
    required this.id,
    required this.name,
    this.icon = 'device',
    this.room = '',
    this.available = true,
    this.summary = '',
    this.controls = const [],
    this.light,
  });

  /// Null for what an older hub, which describes no controls, cannot offer.
  static HubDevice? fromJson(Map<String, dynamic> json) {
    final light = HubLight.fromJson(json);
    final controls = json['controls'] as List?;
    if (light == null && controls == null) return null;
    return HubDevice(
      id: json['id'].toString(),
      name: json['name'].toString(),
      icon: json['icon']?.toString() ?? 'light',
      room: json['room']?.toString() ?? '',
      available: json['available'] as bool? ?? light!.reachable,
      summary: json['summary']?.toString() ?? '',
      controls: [for (final c in controls ?? const []) HubControl.fromJson(c as Map)],
      light: light,
    );
  }

  Object? value(String control) => controls.where((c) => c.id == control).firstOrNull?.value;

  HubDevice copyWith({HubLight? light, List<HubControl>? controls}) => HubDevice(
    id: id,
    name: name,
    icon: icon,
    room: room,
    available: available,
    summary: summary,
    controls: controls ?? this.controls,
    light: light ?? this.light,
  );
}

/// Controls the devices of the house through the home hub that runs on a computer of the
/// network. The hub keeps the credentials of the lamps; none are stored here.
class HubService extends ChangeNotifier with WidgetsBindingObserver {
  static const port = 8420;
  static const _hostKey = 'hub_host';
  static const _knownKey = 'hub_known_devices';
  static const _homeInterval = Duration(minutes: 2);
  static const _panelInterval = Duration(seconds: 12);

  /// Pause between searches of the network that nobody asked for.
  static const _searchInterval = Duration(minutes: 15);
  static const _commandTimeout = Duration(seconds: 12);

  final SharedPreferences _preferences;
  final http.Client _client;
  final Future<String?> Function() _search;

  List<HubDevice> _devices = const [];

  /// Devices whose state the hub has to read again before answering.
  final Set<String> _touched = {};
  Map<String, String> _scenes = const {};
  bool _connected = false;
  bool _loading = false;
  String? _failure;
  String? _done;
  bool _locating = false;
  bool _panelOpen = false;
  bool _disposed = false;
  DateTime? _lastSearch;
  Timer? _timer;
  int _commands = 0;
  int _sending = 0;
  final Map<String, Timer> _pending = {};

  HubService(this._preferences, {http.Client? client, Future<String?> Function()? search})
    : _client = client ?? http.Client(),
      _search = search ?? searchHub {
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  List<HubDevice> get devices => _devices;
  List<HubLight> get lights => [for (final d in _devices) ?d.light];

  /// Devices added to the hub since the panel was last opened.
  Set<String> get newDevices {
    final known = _preferences.getStringList(_knownKey);
    return known == null ? const {} : _devices.map((d) => d.id).toSet().difference(known.toSet());
  }

  /// Names of the scenes prepared in the hub, by id.
  Map<String, String> get scenes => _scenes;

  /// Where the television is, as told by the hub.
  String? get tvRoom => _devices.where((d) => d.icon == 'tv' && d.room.isNotEmpty).firstOrNull?.room;
  HubDevice? get climate => _devices.where((d) => d.icon == 'climate' && d.available).firstOrNull;
  HubDevice? get vacuum => _devices.where((d) => d.icon == 'vacuum').firstOrNull;

  bool get connected => _connected;
  bool get loading => _loading;

  /// Whether the hub is looking for the lamps that do not answer.
  bool get locating => _locating;

  /// Whether the last command was not carried out.
  bool get failed => _failure != null;

  /// What the hub said about it, if anything.
  String get failure => _failure ?? '';

  /// Last action carried out, as device/control.
  String? get done => _done;
  int get lightsOn => lights.where((l) => l.on == true).length;

  void openPanel() {
    _panelOpen = true;
    _failure = _done = null;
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
    if (_locating || !_connected || uri == null || _devices.every((d) => d.available)) return;
    _locating = true;
    _notify();
    try {
      await _client.post(uri).timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Devices not located: $e');
    }
    _touched.addAll(_devices.where((d) => !d.available).map((d) => d.id));
    await refresh();
    _locating = false;
    _notify();
  }

  void closePanel() {
    _panelOpen = false;
    if (newDevices.isNotEmpty) {
      _preferences.setStringList(_knownKey, [..._preferences.getStringList(_knownKey)!, ...newDevices]);
      _notify();
    }
    _schedule();
  }

  Future<void> refresh({bool searchNow = false}) async {
    if (_loading || _disposed) return;
    _loading = true;
    _timer?.cancel();
    scheduleMicrotask(_notify);
    final commands = _commands;
    var devices = await _fetchDevices();
    if (devices == null && _maySearch(searchNow)) {
      _lastSearch = DateTime.now();
      final host = await _search();
      if (host != null && !_disposed) {
        await _preferences.setString(_hostKey, host);
        devices = await _fetchDevices();
      }
    }
    _loading = false;
    if (_disposed) return;
    _connected = devices != null;
    // An answer requested before a command would undo it on screen.
    final current = commands == _commands && _pending.isEmpty && _sending == 0;
    if (devices != null && current) {
      _devices = devices;
      if (!_preferences.containsKey(_knownKey)) {
        _preferences.setStringList(_knownKey, [for (final d in devices) d.id]);
      }
    }
    if (devices != null && _scenes.isEmpty) unawaited(_fetchScenes());
    _schedule();
    if (!current) {
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 1), refresh);
    }
    _notify();
  }

  Future<void> toggle(HubLight light) async {
    if (light.on == null) return;
    await _setPower([light], !light.on!);
  }

  Future<void> turnAllOff() => _setPower(lights.where((l) => l.on == true).toList(), false);

  /// The meaning of the value depends on the kind of control.
  Future<void> run(HubDevice device, HubControl control, [Object? value]) async {
    Future<String?> send() => _post('/api/panel/${device.id}/${control.id}', {'value': value});
    if (!const ['step', 'action'].contains(control.kind)) {
      _replaceDevice(
        device.id,
        (d) => d.copyWith(controls: [for (final c in d.controls) c.id == control.id ? c.withValue(value) : c]),
      );
    }
    if (control.kind == 'range') return _sendLast(device.id, control.id, send);
    _commands++;
    _failure = _done = null;
    _notify();
    _sending++;
    final failure = await send();
    _sending--;
    if (failure == null) _done = '${device.id}/${control.id}';
    _finish([device.id], failure);
  }

  /// Sends only the last value when the key is pressed several times.
  void changeBrightness(HubLight light, int step) {
    if (light.on != true) return;
    final level = (light.brightness + step).clamp(10, 100);
    if (level == light.brightness) return;
    _replace(light.id, (l) => l.copyWith(brightness: level));
    _sendLast(light.id, 'brightness', () => _post('/api/devices/${light.id}/brightness', {'level': level}));
  }

  void setColor(HubLight light, int rgb) {
    _replaceFeatures(light.id, (f) => f.withLight(rgb: rgb));
    _callLast(light.id, 'light', 'set_color', {'color': '#${rgb.toRadixString(16).padLeft(6, '0')}'});
  }

  void setWhite(HubLight light, int kelvin) {
    _replaceFeatures(light.id, (f) => f.withLight(kelvin: kelvin));
    _callLast(light.id, 'light', 'set_color_temp', {'kelvin': kelvin});
  }

  void setPreset(HubLight light, String name) {
    _replaceFeatures(light.id, (f) => f.withLight());
    _callLast(light.id, 'light', 'preset', {'name': name});
  }

  /// Null stops the effect in progress.
  void setEffect(HubLight light, String? name) {
    _replaceFeatures(light.id, (f) => f.copyWith(effect: name != null, nightLight: false), on: name != null);
    _callLast(light.id, 'light', name == null ? 'stop_effect' : 'effect', {if (name != null) 'name': name});
  }

  void setNightLight(HubLight light, bool on) {
    _replaceFeatures(light.id, (f) => f.copyWith(nightLight: on, effect: false));
    _callLast(light.id, 'light', 'night_mode', {'on': on});
  }

  /// Zero removes the timer.
  void setTimer(HubLight light, int minutes) {
    _replaceFeatures(light.id, (f) => f.copyWith(timer: minutes), on: false);
    _callLast(light.id, 'timer', minutes == 0 ? 'cancel_sleep_timer' : 'sleep_timer', {
      if (minutes > 0) 'minutes': minutes,
    });
  }

  /// Returns whether the lamp obeyed.
  Future<bool> setLight(HubLight light, {required bool on, int? brightness}) => _obey([light.id], () async {
    _replace(light.id, (l) => l.copyWith(on: on, brightness: brightness));
    if (brightness == null) return _post('/api/devices/${light.id}/power', {'on': on});
    return _post('/api/devices/${light.id}/brightness', {'level': brightness});
  });

  /// Sets several controls of a device, one after the other.
  Future<bool> setControls(HubDevice device, Map<String, Object> values) => _obey([device.id], () async {
    _replaceDevice(
      device.id,
      (d) => d.copyWith(controls: [for (final c in d.controls) values.containsKey(c.id) ? c.withValue(values[c.id]) : c]),
    );
    for (final MapEntry(:key, :value) in values.entries) {
      final failure = await _post('/api/panel/${device.id}/$key', {'value': value});
      if (failure != null) return failure;
    }
    return null;
  });

  Future<bool> runScene(String id) =>
      _obey([for (final d in _devices) if (d.light != null) d.id], () => _post('/api/scenes/$id/run', const {}));

  Future<bool> _obey(List<String> ids, Future<String?> Function() send) async {
    _commands++;
    _failure = _done = null;
    _sending++;
    final failure = await send();
    _sending--;
    _finish(ids, failure);
    return failure == null;
  }

  /// Every choice of light also turns the lamp on.
  void _replaceFeatures(String id, LampFeatures Function(LampFeatures) change, {bool on = true}) =>
      _replace(id, (l) => l.features == null ? l : l.copyWith(on: on ? true : null, features: change(l.features!)));

  void _callLast(String id, String kind, String method, Map<String, Object> params) =>
      _sendLast(id, kind, () => _post('/api/devices/$id/call', {'method': method, 'params': params}));

  void _sendLast(String id, String kind, Future<String?> Function() send) {
    _commands++;
    _failure = _done = null;
    final key = '$id/$kind';
    _pending.remove(key)?.cancel();
    _pending[key] = Timer(const Duration(milliseconds: 350), () async {
      _pending.remove(key);
      _sending++;
      final failure = await send();
      _sending--;
      _finish([id], failure);
    });
  }

  Future<void> _setPower(List<HubLight> lights, bool on) async {
    if (lights.isEmpty) return;
    _commands++;
    _failure = _done = null;
    for (final light in lights) {
      _pending.remove('${light.id}/brightness')?.cancel();
      _pending.remove('${light.id}/light')?.cancel();
      _replace(light.id, (l) => l.copyWith(on: on));
    }
    _sending++;
    final results = await Future.wait(lights.map((l) => _post('/api/devices/${l.id}/power', {'on': on})));
    _sending--;
    _finish([for (final l in lights) l.id], results.nonNulls.firstOrNull);
  }

  void _finish(List<String> ids, String? failure) {
    if (_disposed) return;
    _commands++;
    _touched.addAll(ids);
    _failure = failure;
    _notify();
    // Shows what the devices really did.
    refresh();
  }

  void _replace(String id, HubLight Function(HubLight) change) =>
      _replaceDevice(id, (d) => d.light == null ? d : d.copyWith(light: change(d.light!)));

  void _replaceDevice(String id, HubDevice Function(HubDevice) change) {
    _devices = [for (final d in _devices) d.id == id ? change(d) : d];
    _notify();
  }

  Uri? _uri(String path, [Map<String, String>? query]) {
    final host = _preferences.getString(_hostKey);
    return host == null ? null : Uri.http('$host:$port', path, query);
  }

  Future<List<HubDevice>?> _fetchDevices() async {
    final touched = {..._touched};
    var uri = _uri('/api/panel', touched.isEmpty ? null : {'refresh': touched.join(',')});
    if (uri == null) return null;
    try {
      var response = await _client.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode == 404) {
        // An older hub: only the lights can be handled.
        uri = _uri('/api/devices')!;
        response = await _client.get(uri).timeout(const Duration(seconds: 20));
      }
      if (response.statusCode != 200) return null;
      final devices = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['devices'] as List;
      final result = devices.map((d) => HubDevice.fromJson((d as Map).cast())).whereType<HubDevice>().toList();
      _touched.removeAll(touched);
      return result;
    } catch (e) {
      debugPrint('Hub not available: $e');
      return null;
    }
  }

  Future<void> _fetchScenes() async {
    try {
      final response = await _client.get(_uri('/api/scenes')!).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;
      final scenes = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['scenes'] as List;
      _scenes = {for (final s in scenes) s['id'].toString(): s['name'].toString()};
      _notify();
    } catch (e) {
      debugPrint('Scenes not available: $e');
    }
  }

  /// Returns what went wrong, or null.
  Future<String?> _post(String path, Map<String, Object?> body) async {
    final uri = _uri(path);
    if (uri == null) return '';
    try {
      final response = await _client
          .post(uri, headers: {'content-type': 'application/json'}, body: jsonEncode(body))
          .timeout(_commandTimeout);
      if (response.statusCode == 200) return null;
      // Only the reasons given for a wrong request are meant to be read.
      return response.statusCode == 400
          ? (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['detail'].toString()
          : '';
    } catch (e) {
      debugPrint('Hub command failed: $e');
      return '';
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
    for (final timer in _pending.values) {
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
