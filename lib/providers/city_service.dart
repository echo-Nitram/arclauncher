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
import 'dart:math';

import 'package:arclauncher/providers/weather_service.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CityPlace { rambla, centro, puerto }

enum DayMoment { amanecer, dia, atardecer, noche }

enum CitySky { despejado, nublado, niebla, lluvia, tormenta }

/// Colors that go with a moment of the day.
class CityColors {
  final Color ink;
  final Color accent;
  final Color card;
  final Color ground;

  const CityColors({required this.ink, required this.accent, required this.card, required this.ground});

  static const cream = Color(0xFFFFF0D2);
  static const dark = Color(0xFF1D1526);

  static const Map<DayMoment, CityColors> of = {
    DayMoment.amanecer: CityColors(
      ink: Color(0xFF2B2838),
      accent: Color(0xFFFFD9A0),
      card: Color(0xFF4B4659),
      ground: Color(0xFF33303F),
    ),
    DayMoment.dia: CityColors(
      ink: Color(0xFF0B2633),
      accent: Color(0xFFFFD36B),
      card: Color(0xFF3F5B6D),
      ground: Color(0xFF2F4654),
    ),
    DayMoment.atardecer: CityColors(
      ink: cream,
      accent: Color(0xFFFFC266),
      card: Color(0xFF3A2C4F),
      ground: Color(0xFF221A33),
    ),
    DayMoment.noche: CityColors(
      ink: Color(0xFFF6EFDF),
      accent: Color(0xFFF2C879),
      card: Color(0xFF1C2747),
      ground: Color(0xFF0A1020),
    ),
  };
}

class CityScene {
  final CityPlace place;
  final DayMoment moment;
  final CitySky sky;

  const CityScene(this.place, this.moment, this.sky);

  bool get clear => sky == CitySky.despejado;
  bool get raining => sky == CitySky.lluvia || sky == CitySky.tormenta;
  String get asset => 'assets/city/${place.name}_${moment.name}${clear ? '' : '_nublado'}.jpg';
  CityColors get colors => CityColors.of[moment]!;

  @override
  bool operator ==(Object other) =>
      other is CityScene && other.place == place && other.moment == moment && other.sky == sky;

  @override
  int get hashCode => Object.hash(place, moment, sky);
}

/// Which view of Montevideo is on screen: a place for each day, with the light
/// of the hour and the weather outside.
class CityService extends ChangeNotifier with WidgetsBindingObserver {
  static const _enabledKey = 'city_background';
  static const _latitude = -34.9011, _longitude = -56.1645;

  /// Uruguay has not changed its clocks since 2015.
  static const _utcOffset = Duration(hours: -3);

  final SharedPreferences _preferences;
  final WeatherService? _weather;
  final DateTime Function() _now;
  late CityScene _scene;
  Timer? _timer;

  CityService(this._preferences, this._weather, {DateTime Function()? now}) : _now = now ?? DateTime.now {
    _scene = _current();
    _weather?.addListener(_update);
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _update());
  }

  bool get enabled => _preferences.getBool(_enabledKey) ?? true;

  Future<void> setEnabled(bool value) async {
    await _preferences.setBool(_enabledKey, value);
    notifyListeners();
  }

  CityScene get scene => _scene;

  /// Date and time in Montevideo.
  DateTime get today => _now().toUtc().add(_utcOffset);

  int? get dryFrom => _weather?.weather?.dryFrom;

  /// Minutes since midnight.
  ({int sunrise, int sunset}) get sun => sunTimes(today);

  CityScene _current() {
    final date = today;
    final minutes = date.hour * 60 + date.minute;
    final (:sunrise, :sunset) = sunTimes(date);
    final moment = minutes < sunrise - 30 || minutes >= sunset + 35
        ? DayMoment.noche
        : minutes < sunrise + 60
        ? DayMoment.amanecer
        : minutes < sunset - 60
        ? DayMoment.dia
        : DayMoment.atardecer;
    final day = DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return CityScene(CityPlace.values[day % CityPlace.values.length], moment, skyFor(_weather?.weather?.code));
  }

  void _update() {
    final scene = _current();
    if (scene == _scene) return;
    _scene = scene;
    notifyListeners();
  }

  static CitySky skyFor(int? code) => switch (code) {
    null || <= 2 => CitySky.despejado,
    45 || 48 => CitySky.niebla,
    >= 95 => CitySky.tormenta,
    _ when Weather.isRain(code) => CitySky.lluvia,
    _ => CitySky.nublado,
  };

  /// Sunrise and sunset in Montevideo, within a couple of minutes (NOAA's
  /// low accuracy equations).
  static ({int sunrise, int sunset}) sunTimes(DateTime date) {
    final day = date.difference(DateTime.utc(date.year)).inDays + 1;
    final g = 2 * pi / 365 * (day - 1 + 0.5);
    final equation =
        229.18 *
        (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g) - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g));
    final declination =
        0.006918 -
        0.399912 * cos(g) +
        0.070257 * sin(g) -
        0.006758 * cos(2 * g) +
        0.000907 * sin(2 * g) -
        0.002697 * cos(3 * g) +
        0.00148 * sin(3 * g);
    const latitude = _latitude * pi / 180;
    final angle =
        acos(cos(90.833 * pi / 180) / (cos(latitude) * cos(declination)) - tan(latitude) * tan(declination)) *
        180 /
        pi;
    final noon = 720 - 4 * _longitude - equation + _utcOffset.inMinutes;
    return (sunrise: (noon - 4 * angle).round(), sunset: (noon + 4 * angle).round());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _update();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _weather?.removeListener(_update);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
