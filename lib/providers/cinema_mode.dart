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

import 'package:arclauncher/models/watch_next_item.dart';
import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/providers/watch_next_service.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What to do with the lights.
enum CinemaLights { room, all, dim, pick, keep }

enum LightTreatment { off, dim, keep }

enum CinemaStep { lights, climate, open }

enum CinemaStepState { doing, done, failed }

/// Prepares the house to watch something: lights, air conditioner if it is hot
/// and what was being watched. It can be undone until the app opens.
class CinemaMode extends ChangeNotifier {
  static const hotFrom = 26;
  static const coolTo = 23;
  static const dimLevel = 20;
  static const _choiceKey = 'cinema_lights';

  /// Time to regret, also when there is nothing to wait for.
  static const pause = Duration(milliseconds: 2500);

  final HubService _hub;
  final WatchNextService _watchNext;
  final SharedPreferences _preferences;

  final Map<CinemaStep, CinemaStepState> _steps = {};
  final List<Future<bool> Function()> _undo = [];
  Future<void>? _work;
  Future<void>? _sent;
  bool _cancelled = false;
  bool _disposed = false;

  CinemaMode(this._hub, this._watchNext, this._preferences);

  Map<CinemaStep, CinemaStepState> get steps => _steps;
  bool get started => _work != null;
  bool get cancelled => _cancelled;

  WatchNextItem? get item => _watchNext.items.where((i) => i.title.trim().isNotEmpty).firstOrNull;

  /// Only the lights that are on need a decision.
  List<HubLight> get lit => _hub.connected ? _hub.lights.where((l) => l.on == true).toList() : const [];

  List<HubLight> get litInRoom {
    final room = _hub.tvRoom;
    final ids = {for (final d in _hub.devices) if (d.room == room) d.id};
    return lit.where((l) => ids.contains(l.id)).toList();
  }

  String? get room => _hub.tvRoom;

  List<CinemaLights> get choices {
    final all = lit.length, near = litInRoom.length;
    return [
      if (near > 0) CinemaLights.room,
      if (all > near) CinemaLights.all,
      CinemaLights.dim,
      if (all > 1) CinemaLights.pick,
      CinemaLights.keep,
    ];
  }

  /// The choice of the last time, when it still makes sense.
  CinemaLights get lastChoice {
    final name = _preferences.getString(_choiceKey);
    return choices.where((c) => c.name == name).firstOrNull ?? choices.first;
  }

  Map<HubLight, LightTreatment> planFor(CinemaLights choice) => switch (choice) {
    CinemaLights.room => {for (final l in litInRoom) l: LightTreatment.off},
    CinemaLights.all => {for (final l in lit) l: LightTreatment.off},
    CinemaLights.dim => {for (final l in litInRoom.isEmpty ? lit : litInRoom) l: LightTreatment.dim},
    CinemaLights.pick || CinemaLights.keep => const {},
  };

  double? get ambient {
    final text = _hub.climate?.value('temp_current')?.toString();
    return text == null ? null : double.tryParse(text.replaceAll(RegExp('[^0-9.,-]'), '').replaceAll(',', '.'));
  }

  bool get _needsClimate =>
      _hub.connected && (ambient ?? 0) >= hotFrom && _hub.climate?.value('switch') == false;

  Future<void> start(CinemaLights choice, [Map<HubLight, LightTreatment>? picked]) {
    if (lit.isNotEmpty) _preferences.setString(_choiceKey, choice.name);
    return _work ??= _run(picked ?? planFor(choice));
  }

  Future<void> _run(Map<HubLight, LightTreatment> plan) async {
    final wait = Future<void>.delayed(pause);
    await (_sent = Future.wait([_setLights(plan), if (_needsClimate) _coolDown()]));
    await wait;
    final current = item;
    if (_cancelled || _disposed || current == null) return;
    _set(CinemaStep.open, CinemaStepState.doing);
    // A last moment to press Back.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (_cancelled || _disposed) return;
    await _watchNext.launchItem(current);
    _set(CinemaStep.open, CinemaStepState.done);
  }

  Future<void> _setLights(Map<HubLight, LightTreatment> plan) async {
    final changes = plan.entries.where((e) => e.value != LightTreatment.keep).toList();
    if (changes.isEmpty) return;
    _set(CinemaStep.lights, CinemaStepState.doing);
    final results = await Future.wait([
      for (final MapEntry(key: light, value: treatment) in changes) _setLight(light, treatment),
    ]);
    _set(CinemaStep.lights, results.contains(false) ? CinemaStepState.failed : CinemaStepState.done);
  }

  Future<bool> _setLight(HubLight light, LightTreatment treatment) {
    if (treatment == LightTreatment.off) {
      _undo.add(() => _hub.setLight(light, on: true));
      return _hub.setLight(light, on: false);
    }
    // It is already as low as it should be.
    if (light.brightness <= dimLevel) return Future.value(true);
    _undo.add(() => _hub.setLight(light, on: true, brightness: light.brightness));
    return _hub.setLight(light, on: true, brightness: dimLevel);
  }

  Future<void> _coolDown() async {
    final climate = _hub.climate!;
    _set(CinemaStep.climate, CinemaStepState.doing);
    final before = {for (final id in const ['mode', 'temp_set']) id: ?climate.value(id)};
    // In this order, since turned off it may ignore the rest.
    _undo.add(() => _hub.setControls(climate, {...before, 'switch': false}));
    final ok = await _hub.setControls(climate, const {'switch': true, 'mode': 'cold', 'temp_set': coolTo});
    _set(CinemaStep.climate, ok ? CinemaStepState.done : CinemaStepState.failed);
  }

  /// Leaves the house as it was. Returns whether everything obeyed.
  Future<bool> cancel() async {
    if (_cancelled) return true;
    _cancelled = true;
    _notify();
    await _sent;
    final results = await Future.wait(_undo.map((undo) => undo()));
    return !results.contains(false);
  }

  void _set(CinemaStep step, CinemaStepState state) {
    _steps[step] = state;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
