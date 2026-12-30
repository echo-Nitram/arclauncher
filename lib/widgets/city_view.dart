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

import 'dart:math';

import 'package:arclauncher/providers/city_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

const kDisplayFont = 'BricolageGrotesque';

/// Colors for what lies over the background, or null without the city.
CityColors? cityColorsOf(BuildContext context) {
  final city = context.watch<CityService?>();
  return city != null && city.enabled ? city.scene.colors : null;
}

/// Texts of this feature. Kept out of the shared translation files so that
/// merging new upstream versions does not conflict.
class CityTexts {
  final bool _es;
  final String _language;

  CityTexts(Locale locale) : _es = locale.languageCode == 'es', _language = locale.languageCode;

  String title(CityScene scene) {
    if (!_es) {
      final place = const {
        CityPlace.rambla: 'the rambla',
        CityPlace.centro: 'downtown',
        CityPlace.puerto: 'the port',
      }[scene.place];
      final what = switch (scene.sky) {
        CitySky.lluvia => 'Rain',
        CitySky.tormenta => 'Storm',
        CitySky.niebla => 'Fog',
        CitySky.nublado when scene.moment == DayMoment.dia => 'Clouds',
        _ => const {
          DayMoment.amanecer: 'Sunrise',
          DayMoment.dia: 'Sunshine',
          DayMoment.atardecer: 'Sunset',
          DayMoment.noche: 'Night',
        }[scene.moment],
      };
      return '$what over\n$place';
    }
    final place = const {
      CityPlace.rambla: 'en\nla rambla',
      CityPlace.centro: 'en\nel Centro',
      CityPlace.puerto: 'en\nel puerto',
    }[scene.place];
    final what = switch (scene.sky) {
      CitySky.lluvia => 'Llueve',
      CitySky.tormenta => 'Tormenta',
      CitySky.niebla => 'Niebla',
      CitySky.nublado when scene.moment == DayMoment.dia => 'Nublado',
      _ => const {
        DayMoment.amanecer: 'Amanece',
        DayMoment.dia: 'Sol',
        DayMoment.atardecer: 'Atardece',
        DayMoment.noche: 'Noche',
      }[scene.moment],
    };
    return '$what $place';
  }

  String detail(CityScene scene, DateTime now, {required int sunrise, required int sunset, int? dryFrom}) {
    final minutes = now.hour * 60 + now.minute;
    String time(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
    if (scene.raining && dryFrom != null) {
      final hour = switch (dryFrom) {
        0 => 'la medianoche',
        1 => 'la 1',
        _ => 'las $dryFrom',
      };
      return _es ? 'para cerca de $hour' : 'until about $dryFrom:00';
    }
    if (minutes < sunrise) return _es ? 'amanece ${time(sunrise)}' : 'sunrise ${time(sunrise)}';
    if (minutes < sunset && scene.moment != DayMoment.noche) return _es ? 'el sol baja ${time(sunset)}' : 'sunset ${time(sunset)}';
    return '';
  }

  String date(DateTime now) {
    final text = DateFormat(_es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', _language).format(now);
    return toBeginningOfSentenceCase(text)!;
  }
}

/// The city as an illustrated poster that fills the screen.
class CityBackground extends StatelessWidget {
  final bool animate;

  const CityBackground({super.key, this.animate = true});

  @override
  Widget build(BuildContext context) {
    final scene = context.watch<CityService>().scene;
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 1200),
          // The old picture stays whole below the new one, or the screen would darken.
          switchOutCurve: const Threshold(0),
          layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: Image.asset(
            scene.asset,
            key: ValueKey(scene.asset),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            excludeFromSemantics: true,
          ),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 1200),
          child: scene.raining
              ? TickerMode(
                  enabled: animate,
                  child: Rain(key: ValueKey(scene.sky), heavy: scene.sky == CitySky.tormenta),
                )
              : const SizedBox.expand(),
        ),
      ],
    );
  }
}

/// Rain that falls in front of the city.
class Rain extends StatefulWidget {
  final bool heavy;

  const Rain({super.key, this.heavy = false});

  @override
  State<Rain> createState() => _RainState();
}

class _RainState extends State<Rain> with SingleTickerProviderStateMixin {
  /// Enough for the drops, and half the work for the television.
  static const _frame = Duration(milliseconds: 33);

  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  void _tick(Duration elapsed) {
    if (elapsed - _last < _frame && elapsed >= _last) return;
    _last = elapsed;
    _time.value = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _RainPainter(_time, widget.heavy ? 90 : 60)));
}

class _RainPainter extends CustomPainter {
  /// Part of the screen where the ground of the pictures begins.
  static const _ground = 0.64;

  final ValueNotifier<double> time;
  final int drops;

  _RainPainter(this.time, this.drops) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(7);
    final near = Path(), far = Path();
    final height = size.height * _ground;
    for (var i = 0; i < drops; i++) {
      final isNear = i.isEven;
      final length = isNear ? 20.0 : 13.0;
      final speed = (isNear ? 1.15 : 0.8) * (0.9 + random.nextDouble() * 0.2);
      final x0 = random.nextDouble() * (size.width + 120);
      final fall = (random.nextDouble() + time.value * speed) % 1;
      final y = fall * (height + length) - length;
      final x = x0 - fall * height * 0.3;
      final bottom = min(y + length, height);
      if (bottom <= y) continue;
      (isNear ? near : far)
        ..moveTo(x, y)
        ..lineTo(x - (bottom - y) * 0.3, bottom);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      far,
      paint
        ..strokeWidth = 1.1
        ..color = const Color(0x66D5E4EA),
    );
    canvas.drawPath(
      near,
      paint
        ..strokeWidth = 1.6
        ..color = const Color(0x99E4EFF3),
    );
  }

  @override
  bool shouldRepaint(_RainPainter old) => old.drops != drops;
}

/// Title of the poster: what happens in the city now.
class CityCaption extends StatelessWidget {
  const CityCaption({super.key});

  @override
  Widget build(BuildContext context) {
    final city = context.watch<CityService>();
    final scene = city.scene;
    final texts = CityTexts(Localizations.localeOf(context));
    final now = city.today;
    final (:sunrise, :sunset) = city.sun;
    final detail = texts.detail(scene, now, sunrise: sunrise, sunset: sunset, dryFrom: city.dryFrom);
    final sunset_ = scene.moment == DayMoment.atardecer;
    // The date falls on the lightest strip of these skies.
    final onOrange = sunset_ && scene.clear && scene.place != CityPlace.centro;
    return Align(
      key: ValueKey(scene),
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.only(top: sunset_ ? 20 : 56),
        child: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 400,
                child: Text(
                  texts.title(scene),
                  semanticsLabel: texts.title(scene).replaceAll('\n', ' '),
                  style: TextStyle(
                    fontFamily: kDisplayFont,
                    color: scene.colors.ink,
                    fontSize: 46,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                [texts.date(now), if (detail.isNotEmpty) detail].join(' · '),
                style: TextStyle(
                  color: onOrange ? const Color(0xFF2A1434) : scene.colors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
