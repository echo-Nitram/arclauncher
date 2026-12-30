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
import 'package:arclauncher/widgets/device_controls.dart';
import 'package:arclauncher/widgets/lamp_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

const _accent = Color(0xFFF2C879);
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

  String get title => _es ? 'Casa' : 'Home';
  String get newDevice => _es ? 'Nuevo' : 'New';
  String group(_Group group) => switch (group) {
    _Group.lights => _es ? 'Luces' : 'Lights',
    _Group.devices => _es ? 'Aparatos' : 'Devices',
    _Group.offline => unreachable,
  };
  String get off => _es ? 'Apagada' : 'Off';
  String get unreachable => _es ? 'Sin conexión' : 'Not reachable';
  String get locating => _es ? 'Buscando…' : 'Searching…';
  String get allOff => _es ? 'Apagar todas las luces' : 'Turn all lights off';
  String get more => _es ? 'Color y efectos  ›' : 'Color and effects  ›';
  String get searching => _es ? 'Buscando tu hub…' : 'Looking for your hub…';
  String get retry => _es ? 'Buscar de nuevo' : 'Search again';
  String get noHub => _es
      ? 'No encuentro tu hub. Fijate que la computadora esté prendida y en la misma red.'
      : 'Your hub was not found. Check that the computer is on and in the same network.';
  String get failed => _es ? 'No respondió. Probá de nuevo.' : 'It did not answer. Try again.';
  String get helpLight => _es ? 'OK prende y apaga  ·  ◀ ▶ cambia el brillo' : 'OK switches  ·  ◀ ▶ changes brightness';
  String get helpDevice => _es ? 'OK muestra lo que puede hacer' : 'OK shows what it can do';

  String summary(HubService hub) {
    if (hub.connected && hub.newDevices.isNotEmpty) return '$title · ${_es ? 'aparato nuevo' : 'new device'}';
    final n = hub.connected ? hub.lightsOn : 0;
    if (n == 0) return title;
    if (_es) return '$title · ${n == 1 ? '1 luz' : '$n luces'}';
    return '$title · ${n == 1 ? '1 light' : '$n lights'}';
  }
}

/// Opens the panel of the house from the status bar.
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
            hub.lightsOn > 0 ? Icons.home : Icons.home_outlined,
            size: 20,
            color: _accent,
            shadows: shadows,
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w600, shadows: shadows)),
        ],
      ),
    );
  }
}

/// With [deviceId], starts at the page of that device.
Future<void> showLightsPanel(BuildContext context, {String? deviceId}) async {
  final hub = context.read<HubService>();
  hub.openPanel();
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: LightsTexts.of(context).title,
    barrierColor: Colors.black45,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, __, ___) => Align(alignment: Alignment.centerRight, child: LightsPanel(hub: hub, deviceId: deviceId)),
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

enum _Group { lights, devices, offline }

class LightsPanel extends StatefulWidget {
  final HubService hub;
  final String? deviceId;

  const LightsPanel({super.key, required this.hub, this.deviceId});

  @override
  State<LightsPanel> createState() => _LightsPanelState();
}

class _LightsPanelState extends State<LightsPanel> {
  /// Device whose functions are shown, if any.
  late String? _openId = widget.deviceId;
  String? _lastOpenId;
  String? _help;

  /// Position of each device, decided when it is first seen: what is on goes
  /// first, but nothing moves while the remote goes through the list.
  final Map<String, int> _order = {};

  static const _useful = ['climate', 'tv', 'vacuum', 'speaker', 'plug'];

  _Group _groupOf(HubDevice device) => !device.available
      ? _Group.offline
      : device.light != null
      ? _Group.lights
      : _Group.devices;

  List<HubDevice> _sorted(List<HubDevice> devices) {
    for (final (i, d) in devices.indexed) {
      final kind = _useful.indexOf(d.icon);
      _order[d.id] ??= d.light != null ? (d.light!.on == true ? 0 : 1000) + i : (kind < 0 ? 9 : kind) * 1000 + i;
    }
    return [...devices]..sort((a, b) {
      final group = _groupOf(a).index - _groupOf(b).index;
      return group != 0 ? group : _order[a.id]! - _order[b.id]!;
    });
  }

  HubService get hub => widget.hub;

  void _open(String? id) => setState(() {
    _lastOpenId = id ?? _openId;
    _openId = id;
  });

  @override
  Widget build(BuildContext context) {
    final texts = LightsTexts.of(context);
    return PopScope(
      canPop: _openId == null || _openId == widget.deviceId,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _open(null);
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
                final device = hub.connected ? hub.devices.where((d) => d.id == _openId).firstOrNull : null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      device?.name ?? texts.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _light, fontSize: device == null ? 28 : 22, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: device == null
                          ? _content(texts)
                          : device.light?.features != null
                          ? LampControls(key: ValueKey('lamp_${device.id}'), hub: hub, light: device.light!)
                          : DeviceControls(key: ValueKey('device_${device.id}'), hub: hub, device: device),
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
    final devices = _sorted(hub.devices);
    final isNew = hub.newDevices;
    final focusId = devices.any((d) => d.id == _lastOpenId)
        ? _lastOpenId
        : (devices.where((d) => d.available).firstOrNull ?? devices.firstOrNull)?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            // The remote can only reach what is built.
            cacheExtent: 2000,
            children: [
              for (final (i, device) in devices.indexed) ...[
                if (i == 0 || _groupOf(devices[i - 1]) != _groupOf(device))
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 6, left: 2),
                    child: Text(
                      texts.group(_groupOf(device)),
                      style: const TextStyle(color: _accent, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                ..._device(device, texts, focused: device.id == focusId, isNew: isNew.contains(device.id)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          hub.failed ? (hub.failure.isEmpty ? texts.failed : hub.failure) : _help ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(color: hub.failed ? _accent : _muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        _PanelButton(key: const ValueKey('all_off'), label: texts.allOff, onPressed: hub.turnAllOff),
      ],
    );
  }

  List<Widget> _device(HubDevice device, LightsTexts texts, {required bool focused, required bool isNew}) {
    final light = device.light;
    if (light == null) {
      return [
        Padding(
          key: ValueKey(device.id),
          padding: const EdgeInsets.only(bottom: 8),
          child: _DeviceRow(
            device: device,
            state: isNew
                ? texts.newDevice
                : device.available
                ? device.summary
                : (hub.locating ? texts.locating : texts.unreachable),
            autofocus: focused,
            onFocus: () => setState(() => _help = texts.helpDevice),
            onPressed: () => _open(device.id),
          ),
        ),
      ];
    }
    final hasMore = light.features != null && light.reachable;
    return [
      Padding(
        key: ValueKey(device.id),
        padding: const EdgeInsets.only(bottom: 8),
        child: _LightRow(
          hub: hub,
          light: light,
          texts: texts,
          isNew: isNew,
          autofocus: focused && !(hasMore && device.id == _lastOpenId),
          onFocus: () => setState(() => _help = texts.helpLight),
        ),
      ),
      if (hasMore)
        Padding(
          key: ValueKey('more_${device.id}'),
          padding: const EdgeInsets.only(bottom: 8),
          child: _PanelButton(
            label: texts.more,
            height: 34,
            autofocus: device.id == _lastOpenId,
            onPressed: () => _open(device.id),
          ),
        ),
    ];
  }
}

bool _isSelect(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.gameButtonA;

class _LightRow extends StatefulWidget {
  final HubService hub;
  final HubLight light;
  final LightsTexts texts;
  final bool autofocus;
  final bool isNew;
  final VoidCallback onFocus;

  const _LightRow({
    required this.hub,
    required this.light,
    required this.texts,
    required this.autofocus,
    required this.isNew,
    required this.onFocus,
  });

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
    final state = widget.isNew
        ? widget.texts.newDevice
        : !light.reachable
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
          if (!focused) return;
          widget.onFocus();
          Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150));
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

class _DeviceRow extends StatefulWidget {
  final HubDevice device;
  final String state;
  final bool autofocus;
  final VoidCallback onFocus;
  final VoidCallback onPressed;

  const _DeviceRow({
    required this.device,
    required this.state,
    required this.autofocus,
    required this.onFocus,
    required this.onPressed,
  });

  @override
  State<_DeviceRow> createState() => _DeviceRowState();
}

class _DeviceRowState extends State<_DeviceRow> {
  static const _icons = {
    'tv': Icons.tv,
    'vacuum': Icons.cleaning_services_outlined,
    'camera': Icons.videocam_outlined,
    'hub': Icons.hub_outlined,
    'speaker': Icons.speaker_outlined,
    'bell': Icons.notifications_none,
    'person': Icons.person_outline,
    'climate': Icons.ac_unit,
    'plug': Icons.power_outlined,
  };
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    return Semantics(
      button: true,
      label: '${device.name}, ${widget.state}',
      excludeSemantics: true,
      child: Focus(
        autofocus: widget.autofocus,
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (!focused) return;
          widget.onFocus();
          Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150));
        },
        onKeyEvent: (_, event) {
          if (!_isSelect(event.logicalKey)) return KeyEventResult.ignored;
          if (event is KeyDownEvent) widget.onPressed();
          return KeyEventResult.handled;
        },
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
            decoration: BoxDecoration(
              color: _rowOff,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _focused ? _light : Colors.transparent, width: 2.5),
            ),
            child: Row(
              children: [
                Icon(_icons[device.icon] ?? Icons.devices_other, size: 20, color: device.available ? _accent : _muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    device.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: device.available ? _light : _muted,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(widget.state, style: const TextStyle(color: _muted, fontSize: 14)),
                const Icon(Icons.chevron_right, size: 18, color: _muted),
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
