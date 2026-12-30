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

import 'package:arclauncher/providers/cinema_mode.dart';
import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/providers/watch_next_service.dart';
import 'package:arclauncher/widgets/city_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accent = Color(0xFFF2C879);
const _light = Color(0xFFF6EFDF);
const _dark = Color(0xFF1D1526);

/// Texts of this feature. Kept out of the shared translation files so that
/// merging new upstream versions does not conflict.
class CinemaTexts {
  final bool _es;

  CinemaTexts(Locale locale) : _es = locale.languageCode == 'es';

  factory CinemaTexts.of(BuildContext context) => CinemaTexts(Localizations.localeOf(context));

  String get title => _es ? 'Modo cine' : 'Cinema mode';
  String get question => _es ? '¿Qué hacemos con las luces?' : 'What about the lights?';
  String get pickTitle => _es ? 'OK cambia cada luz' : 'OK changes each light';
  String get ready => _es ? 'Listo, empezar' : 'Ready, start';
  String get cancelHint => _es ? 'Atrás cancela y deja todo como estaba' : 'Back cancels and leaves everything as it was';
  String get restoring => _es ? 'Dejando todo como estaba…' : 'Leaving everything as it was…';
  String get notRestored =>
      _es ? 'Algo no respondió. Fijate en Casa.' : 'Something did not answer. Check the Home panel.';
  String get nothingToOpen => _es ? 'Listo. Elegí qué ver.' : 'Ready. Choose what to watch.';
  String get failed => _es ? 'no respondió' : 'did not answer';

  String choice(CinemaLights choice, String? room) => switch (choice) {
    CinemaLights.room => _es ? 'Apagar las ${_of(room ?? '')}' : 'Turn off $room',
    CinemaLights.all => _es ? 'Apagar todas' : 'Turn all off',
    CinemaLights.dim => _es ? 'Bajarlas al ${CinemaMode.dimLevel}%' : 'Dim to ${CinemaMode.dimLevel}%',
    CinemaLights.pick => _es ? 'Elegir una por una' : 'Choose one by one',
    CinemaLights.keep => _es ? 'Dejarlas como están' : 'Leave them as they are',
  };

  static const _feminine = {'cocina', 'sala', 'terraza', 'pieza', 'habitación', 'oficina', 'casa', 'entrada'};

  static String _of(String room) {
    final name = room.toLowerCase();
    return _feminine.contains(name.split(' ').first) ? 'de la $name' : 'del $name';
  }

  String treatment(LightTreatment treatment) => switch (treatment) {
    LightTreatment.off => _es ? 'Apagar' : 'Turn off',
    LightTreatment.dim => _es ? 'Bajar' : 'Dim',
    LightTreatment.keep => _es ? 'Dejar' : 'Leave',
  };

  String label(CinemaStep step, CinemaStepState state, String? title) {
    if (step == CinemaStep.lights && state != CinemaStepState.done) {
      final lights = _es ? 'Luces' : 'Lights';
      return state == CinemaStepState.failed ? '$lights: $failed' : '$lights…';
    }
    return [this.step(step, title), if (state == CinemaStepState.failed) failed].join(': ');
  }

  String step(CinemaStep step, String? title) => switch (step) {
    CinemaStep.lights => _es ? 'Luces listas' : 'Lights ready',
    CinemaStep.climate => _es ? 'Aire en frío, a ${CinemaMode.coolTo}°' : 'Air conditioner at ${CinemaMode.coolTo}°',
    CinemaStep.open => _es ? 'Abriendo $title' : 'Opening $title',
  };
}

Future<void> showCinemaPanel(BuildContext context, SharedPreferences preferences) => showGeneralDialog<void>(
  context: context,
  barrierColor: Colors.transparent,
  // The Back of a keyboard only reaches dialogs like these; the panel decides.
  barrierDismissible: true,
  barrierLabel: CinemaTexts.of(context).title,
  transitionDuration: const Duration(milliseconds: 250),
  transitionBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
  pageBuilder: (_, __, ___) =>
      CinemaPanel(mode: CinemaMode(context.read<HubService>(), context.read<WatchNextService>(), preferences)),
);

class CinemaPanel extends StatefulWidget {
  final CinemaMode mode;

  const CinemaPanel({super.key, required this.mode});

  @override
  State<CinemaPanel> createState() => _CinemaPanelState();
}

class _CinemaPanelState extends State<CinemaPanel> {
  CinemaMode get mode => widget.mode;

  // Fixed when it opens: the lights may answer something else meanwhile.
  late final List<CinemaLights> _choices = mode.choices;
  late final CinemaLights _last = mode.lastChoice;
  late final Map<HubLight, LightTreatment> _picked = {for (final l in mode.lit) l: LightTreatment.off};
  late final Map<CinemaLights, String> _names = {
    for (final c in _choices) c: mode.planFor(c).keys.map((l) => l.name).join(', '),
  };
  bool _picking = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (mode.lit.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _start(CinemaLights.keep));
  }

  @override
  void dispose() {
    mode.dispose();
    super.dispose();
  }

  void _choose(CinemaLights choice) => choice == CinemaLights.pick ? setState(() => _picking = true) : _start(choice);

  Future<void> _start(CinemaLights choice, [Map<HubLight, LightTreatment>? picked]) async {
    final texts = CinemaTexts.of(context);
    final work = mode.start(choice, picked);
    setState(() => _picking = false);
    await work;
    if (!mounted || mode.cancelled) return;
    if (mode.item == null) {
      setState(() => _message = texts.nothingToOpen);
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (mounted) _close();
  }

  Future<void> _cancel() async {
    final texts = CinemaTexts.of(context);
    if (mode.cancelled) return;
    setState(() => _message = texts.restoring);
    final ok = await mode.cancel();
    if (!mounted) return;
    if (!ok) {
      setState(() => _message = texts.notRestored);
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    if (mounted) _close();
  }

  void _close() {
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
  }

  void _onBack() {
    if (_picking) {
      setState(() => _picking = false);
    } else if (mode.started) {
      _cancel();
    } else {
      _close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = CinemaTexts.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _onBack();
      },
      child: Container(
        // Darker where the text is, so that the city stays in sight.
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF070C1A), Color(0xFA070C1A), Color(0x99070C1A)],
            stops: [0, 0.45, 0.75],
          ),
        ),
        child: Material(
        type: MaterialType.transparency,
        child: Focus(
          // Keeps the remote here while there is nothing to choose.
          autofocus: mode.started || _choices.isEmpty,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 72, 36, 24),
            child: ListenableBuilder(
              listenable: mode,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    texts.title,
                    style: const TextStyle(
                      fontFamily: kDisplayFont,
                      color: _light,
                      fontSize: 46,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (mode.started || mode.lit.isEmpty)
                    ..._progress(texts)
                  else if (_picking)
                    ..._pick(texts)
                  else
                    ..._question(texts),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _subtitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(text, style: const TextStyle(color: _light, fontSize: 19, fontWeight: FontWeight.w600)),
  );

  List<Widget> _question(CinemaTexts texts) => [
    _subtitle(texts.question),
    for (final choice in _choices)
      _Option(
        key: ValueKey(choice),
        label: texts.choice(choice, mode.room),
        detail: _names[choice]!,
        autofocus: choice == _last,
        onPressed: () => _choose(choice),
      ),
  ];

  List<Widget> _pick(CinemaTexts texts) => [
    _subtitle(texts.pickTitle),
    for (final (i, light) in _picked.keys.indexed)
      _Option(
        key: ValueKey('pick_${light.id}'),
        label: light.name,
        detail: texts.treatment(_picked[light]!),
        autofocus: i == 0,
        onPressed: () => setState(
          () => _picked[light] = LightTreatment.values[(_picked[light]!.index + 1) % LightTreatment.values.length],
        ),
      ),
    const SizedBox(height: 6),
    _Option(
      key: const ValueKey('pick_ready'),
      label: texts.ready,
      onPressed: () => _start(CinemaLights.pick, _picked),
    ),
  ];

  List<Widget> _progress(CinemaTexts texts) => [
    const SizedBox(height: 4),
    for (final MapEntry(key: step, value: state) in mode.steps.entries)
      Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 24,
              child: switch (state) {
                CinemaStepState.doing => const Padding(
                  padding: EdgeInsets.all(2),
                  child: CircularProgressIndicator(strokeWidth: 3, color: _accent),
                ),
                CinemaStepState.done => const DecoratedBox(
                  decoration: BoxDecoration(color: _accent, shape: BoxShape.circle),
                  child: Icon(Icons.check, size: 18, color: _dark),
                ),
                CinemaStepState.failed => const Icon(Icons.error_outline, size: 24, color: Color(0xFFFF9E80)),
              },
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                texts.label(step, state, mode.item?.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _light, fontSize: 19, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    const SizedBox(height: 4),
    Text(_message ?? texts.cancelHint, style: const TextStyle(color: Color(0xFFD9D2C4), fontSize: 15)),
  ];
}

class _Option extends StatefulWidget {
  final String label;
  final String detail;
  final bool autofocus;
  final VoidCallback onPressed;

  const _Option({super.key, required this.label, this.detail = '', this.autofocus = false, required this.onPressed});

  @override
  State<_Option> createState() => _OptionState();
}

class _OptionState extends State<_Option> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      button: true,
      label: [widget.label, if (widget.detail.isNotEmpty) widget.detail].join(', '),
      excludeSemantics: true,
      child: Focus(
        autofocus: widget.autofocus,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (_, event) {
          if (!isSelectKey(event.logicalKey)) return KeyEventResult.ignored;
          if (event is KeyDownEvent) widget.onPressed();
          return KeyEventResult.handled;
        },
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 440,
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: _focused ? _accent : const Color(0xFF26304F),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Text(
                  widget.label,
                  style: TextStyle(
                    fontFamily: kDisplayFont,
                    color: _focused ? _dark : _light,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    widget.detail,
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _focused ? _dark : const Color(0xFFC9CCDA), fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

bool isSelectKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.gameButtonA;
