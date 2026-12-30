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

import 'package:arclauncher/providers/city_service.dart';
import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/providers/watch_next_service.dart';
import 'package:arclauncher/widgets/cinema_panel.dart';
import 'package:arclauncher/widgets/city_view.dart';
import 'package:arclauncher/widgets/lights_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kHouseRowHeight = 66.0;

/// Texts of this feature. Kept out of the shared translation files so that
/// merging new upstream versions does not conflict.
class HouseTexts {
  final bool _es;

  HouseTexts(Locale locale) : _es = locale.languageCode == 'es';

  factory HouseTexts.of(BuildContext context) => HouseTexts(Localizations.localeOf(context));

  String get cinemaDetail => _es ? 'Luces y aire' : 'Lights and air';
  String get climate => _es ? 'Aire' : 'Air';
  String get lights => _es ? 'Luces' : 'Lights';
  String get vacuum => _es ? 'Aspiradora' : 'Vacuum';
  String get relax => 'Relax';
  String get relaxDetail => _es ? 'Luz baja' : 'Low light';
  String get night => _es ? 'Buenas noches' : 'Good night';
  String get nightDetail => _es ? 'La lámpara baja sola' : 'Fades out';
  String get home => _es ? 'Casa' : 'Home';
  String get noHub => _es ? 'Sin conexión' : 'Not reachable';
  String get done => _es ? 'Listo' : 'Done';
  String get doing => _es ? 'Un momento…' : 'One moment…';
  String get failed => _es ? 'No respondió' : 'No answer';
  String get off => _es ? 'Apagado' : 'Off';
  String get help => _es ? '◀ ▶ temperatura   ·   OK apaga   ·   Atrás termina' : '◀ ▶ temperature   ·   OK off   ·   Back ends';

  String inside(String temperature) {
    final degrees = double.tryParse(temperature.replaceAll('°', '').replaceAll(',', '.'));
    final text = degrees == null ? temperature : '${degrees.round()}°';
    return _es ? 'Adentro $text' : 'Inside $text';
  }
  String lightsOn(int n) => n == 0
      ? (_es ? 'Apagadas' : 'Off')
      : _es
      ? (n == 1 ? '1 prendida' : '$n prendidas')
      : '$n on';
}

/// Scenes and devices of the house, below the favorite apps.
class HouseRow extends StatefulWidget {
  final VoidCallback? onFocused;

  const HouseRow({super.key, this.onFocused});

  @override
  State<HouseRow> createState() => _HouseRowState();
}

class _HouseRowState extends State<HouseRow> {
  /// What each scene answered, for a moment.
  final Map<String, String> _answers = {};
  bool _adjusting = false;

  Future<void> _runScene(HubService hub, String id, HouseTexts texts) async {
    if (_answers[id] == texts.doing) return;
    setState(() => _answers[id] = texts.doing);
    final ok = await hub.runScene(id);
    if (!mounted) return;
    setState(() => _answers[id] = ok ? texts.done : texts.failed);
    await Future<void>.delayed(const Duration(seconds: 3));
    if (mounted) setState(() => _answers.remove(id));
  }

  Future<void> _openCinema() async {
    final preferences = await SharedPreferences.getInstance();
    if (mounted) await showCinemaPanel(context, preferences);
  }

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<HubService>();
    final watching = context.select<WatchNextService, String?>(
      (s) => s.items.where((i) => i.title.trim().isNotEmpty).firstOrNull?.title.trim(),
    );
    final texts = HouseTexts.of(context);
    final colors = cityColorsOf(context) ?? CityColors.of[DayMoment.noche]!;
    final climate = hub.connected ? hub.climate : null;
    final vacuum = hub.connected ? hub.vacuum : null;
    final adjusting = _adjusting && climate != null;

    final cards = <(double, Widget)>[
      (
        196,
        _HouseCard(
          key: const ValueKey('house_cinema'),
          icon: Icons.movie_creation_outlined,
          title: CinemaTexts.of(context).title,
          detail: watching ?? texts.cinemaDetail,
          colors: colors,
          highlighted: true,
          onPressed: _openCinema,
        ),
      ),
      if (hub.connected && hub.scenes.containsKey('relax'))
        (
          136,
          _HouseCard(
            key: const ValueKey('house_relax'),
            icon: Icons.weekend_outlined,
            title: texts.relax,
            detail: _answers['relax'] ?? texts.relaxDetail,
            colors: colors,
            onPressed: () => _runScene(hub, 'relax', texts),
          ),
        ),
      if (hub.connected && hub.scenes.containsKey('buenas-noches'))
        (
          232,
          _HouseCard(
            key: const ValueKey('house_night'),
            icon: Icons.bedtime_outlined,
            title: texts.night,
            detail: _answers['buenas-noches'] ?? texts.nightDetail,
            colors: colors,
            onPressed: () => _runScene(hub, 'buenas-noches', texts),
          ),
        ),
      if (climate != null)
        (
          176,
          _ClimateCard(
            key: const ValueKey('house_climate'),
            hub: hub,
            device: climate,
            texts: texts,
            colors: colors,
            adjusting: adjusting,
            onAdjust: (value) => setState(() => _adjusting = value),
          ),
        ),
      if (hub.connected && hub.lights.isNotEmpty)
        (
          170,
          _HouseCard(
            key: const ValueKey('house_lights'),
            icon: hub.lightsOn > 0 ? Icons.lightbulb : Icons.lightbulb_outline,
            title: texts.lights,
            detail: texts.lightsOn(hub.lightsOn),
            colors: colors,
            onPressed: () => showLightsPanel(context),
          ),
        ),
      if (vacuum != null)
        (
          194,
          _HouseCard(
            key: const ValueKey('house_vacuum'),
            icon: Icons.cleaning_services_outlined,
            title: texts.vacuum,
            detail: vacuum.available ? vacuum.summary : texts.noHub,
            colors: colors,
            onPressed: () => showLightsPanel(context, deviceId: vacuum.id),
          ),
        ),
      if (!hub.connected && !hub.loading)
        (
          205,
          _HouseCard(
            key: const ValueKey('house_offline'),
            icon: Icons.home_outlined,
            title: texts.home,
            detail: texts.noHub,
            colors: colors,
            onPressed: () => showLightsPanel(context),
          ),
        ),
    ];

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (focused) widget.onFocused?.call();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final weights = cards.fold(0.0, (sum, c) => sum + c.$1);
              final width = constraints.maxWidth - gap * (cards.length - 1);
              // The few cards shown without the hub do not fill the row.
              final unit = width / (weights < 900 ? 1104 : weights);
              return SizedBox(
                height: kHouseRowHeight,
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  maxWidth: double.infinity,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, (weight, card)) in cards.indexed)
                        AnimatedContainer(
                          key: card.key,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          width: weight * unit,
                          height: kHouseRowHeight,
                          margin: EdgeInsets.only(left: i == 0 ? 0 : gap),
                          child: card,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          SizedBox(
            height: 20,
            child: adjusting
                ? Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Center(
                      child: Text(texts.help, style: const TextStyle(color: Color(0xFFE4DFD2), fontSize: 12.5, height: 1.2)),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

class _HouseCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final String detail;
  final CityColors colors;
  final bool highlighted;

  /// Takes the place of the icon and the texts.
  final Widget? content;
  final VoidCallback onPressed;
  final KeyEventResult Function(KeyEvent event)? onKey;
  final VoidCallback? onBlur;

  const _HouseCard({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.colors,
    required this.onPressed,
    this.highlighted = false,
    this.content,
    this.onKey,
    this.onBlur,
  });

  @override
  State<_HouseCard> createState() => _HouseCardState();
}

class _HouseCardState extends State<_HouseCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final text = widget.highlighted ? CityColors.dark : const Color(0xFFF6EFDF);
    return Semantics(
      button: true,
      label: '${widget.title}, ${widget.detail}',
      excludeSemantics: true,
      child: Focus(
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (!focused) return widget.onBlur?.call();
          // The whole home page is in view from here.
          Scrollable.maybeOf(context, axis: Axis.vertical)?.position.animateTo(
            0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
          );
        },
        onKeyEvent: (_, event) {
          final result = widget.onKey?.call(event) ?? KeyEventResult.ignored;
          if (result != KeyEventResult.ignored) return result;
          if (!isSelectKey(event.logicalKey)) return KeyEventResult.ignored;
          if (event is KeyDownEvent) widget.onPressed();
          return KeyEventResult.handled;
        },
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _focused ? -4 : 0, 0),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: widget.highlighted ? colors.accent : colors.card,
              borderRadius: BorderRadius.circular(10),
            ),
            // Over the content, so that focusing does not move it.
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _focused ? (widget.highlighted ? Colors.white : colors.accent) : Colors.transparent,
                width: 3,
              ),
            ),
            child: widget.content ?? Row(
              children: [
                Icon(widget.icon, size: 22, color: widget.highlighted ? CityColors.dark : colors.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: kDisplayFont,
                          color: text,
                          fontSize: 15,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        widget.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: text.withValues(alpha: 0.85),
                          fontSize: 13,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// OK turns the air conditioner on and lets the arrows change the temperature.
class _ClimateCard extends StatefulWidget {
  final HubService hub;
  final HubDevice device;
  final HouseTexts texts;
  final CityColors colors;
  final bool adjusting;
  final ValueChanged<bool> onAdjust;

  const _ClimateCard({
    super.key,
    required this.hub,
    required this.device,
    required this.texts,
    required this.colors,
    required this.adjusting,
    required this.onAdjust,
  });

  @override
  State<_ClimateCard> createState() => _ClimateCardState();
}

class _ClimateCardState extends State<_ClimateCard> {
  Timer? _idle;

  HubDevice get device => widget.device;
  bool get _on => device.value('switch') == true;
  HubControl? get _temperature => device.controls.where((c) => c.id == 'temp_set').firstOrNull;

  void _adjust(bool value) {
    _idle?.cancel();
    if (value) {
      _idle = Timer(const Duration(seconds: 8), () {
        if (mounted) widget.onAdjust(false);
      });
    }
    if (value != widget.adjusting) widget.onAdjust(value);
  }

  void _setPower(bool on) => widget.hub.setControls(device, {'switch': on});

  void _onPressed() {
    // Another kind of device: its own page has everything.
    if (_temperature == null || device.value('switch') is! bool) {
      showLightsPanel(context, deviceId: device.id);
    } else if (widget.adjusting) {
      _adjust(false);
      _setPower(false);
    } else {
      if (!_on) _setPower(true);
      _adjust(true);
    }
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (!widget.adjusting) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.gameButtonB) {
      if (event is KeyDownEvent) _adjust(false);
      return KeyEventResult.handled;
    }
    final step = switch (key) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (step == 0) return KeyEventResult.ignored;
    if (event is KeyUpEvent) return KeyEventResult.handled;
    final control = _temperature!;
    final current = (control.value as num?)?.round() ?? 23;
    final next = (current + step * control.step).clamp(control.min, control.max);
    _adjust(true);
    if (next != current) widget.hub.run(device, control, next);
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = widget.texts;
    final inside = device.value('temp_current')?.toString();
    final degrees = (_temperature?.value as num?)?.round();
    final card = _HouseCard(
      icon: Icons.ac_unit,
      title: texts.climate,
      detail: _on && !widget.adjusting
          ? (degrees == null ? device.summary : _summary(degrees))
          : inside == null
          ? (_on ? device.summary : texts.off)
          : texts.inside(inside),
      colors: widget.colors,
      onPressed: _onPressed,
      onKey: _onKey,
      onBlur: () => _adjust(false),
      content: !widget.adjusting || degrees == null
          ? null
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Icon(Icons.arrow_left, size: 30, color: Color(0xCCF6EFDF)),
                Text(
                  '$degrees°',
                  style: const TextStyle(
                    fontFamily: kDisplayFont,
                    color: Color(0xFFF6EFDF),
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Icon(Icons.arrow_right, size: 30, color: Color(0xCCF6EFDF)),
              ],
            ),
    );
    // Always here, since adding it later would lose the focus.
    // The remote's Back key arrives as a request to leave the page.
    return PopScope(
      canPop: !widget.adjusting,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _adjust(false);
      },
      child: card,
    );
  }

  /// What the hub last said may not include what was just chosen.
  String _summary(int degrees) {
    final mode = device.controls.where((c) => c.id == 'mode').firstOrNull;
    final name = mode?.options.where((o) => o.value == mode.value).firstOrNull?.label;
    return name == null ? '$degrees°' : '$name $degrees°';
  }
}
