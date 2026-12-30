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

import 'package:arclauncher/providers/weather_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Current temperature and maximum of the day, next to the clock.
class WeatherLabel extends StatelessWidget {
  const WeatherLabel({super.key});

  static IconData iconFor(int code, bool isDay) {
    if (code <= 1) return isDay ? Icons.wb_sunny_outlined : Icons.nightlight_outlined;
    if (code <= 3) return Icons.cloud_outlined;
    if (code <= 48) return Icons.foggy;
    if (code >= 95) return Icons.thunderstorm_outlined;
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) return Icons.ac_unit;
    return Icons.water_drop_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final weather = context.watch<WeatherService?>()?.weather;
    if (weather == null) return const SizedBox.shrink();
    final maximum = Localizations.localeOf(context).languageCode == 'es' ? 'máx' : 'max';
    const shadows = [Shadow(color: Colors.black54, offset: Offset(0, 2), blurRadius: 4)];
    return Padding(
      padding: const EdgeInsets.only(right: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconFor(weather.code, weather.isDay), size: 20, color: const Color(0xFFFFD9A0), shadows: shadows),
          const SizedBox(width: 8),
          Text(
            '${weather.temperature}° · $maximum ${weather.maximum}°',
            style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w600, shadows: shadows),
          ),
        ],
      ),
    );
  }
}
