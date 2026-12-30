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

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

class Weather {
  final int temperature;
  final int maximum;

  /// WMO weather interpretation code.
  final int code;
  final bool isDay;

  /// Hour of the day at which the rain should end, if it rains now and the
  /// forecast says so.
  final int? dryFrom;

  const Weather({
    required this.temperature,
    required this.maximum,
    required this.code,
    required this.isDay,
    this.dryFrom,
  });

  static bool isRain(int code) => (code >= 51 && code <= 67) || (code >= 80 && code <= 82) || code >= 95;

  static int? _dryFrom(Map<String, dynamic> json, int code) {
    final hourly = json['hourly'] as Map?;
    if (!isRain(code) || hourly == null) return null;
    final times = hourly['time'] as List, codes = hourly['weather_code'] as List;
    // The first hour is the current one.
    for (var i = 1; i < codes.length; i++) {
      if (codes[i] is num && !isRain((codes[i] as num).toInt())) return DateTime.parse(times[i] as String).hour;
    }
    return null;
  }

  factory Weather.fromJson(Map<String, dynamic> json) {
    final current = json['current'] as Map<String, dynamic>;
    final temperature = (current['temperature_2m'] as num).round();
    final forecast = ((json['daily']['temperature_2m_max'] as List).first as num).round();
    return Weather(
      temperature: temperature,
      // The measured temperature may exceed the forecast.
      maximum: forecast < temperature ? temperature : forecast,
      code: (current['weather_code'] as num).toInt(),
      isDay: current['is_day'] == 1,
      dryFrom: _dryFrom(json, (current['weather_code'] as num).toInt()),
    );
  }
}

/// Today's weather in Montevideo. Data by Open-Meteo.com (CC BY 4.0), which
/// needs neither an account nor a key.
class WeatherService extends ChangeNotifier with WidgetsBindingObserver {
  static final _uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
    'latitude': '-34.9011',
    'longitude': '-56.1645',
    'current': 'temperature_2m,weather_code,is_day',
    'daily': 'temperature_2m_max',
    'hourly': 'weather_code',
    'forecast_hours': '12',
    'timezone': 'America/Montevideo',
    'forecast_days': '1',
  });
  static const refreshInterval = Duration(minutes: 30);
  static const retryInterval = Duration(minutes: 5);

  /// Older data is hidden instead of being shown as current.
  static const maxAge = Duration(hours: 3);

  final http.Client _client;
  final DateTime Function() _now;
  Weather? _weather;
  DateTime? _updatedAt;
  Timer? _timer;
  bool _loading = false;
  bool _disposed = false;

  WeatherService({http.Client? client, DateTime Function()? now})
    : _client = client ?? http.Client(),
      _now = now ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  Weather? get weather => _updatedAt != null && _now().difference(_updatedAt!) < maxAge ? _weather : null;

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    _loading = true;
    _timer?.cancel();
    var next = retryInterval;
    try {
      final response = await _client.get(_uri).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        _weather = Weather.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
        _updatedAt = _now();
        next = refreshInterval;
      }
    } catch (e) {
      debugPrint('Weather not available: $e');
    }
    _loading = false;
    if (_disposed) return;
    _timer = Timer(next, refresh);
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_updatedAt == null || _now().difference(_updatedAt!) >= refreshInterval) refresh();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _client.close();
    super.dispose();
  }
}
