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

import 'package:arclauncher/providers/hub_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _accent = Color(0xFFF2B66D);
const _light = Color(0xFFF4F1EA);
const _muted = Color(0xFFB9C0C1);
const _row = Color(0xFF132630);
const _chip = Color(0xFF29424F);
const _dark = Color(0xFF0B1820);

class _Named {
  final String es;
  final String en;

  const _Named(this.es, this.en);

  String text(bool spanish) => spanish ? es : en;
}

const _colors = {
  0xFF0000: _Named('Rojo', 'Red'),
  0xFF7A00: _Named('Naranja', 'Orange'),
  0xFFD400: _Named('Amarillo', 'Yellow'),
  0x00FF40: _Named('Verde', 'Green'),
  0x00FFD0: _Named('Turquesa', 'Turquoise'),
  0x40B0FF: _Named('Celeste', 'Light blue'),
  0x0000FF: _Named('Azul', 'Blue'),
  0x8A2BE2: _Named('Violeta', 'Violet'),
  0xFF00FF: _Named('Magenta', 'Magenta'),
  0xFF4FA3: _Named('Rosa', 'Pink'),
};

// The keys are the names that the hub knows.
const _presets = {
  'relax': _Named('Relax', 'Relax'),
  'lectura': _Named('Lectura', 'Reading'),
  'cine': _Named('Cine', 'Cinema'),
  'concentracion': _Named('Concentración', 'Focus'),
  'noche': _Named('Noche', 'Night'),
};
const _effects = {
  'vela': _Named('Vela', 'Candle'),
  'respirar': _Named('Respirar', 'Breathe'),
  'fiesta': _Named('Fiesta', 'Party'),
  'amanecer': _Named('Amanecer', 'Sunrise'),
  'atardecer': _Named('Atardecer', 'Sunset'),
};
const _timers = [0, 15, 30, 45, 60, 90, 120];

class _Texts {
  final bool es;

  _Texts(BuildContext context) : es = Localizations.localeOf(context).languageCode == 'es';

  String get brightness => es ? 'Brillo' : 'Brightness';
  String get off => es ? 'Apagada' : 'Off';
  String get color => 'Color';
  String get white => es ? 'Blanco' : 'White';
  String get warm => es ? 'Cálido' : 'Warm';
  String get neutral => es ? 'Neutro' : 'Neutral';
  String get cold => es ? 'Frío' : 'Cold';
  String get preset => es ? 'Ambiente' : 'Mood';
  String get effect => es ? 'Efecto' : 'Effect';
  String get running => es ? 'En curso' : 'Running';
  String get stop => es ? 'Detener' : 'Stop';
  String get night => es ? 'Luz nocturna' : 'Night light';
  String get timer => es ? 'Se apaga sola' : 'Turns off by itself';
  String get no => 'No';
  String get yes => es ? 'Sí' : 'Yes';
  String minutes(int n) => es ? 'en $n min' : 'in $n min';
  String get failed => es ? 'La luz no respondió. Probá de nuevo.' : 'The light did not answer. Try again.';
  String get helpArrows => es ? '◀ ▶ cambia' : '◀ ▶ changes';
  String get helpChoose => es ? '◀ ▶ elige  ·  OK aplica' : '◀ ▶ chooses  ·  OK applies';
  String get helpSwitch => es ? 'OK prende y apaga' : 'OK switches';
  String get helpBrightness => es ? '◀ ▶ brillo  ·  OK prende y apaga' : '◀ ▶ brightness  ·  OK switches';
}

/// Everything that a color lamp can do, one function per line: up and down
/// change the function; left and right, its value.
class LampControls extends StatefulWidget {
  final HubService hub;
  final HubLight light;

  const LampControls({super.key, required this.hub, required this.light});

  @override
  State<LampControls> createState() => _LampControlsState();
}

class _LampControlsState extends State<LampControls> {
  static const _whiteStep = 400;
  int _color = 0;
  int _preset = 0;
  int _effect = 0;
  String? _help;

  HubLight get light => widget.light;
  LampFeatures get lamp => widget.light.features!;

  @override
  void initState() {
    super.initState();
    final rgb = lamp.rgb;
    if (rgb != null) _color = _nearestColor(rgb);
  }

  static int _nearestColor(int rgb) {
    int distance(int other) => [16, 8, 0].fold(0, (sum, shift) {
      final d = ((rgb >> shift) & 255) - ((other >> shift) & 255);
      return sum + d * d;
    });
    final colors = _colors.keys.toList();
    return List.generate(colors.length, (i) => i).reduce((a, b) => distance(colors[b]) < distance(colors[a]) ? b : a);
  }

  void _moveColor(int step) {
    setState(() => _color = (_color + step) % _colors.length);
    _applyColor();
  }

  void _applyColor() => widget.hub.setColor(light, _colors.keys.elementAt(_color));

  void _moveWhite(int step) =>
      widget.hub.setWhite(light, (lamp.kelvin + step * _whiteStep).clamp(lamp.minKelvin, lamp.maxKelvin));

  void _moveTimer(int step) {
    // The lamp counts down, so the time left is rarely one of the options.
    final options = step > 0 ? _timers.where((m) => m > lamp.timer) : _timers.reversed.where((m) => m < lamp.timer);
    if (options.isNotEmpty) widget.hub.setTimer(light, options.first);
  }

  @override
  Widget build(BuildContext context) {
    final texts = _Texts(context);
    final on = light.on == true;
    final isWhite = on && lamp.rgb == null && !lamp.effect && !lamp.nightLight;
    final isColor = on && lamp.rgb != null && !lamp.effect && !lamp.nightLight;
    final effects = [if (lamp.effect) texts.stop, for (final e in _effects.values) e.text(texts.es)];
    final effect = min(_effect, effects.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _line(
                texts.brightness,
                on ? '${light.brightness}%' : texts.off,
                texts.helpBrightness,
                autofocus: true,
                onMove: (step) => widget.hub.changeBrightness(light, step * 10),
                onSelect: () => widget.hub.toggle(light),
                child: ControlBar(value: on ? light.brightness / 100 : 0),
              ),
              _line(
                texts.color,
                isColor ? _colors.values.elementAt(_color).text(texts.es) : '',
                texts.helpArrows,
                onMove: _moveColor,
                onSelect: _applyColor,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final (i, rgb) in _colors.keys.indexed)
                      _Swatch(color: Color(0xFF000000 | rgb), selected: i == _color, active: isColor),
                  ],
                ),
              ),
              _line(
                texts.white,
                !isWhite
                    ? ''
                    : lamp.kelvin < 3300
                    ? texts.warm
                    : lamp.kelvin < 5000
                    ? texts.neutral
                    : texts.cold,
                texts.helpArrows,
                onMove: _moveWhite,
                onSelect: () => _moveWhite(0),
                child: _WhiteScale(
                  value: (lamp.kelvin - lamp.minKelvin) / (lamp.maxKelvin - lamp.minKelvin),
                  active: isWhite,
                ),
              ),
              _line(
                texts.preset,
                '',
                texts.helpChoose,
                onMove: (step) => setState(() => _preset = (_preset + step) % _presets.length),
                onSelect: () => widget.hub.setPreset(light, _presets.keys.elementAt(_preset)),
                child: ControlChips(labels: [for (final p in _presets.values) p.text(texts.es)], selected: _preset),
              ),
              _line(
                texts.effect,
                lamp.effect ? texts.running : '',
                texts.helpChoose,
                onMove: (step) => setState(() => _effect = (effect + step) % effects.length),
                onSelect: () {
                  final index = effect - (lamp.effect ? 1 : 0);
                  widget.hub.setEffect(light, index < 0 ? null : _effects.keys.elementAt(index));
                  // "Stop" is the first option as long as an effect runs.
                  setState(() => _effect = 0);
                },
                child: ControlChips(labels: effects, selected: effect),
              ),
              _line(
                texts.night,
                on && lamp.nightLight ? texts.yes : texts.no,
                texts.helpSwitch,
                onSelect: () => widget.hub.setNightLight(light, !(on && lamp.nightLight)),
              ),
              _line(
                texts.timer,
                lamp.timer == 0 ? texts.no : texts.minutes(lamp.timer),
                texts.helpArrows,
                onMove: _moveTimer,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.hub.failed ? (widget.hub.failure.isEmpty ? texts.failed : widget.hub.failure) : _help ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(color: widget.hub.failed ? _accent : _muted, fontSize: 13),
        ),
      ],
    );
  }

  Widget _line(
    String title,
    String value,
    String help, {
    bool autofocus = false,
    ValueChanged<int>? onMove,
    VoidCallback? onSelect,
    Widget? child,
  }) => ControlLine(
    key: ValueKey(title),
    title: title,
    value: value,
    autofocus: autofocus,
    onMove: onMove,
    onSelect: onSelect,
    onFocus: () => setState(() => _help = help),
    child: child,
  );
}

/// One function of a device, handled with left, right and OK.
class ControlLine extends StatefulWidget {
  final String title;
  final String value;
  final bool autofocus;
  final ValueChanged<int>? onMove;
  final VoidCallback? onSelect;
  final VoidCallback onFocus;
  final Widget? child;

  const ControlLine({
    super.key,
    required this.title,
    required this.value,
    required this.autofocus,
    required this.onFocus,
    this.onMove,
    this.onSelect,
    this.child,
  });

  @override
  State<ControlLine> createState() => _ControlLineState();
}

class _ControlLineState extends State<ControlLine> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        if (event is! KeyUpEvent) widget.onMove?.call(-1);
      case LogicalKeyboardKey.arrowRight:
        if (event is! KeyUpEvent) widget.onMove?.call(1);
      case LogicalKeyboardKey.select || LogicalKeyboardKey.enter || LogicalKeyboardKey.gameButtonA:
        if (event is KeyDownEvent) widget.onSelect?.call();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Semantics(
      label: '${widget.title} ${widget.value}',
      excludeSemantics: true,
      child: Focus(
        autofocus: widget.autofocus,
        onKeyEvent: _onKey,
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (!focused) return;
          widget.onFocus();
          Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150));
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
          decoration: BoxDecoration(
            color: _row,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _focused ? _light : Colors.transparent, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _light, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(widget.value, style: const TextStyle(color: _muted, fontSize: 14)),
                ],
              ),
              if (widget.child != null) ...[const SizedBox(height: 7), widget.child!],
            ],
          ),
        ),
      ),
    ),
  );
}

class ControlBar extends StatelessWidget {
  final double value;

  const ControlBar({super.key, required this.value});

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: value,
    minHeight: 6,
    borderRadius: BorderRadius.circular(3),
    color: _accent,
    backgroundColor: const Color(0xFF0A1820),
  );
}

class _Swatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final bool active;

  const _Swatch({required this.color, required this.selected, required this.active});

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: selected ? (active ? _light : _muted) : Colors.transparent, width: 2),
    ),
    padding: const EdgeInsets.all(2),
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}

class _WhiteScale extends StatelessWidget {
  final double value;
  final bool active;

  const _WhiteScale({required this.value, required this.active});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 14,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: const LinearGradient(colors: [Color(0xFFFF9A3C), Color(0xFFFFF1DC), Color(0xFFBFD9FF)]),
          ),
        ),
        AnimatedAlign(
          duration: const Duration(milliseconds: 150),
          alignment: Alignment(value * 2 - 1, 0),
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: active ? _light : _muted,
              shape: BoxShape.circle,
              border: Border.all(color: _dark, width: 2),
            ),
          ),
        ),
      ],
    ),
  );
}

class ControlChips extends StatelessWidget {
  final List<String> labels;
  final int selected;

  const ControlChips({super.key, required this.labels, required this.selected});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (i, label) in labels.indexed)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: i == selected ? _light : _chip, borderRadius: BorderRadius.circular(12)),
          child: Text(label, style: TextStyle(color: i == selected ? _dark : _light, fontSize: 13)),
        ),
    ],
  );
}
