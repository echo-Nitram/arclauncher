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

import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/widgets/app_bar_focus_ring.dart';
import 'package:arclauncher/widgets/lamp_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

const _accent = Color(0xFFF2B66D);
const _light = Color(0xFFF4F1EA);
const _muted = Color(0xFFB9C0C1);
const _panel = Color(0xFF0D1D27);
const _rowOn = Color(0xFF1D333F);
const _rowOff = Color(0xFF132630);
const _dark = Color(0xFF0B1820);

/// Texts of this feature. Kept out of the shared translation files so that
/// merging new upstream versions does not conflict.
class LightsTexts {
  final bool _es;

  LightsTexts(Locale locale) : _es = locale.languageCode == 'es';

  factory LightsTexts.of(BuildContext context) => LightsTexts(Localizations.localeOf(context));

  String get title => _es ? 'Luces' : 'Lights';
  String get off => _es ? 'Apagada' : 'Off';
  String get unreachable => _es ? 'Sin conexión' : 'Not reachable';
  String get locating => _es ? 'Buscando…' : 'Searching…';
  String get allOff => _es ? 'Apagar todas' : 'Turn all off';
  String get more => _es ? 'Color y efectos  ›' : 'Color and effects  ›';
  String get searching => _es ? 'Buscando tu hub…' : 'Looking for your hub…';
  String get retry => _es ? 'Buscar de nuevo' : 'Search again';
  String get noHub => _es
      ? 'No encuentro tu hub. Fijate que la computadora esté prendida y en la misma red.'
      : 'Your hub was not found. Check that the computer is on and in the same network.';
  String get failed => _es ? 'La luz no respondió. Probá de nuevo.' : 'The light did not answer. Try again.';
  String get help => _es ? 'OK prende y apaga  ·  ◀ ▶ cambia el brillo' : 'OK switches  ·  ◀ ▶ changes brightness';

  String summary(HubService hub) {
    if (!hub.connected || !hub.lights.any((l) => l.reachable)) return title;
    final n = hub.lightsOn;
    if (n == 0) return _es ? 'Luces apagadas' : 'Lights off';
    if (_es) return n == 1 ? '1 luz prendida' : '$n luces prendidas';
    return n == 1 ? '1 light on' : '$n lights on';
  }
}

/// Opens the lights panel from the status bar.
class LightsButton extends StatelessWidget {
  const LightsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<HubService?>();
    if (hub == null) return const SizedBox.shrink();
    const shadows = [Shadow(color: Colors.black54, offset: Offset(0, 2), blurRadius: 4)];
    final label = LightsTexts.of(context).summary(hub);
    return AppBarFocusRing(
      onPressed: () => showLightsPanel(context),
      semanticLabel: label,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hub.lightsOn > 0 ? Icons.lightbulb : Icons.lightbulb_outline,
            size: 20,
            color: _accent,
            shadows: shadows,
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 16, color: Colors.white, shadows: shadows)),
        ],
      ),
    );
  }
}

Future<void> showLightsPanel(BuildContext context) async {
  final hub = context.read<HubService>();
  hub.openPanel();
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: LightsTexts.of(context).title,
    barrierColor: Colors.black45,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, __, ___) => Align(alignment: Alignment.centerRight, child: LightsPanel(hub: hub)),
    transitionBuilder: (_, animation, __, child) => SlideTransition(
      position: Tween(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );
  hub.closePanel();
}

class LightsPanel extends StatefulWidget {
  final HubService hub;

  const LightsPanel({super.key, required this.hub});

  @override
  State<LightsPanel> createState() => _LightsPanelState();
}

class _LightsPanelState extends State<LightsPanel> {
  /// Lamp whose color and effects are shown, if any.
  String? _lampId;
  String? _lastLampId;

  HubService get hub => widget.hub;

  void _openLamp(String? id) => setState(() {
    _lastLampId = id ?? _lampId;
    _lampId = id;
  });

  @override
  Widget build(BuildContext context) {
    final texts = LightsTexts.of(context);
    return PopScope(
      canPop: _lampId == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _openLamp(null);
      },
      child: Material(
        color: _panel,
        child: SizedBox(
          width: 340,
          height: double.infinity,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
            child: ListenableBuilder(
              listenable: hub,
              builder: (context, _) {
                final lamp = hub.connected ? hub.lights.where((l) => l.id == _lampId).firstOrNull : null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      lamp?.name ?? texts.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _light, fontSize: lamp == null ? 28 : 22, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: lamp?.features == null
                          ? _content(texts)
                          : LampControls(key: ValueKey('lamp_${lamp!.id}'), hub: hub, light: lamp),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(LightsTexts texts) {
    if (!hub.connected) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            hub.loading ? texts.searching : texts.noHub,
            style: const TextStyle(color: _muted, fontSize: 17, height: 1.4),
          ),
          const SizedBox(height: 20),
          _PanelButton(
            key: const ValueKey('retry'),
            label: texts.retry,
            autofocus: true,
            onPressed: () => hub.refresh(searchNow: true),
          ),
        ],
      );
    }
    // The reachable lamps go first, so that the focus starts on a useful one.
    final lights = [...hub.lights.where((l) => l.reachable), ...hub.lights.where((l) => !l.reachable)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final (i, light) in lights.indexed) ...[
                Padding(
                  key: ValueKey(light.id),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _LightRow(
                    hub: hub,
                    light: light,
                    texts: texts,
                    autofocus: i == 0 && !lights.any((l) => l.id == _lastLampId),
                  ),
                ),
                if (light.features != null && light.reachable)
                  Padding(
                    key: ValueKey('more_${light.id}'),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PanelButton(
                      label: texts.more,
                      height: 38,
                      autofocus: light.id == _lastLampId,
                      onPressed: () => _openLamp(light.id),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          hub.failed ? texts.failed : texts.help,
          textAlign: TextAlign.center,
          style: TextStyle(color: hub.failed ? _accent : _muted, fontSize: 14),
        ),
        const SizedBox(height: 14),
        _PanelButton(key: const ValueKey('all_off'), label: texts.allOff, onPressed: hub.turnAllOff),
      ],
    );
  }
}

bool _isSelect(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.gameButtonA;

class _LightRow extends StatefulWidget {
  final HubService hub;
  final HubLight light;
  final LightsTexts texts;
  final bool autofocus;

  const _LightRow({required this.hub, required this.light, required this.texts, required this.autofocus});

  @override
  State<_LightRow> createState() => _LightRowState();
}

class _LightRowState extends State<_LightRow> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    final step = switch (key) {
      LogicalKeyboardKey.arrowLeft => -10,
      LogicalKeyboardKey.arrowRight => 10,
      _ => 0,
    };
    if (step == 0 && !_isSelect(key)) return KeyEventResult.ignored;
    if (step != 0 && event is! KeyUpEvent) widget.hub.changeBrightness(widget.light, step);
    if (step == 0 && event is KeyDownEvent) widget.hub.toggle(widget.light);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final light = widget.light;
    final on = light.on == true;
    final state = !light.reachable
        ? (widget.hub.locating ? widget.texts.locating : widget.texts.unreachable)
        : on
        ? '${light.brightness}%'
        : widget.texts.off;
    return Semantics(
      label: '${light.name}, $state',
      toggled: light.on,
      excludeSemantics: true,
      child: Focus(
        autofocus: widget.autofocus,
        onKeyEvent: _onKey,
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (focused) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150));
        },
        child: GestureDetector(
          onTap: () => widget.hub.toggle(light),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 13),
            decoration: BoxDecoration(
              color: on ? _rowOn : _rowOff,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _focused ? _light : Colors.transparent, width: 2.5),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        light.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: light.reachable ? _light : _muted,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(state, style: const TextStyle(color: _muted, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Container(
                    height: 6,
                    color: const Color(0xFF0A1820),
                    alignment: Alignment.centerLeft,
                    child: AnimatedFractionallySizedBox(
                      duration: const Duration(milliseconds: 160),
                      widthFactor: on ? light.brightness / 100 : 0,
                      heightFactor: 1,
                      child: const ColoredBox(color: _accent),
                    ),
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

class _PanelButton extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;
  final bool autofocus;
  final double height;

  const _PanelButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.autofocus = false,
    this.height = 44,
  });

  @override
  State<_PanelButton> createState() => _PanelButtonState();
}

class _PanelButtonState extends State<_PanelButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    excludeSemantics: true,
    child: Focus(
      autofocus: widget.autofocus,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onKeyEvent: (_, event) {
        if (!_isSelect(event.logicalKey)) return KeyEventResult.ignored;
        if (event is KeyDownEvent) widget.onPressed();
        return KeyEventResult.handled;
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: widget.height,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: _focused ? _light : _rowOn, borderRadius: BorderRadius.circular(widget.height / 2)),
          child: Text(
            widget.label,
            style: TextStyle(color: _focused ? _dark : _light, fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    ),
  );
}
